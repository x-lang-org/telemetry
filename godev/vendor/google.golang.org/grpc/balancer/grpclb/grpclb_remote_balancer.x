/*
 *
 * Copyright 2017 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module grpclb

import context
import fmt
import io
import net
import net.netip
import sync
import time
import "google.golang.org/grpc"
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/credentials/insecure"
import "google.golang.org/grpc/internal/backoff"
import "google.golang.org/grpc/internal/metadata" as imetadata
import "google.golang.org/grpc/keepalive"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/resolver"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/types/known/timestamppb"
import "google.golang.org/grpc/balancer/grpclb/grpc_lb_v1" as lbpb

function server_list_equal(a: [&lbpb::Server], b: [&lbpb::Server]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    {
        let mutable i = 0
        while i < a.length() {
            if not proto::equal(a[i], b[i]) {
                return false
            }
            i += 1
        }
    }
    return true
}

// processServerList updates balancer's internal state, create/remove SubConns
// and regenerates picker using the received serverList.
function (mutable lb: &LbBalancer).process_server_list(l: &lbpb::ServerList) {
    if lb.logger.v(2) {
        lb.logger.infof("Processing server list: %#v", l)
    }
    lb.mu.lock()
    defer lb.mu.unlock()
    lb.server_list_received = true
    if server_list_equal(lb.full_server_list, l.servers) {
        if lb.logger.v(2) {
            lb.logger.infof("Ignoring new server list as it is the same as the previous one")
        }
        return
    }
    lb.full_server_list = l.servers
    let mutable backend_addrs: [resolver::Address] = nil
    for (i, s) in l.servers {
        if s.drop {
            continue
        }
        let md = metadata::pairs(LB_TOKEN_KEY, s.load_balance_token)
        let mutable ip_str: string = ""
        {
            let (ip, ok) = netip::addr_from_slice(s.ip_address)
            if ok {
                ip_str = ip.string()
            } else {
                ip_str = fmt::sprintf("? %x", s.ip_address)
            }
        }
        let addr = imetadata::set(resolver::Address { addr: net::join_host_port(ip_str, fmt::sprintf("%d", s.port)) }, md)
        if lb.logger.v(2) {
            lb.logger.infof("Server list entry:|%d|, ipStr:|%s|, port:|%d|, load balancer token:|%v|", i, ip_str, s.port, s.load_balance_token)
        }
        backend_addrs = backend_addrs.appending(addr)
    }
    lb.refresh_sub_conns(backend_addrs, false, lb.use_pick_first)
}

// refreshSubConns creates/removes SubConns with backendAddrs, and refreshes
// balancer state and picker.
//
// Caller must hold lb.mu.
function (mutable lb: &LbBalancer).refresh_sub_conns(backend_addrs: [resolver::Address], fallback: boolean, pick_first: boolean) {
    let mutable opts = balancer::NewSubConnOptions {}
    if not fallback {
        opts.creds_bundle = lb.grpclb_backend_creds
    }
    lb.backend_addrs = backend_addrs
    lb.backend_addrs_without_metadata = nil
    let fallback_mode_changed = lb.in_fallback != fallback
    lb.in_fallback = fallback
    if fallback_mode_changed and lb.in_fallback {
        lb.full_server_list = nil
    }
    let balancing_policy_changed = lb.use_pick_first != pick_first
    lb.use_pick_first = pick_first
    if fallback_mode_changed or balancing_policy_changed {
        for (a, sc) in lb.sub_conns {
            sc.shutdown()
            lb.sub_conns.remove(a)
        }
    }
    if lb.use_pick_first {
        let mutable sc_key: resolver::Address = resolver::Address {}
        let mutable sc_1: balancer::SubConn = nil
        for (sc_key_1, sc_2) in lb.sub_conns {
            (sc_key, sc_1) = (sc_key_1, sc_2)
            break
        }
        if sc_1 != nil {
            if backend_addrs.length() == 0 {
                sc_1.shutdown()
                lb.sub_conns.remove(sc_key)
                return
            }
            lb.cc.ClientConn.update_addresses(sc_1, backend_addrs)
            sc_1.connect()
            return
        }
        opts.state_listener = function(scs: balancer::SubConnState) {
            lb.update_sub_conn_state_1(sc_1, scs)
        }
        let (_tmp, err) = lb.cc.ClientConn.new_sub_conn(backend_addrs, opts)
        sc_1 = _tmp
        if err != nil {
            lb.logger.warningf("Failed to create new SubConn: %v", err)
            return
        }
        sc_1.connect()
        lb.sub_conns[backend_addrs[0]] = sc_1
        lb.sc_states[sc_1] = connectivity::IDLE
        return
    }
    let mutable addrs_set = ({resolver::Address: struct {}})::new()
    for addr in backend_addrs {
        let mutable addr_without_attrs = addr
        addr_without_attrs.attributes = nil
        addrs_set[addr_without_attrs] = struct {} {}
        lb.backend_addrs_without_metadata = lb.backend_addrs_without_metadata.appending(addr_without_attrs)
        {
            let (_, ok) = lb.sub_conns[addr_without_attrs]
            if not ok {
                let mutable sc_3: balancer::SubConn = nil
                opts.state_listener = function(scs_1: balancer::SubConnState) {
                    lb.update_sub_conn_state_1(sc_3, scs_1)
                }
                let (_tmp_1, err_1) = lb.cc.new_sub_conn(([resolver::Address]) { addr }, opts)
                sc_3 = _tmp_1
                if err_1 != nil {
                    lb.logger.warningf("Failed to create new SubConn: %v", err_1)
                    continue
                }
                lb.sub_conns[addr_without_attrs] = sc_3
                {
                    let (_, ok_1) = lb.sc_states[sc_3]
                    if not ok_1 {
                        lb.sc_states[sc_3] = connectivity::IDLE
                    }
                }
                sc_3.connect()
            }
        }
    }
    for (a_1, sc_4) in lb.sub_conns {
        {
            let (_, ok_2) = addrs_set[a_1]
            if not ok_2 {
                sc_4.shutdown()
                lb.sub_conns.remove(a_1)
            }
        }
    }
    lb.update_state_and_picker(true, true)
}

struct RemoteBalancerCCWrapper {
    cc: &grpc::ClientConn,
    lb: &LbBalancer,
    backoff: backoff::Strategy,
    done: Channel<struct {}>,
    stream_mu: sync::Mutex,
    stream_cancel: () -> unit,
    wg: sync::WaitGroup,
}

function (mutable lb: &LbBalancer).new_remote_balancer_cc_wrapper() -> Error {
    let mutable dopts: [grpc::DialOption] = nil
    {
        let creds = lb.opt.dial_creds
        if creds != nil {
            dopts = dopts.appending(grpc::with_transport_credentials(creds))
        } else {
            {
                let bundle = lb.grpclb_client_conn_creds
                if bundle != nil {
                    dopts = dopts.appending(grpc::with_credentials_bundle(bundle))
                } else {
                    dopts = dopts.appending(grpc::with_transport_credentials(insecure::new_credentials()))
                }
            }
        }
    }
    if lb.opt.dialer != nil {
        dopts = dopts.appending(grpc::with_context_dialer(lb.opt.dialer))
    }
    if lb.opt.custom_user_agent != "" {
        dopts = dopts.appending(grpc::with_user_agent(lb.opt.custom_user_agent))
    }
    dopts = dopts.appending(grpc::with_default_service_config("{\"loadBalancingPolicy\":\"pick_first\"}"))
    dopts = dopts.appending(grpc::with_resolvers(lb.manual_resolver))
    dopts = dopts.appending(grpc::with_channelz_parent_id(lb.opt.channelz_parent))
    dopts = dopts.appending(grpc::with_keepalive_params(keepalive::ClientParameters { time: 20 * time::SECOND, timeout: 10 * time::SECOND, permit_without_stream: true }))
    let target = lb.manual_resolver.scheme() + ":///grpclb.subClientConn"
    let (cc, err) = grpc::new_client(target, dopts...)
    if err != nil {
        return fmt::errorf("grpc.NewClient(%s): %v", target, err)
    }
    cc.connect()
    let ccw = &RemoteBalancerCCWrapper { cc: cc, lb: lb, backoff: lb.backoff, done: Channel<struct {}>::new() }
    lb.cc_remote_lb = ccw
    ccw.wg.add(1)
    concurrently { ccw.watch_remote_balancer() }
    return nil
}

// close closed the ClientConn to remote balancer, and waits until all
// goroutines to finish.
function (ccw: &RemoteBalancerCCWrapper).close_1() {
    close(ccw.done)
    ccw.cc.close()
    ccw.wg.wait()
}

function (ccw: &RemoteBalancerCCWrapper).read_server_list(s: &BalanceLoadClientStream) -> Error {
    loop {
        let (reply, err) = s.recv()
        if err != nil {
            if err == io::eof {
                return err_server_terminated_connection
            }
            return fmt::errorf("grpclb: failed to recv server list: %v", err)
        }
        {
            let server_list = reply.get_server_list()
            if server_list != nil {
                ccw.lb.process_server_list(server_list)
            }
        }
        if reply.get_fallback_response() != nil {
            ccw.lb.mu.lock()
            ccw.lb.refresh_sub_conns(ccw.lb.resolved_backend_addrs, true, ccw.lb.use_pick_first)
            ccw.lb.mu.unlock()
        }
    }
}

function (ccw: &RemoteBalancerCCWrapper).send_load_report(s: &BalanceLoadClientStream, interval: time::Duration) {
    let ticker = time::new_ticker(interval)
    defer ticker.stop()
    let mutable last_zero = false
    loop {
        wait race {
            ticker.c.receive() => {
            }
            s.context().done().receive() => {
                return
            }
        }
        let mutable stats = ccw.lb.client_stats.to_client_stats()
        let zero = is_zero_stats(stats)
        if zero and last_zero {
            continue
        }
        last_zero = zero
        let t = time::now()
        stats.timestamp = &timestamppb::Timestamp { seconds: t.unix(), nanos: (t.nanosecond() as int32) }
        {
            let err = s.send(&lbpb::LoadBalanceRequest { load_balance_request_type: &lbpb::LoadBalanceRequest_ClientStats { client_stats: stats } })
            if err != nil {
                return
            }
        }
    }
}

function (mutable ccw: &RemoteBalancerCCWrapper).call_remote_balancer(ctx: context::Context) -> (boolean, Error) {
    let lb_client = &LoadBalancerClient { cc: ccw.cc }
    let (stream, mutable err) = lb_client.balance_load(ctx, grpc::wait_for_ready(true))
    if err != nil {
        return (true, fmt::errorf("grpclb: failed to perform RPC to the remote balancer: %v", err))
    }
    ccw.lb.mu.lock()
    ccw.lb.remote_balancer_connected = true
    ccw.lb.mu.unlock()
    let init_req = &lbpb::LoadBalanceRequest { load_balance_request_type: &lbpb::LoadBalanceRequest_InitialRequest { initial_request: &lbpb::InitialLoadBalanceRequest { name: ccw.lb.target } } }
    {
        let mutable err_1 = stream.send(init_req)
        if err_1 != nil {
            return (true, fmt::errorf("grpclb: failed to send init request: %v", err_1))
        }
    }
    let (reply, _tmp) = stream.recv()
    err = _tmp
    if err != nil {
        return (true, fmt::errorf("grpclb: failed to recv init response: %v", err))
    }
    let init_resp = reply.get_initial_response()
    if init_resp == nil {
        return (true, fmt::errorf("grpclb: reply from remote balancer did not include initial response"))
    }
    ccw.wg.add(1)
    concurrently { function() {
        defer ccw.wg.done()
        {
            let d = convert_duration(init_resp.client_stats_report_interval)
            if d > 0 {
                ccw.send_load_report(stream, d)
            }
        }
    }() }
    return (false, ccw.read_server_list(stream))
}

// cancelRemoteBalancerCall cancels the context used by the stream to the remote
// balancer. watchRemoteBalancer() takes care of restarting this call after the
// stream fails.
function (mutable ccw: &RemoteBalancerCCWrapper).cancel_remote_balancer_call() {
    ccw.stream_mu.lock()
    if ccw.stream_cancel != nil {
        ccw.stream_cancel()
        ccw.stream_cancel = nil
    }
    ccw.stream_mu.unlock()
}

function (mutable ccw: &RemoteBalancerCCWrapper).watch_remote_balancer() {
    defer function() {
        ccw.wg.done()
        ccw.stream_mu.lock()
        if ccw.stream_cancel != nil {
            ccw.stream_cancel()
            ccw.stream_cancel = nil
        }
        ccw.stream_mu.unlock()
    }()
    let mutable retry_count: integer = 0
    let mutable ctx: context::Context = nil
    loop {
        ccw.stream_mu.lock()
        if ccw.stream_cancel != nil {
            ccw.stream_cancel()
            ccw.stream_cancel = nil
        }
        (ctx, ccw.stream_cancel) = context::with_cancel(context::background())
        ccw.stream_mu.unlock()
        let (do_backoff, err) = ccw.call_remote_balancer(ctx)
        wait race {
            ccw.done.receive() => {
                return
            }
            _ => {
                if err != nil {
                    if err == err_server_terminated_connection {
                        ccw.lb.logger.infof("Call to remote balancer failed: %v", err)
                    } else {
                        ccw.lb.logger.warningf("Call to remote balancer failed: %v", err)
                    }
                }
            }
        }
        ccw.lb.cc.ClientConn.resolve_now(resolver::ResolveNowOptions {})
        ccw.lb.mu.lock()
        ccw.lb.remote_balancer_connected = false
        ccw.lb.full_server_list = nil
        if not ccw.lb.in_fallback and (ccw.lb.state != connectivity::READY) {
            ccw.lb.refresh_sub_conns(ccw.lb.resolved_backend_addrs, true, ccw.lb.use_pick_first)
        }
        ccw.lb.mu.unlock()
        if not do_backoff {
            retry_count = 0
            continue
        }
        let timer = time::new_timer(ccw.backoff.backoff(retry_count))
        wait race {
            timer.c.receive() => {
            }
            ccw.done.receive() => {
                timer.stop()
                return
            }
        }
        retry_count += 1
    }
}
