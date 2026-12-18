// Copyright 2017, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

module ocgrpc

import context
import strconv
import strings
import sync.atomic
import time
import "go.opencensus.io/metric/metricdata"
import "go.opencensus.io/stats" as ocstats
import "go.opencensus.io/stats/view"
import "go.opencensus.io/tag"
import "go.opencensus.io/trace"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"

type GrpcInstrumentationKey = string

// rpcData holds the instrumentation RPC data that is needed between the start
// and end of an call. It holds the info that this package needs to keep track
// of between the various GRPC events.
struct RpcData {
    sent_count: int64,
    sent_bytes: int64,
    recv_count: int64,
    recv_bytes: int64,
    start_time: time::Time,
    method: string,
}

// The following variables define the default hard-coded auxiliary data used by
// both the default GRPC client and GRPC server metrics.
export let default_bytes_distribution = view::distribution(1024, 2048, 4096, 16384, 65536, 262144, 1048576, 4194304, 16777216, 67108864, 268435456, 1073741824, 4294967296)
export let default_milliseconds_distribution = view::distribution(0.01, 0.05, 0.1, 0.3, 0.6, 0.8, 1, 2, 3, 4, 5, 6, 8, 10, 13, 16, 20, 25, 30, 40, 50, 65, 80, 100, 130, 160, 200, 250, 300, 400, 500, 650, 800, 1000, 2000, 5000, 10000, 20000, 50000, 100000)
export let default_message_count_distribution = view::distribution(1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768, 65536)

// Server tags are applied to the context used to process each RPC, as well as
// the measures at the end of each RPC.
export let key_server_method = tag::must_new_key("grpc_server_method")
export let key_server_status = tag::must_new_key("grpc_server_status")

// Client tags are applied to measures at the end of each RPC.
export let key_client_method = tag::must_new_key("grpc_client_method")
export let key_client_status = tag::must_new_key("grpc_client_status")

let rpc_data_key = ("opencensus-rpcData" as GrpcInstrumentationKey)

function method_name(fullname: string) -> string {
    return strings::trim_left(fullname, "/")
}

// statsHandleRPC processes the RPC events.
function stats_handle_rpc(ctx: context::Context, s: stats::RPCStats) {
    when s is {
        &stats::OutHeader | &stats::InHeader | &stats::InTrailer | &stats::OutTrailer => {
        }
        &stats::Begin as st => {
            handle_rpc_begin(ctx, st)
        }
        &stats::OutPayload as st => {
            handle_rpc_out_payload(ctx, st)
        }
        &stats::InPayload as st => {
            handle_rpc_in_payload(ctx, st)
        }
        &stats::End as st => {
            handle_rpc_end(ctx, st)
        }
        _ => {
            let st = s
            grpclog::infof("unexpected stats: %T", st)
        }
    }
}

function handle_rpc_begin(ctx: context::Context, s: &stats::Begin) {
    let (d, ok) = try_as<&RpcData>(ctx.value(rpc_data_key))
    if not ok {
        if grpclog::v(2) {
            grpclog::infoln("Failed to retrieve *rpcData from context.")
        }
    }
    if s.is_client() {
        ocstats::record_with_options(ctx, ocstats::with_tags(tag::upsert(key_client_method, method_name(d.method))), ocstats::with_measurements(client_started_rp_cs.m(1)))
    } else {
        ocstats::record_with_options(ctx, ocstats::with_tags(tag::upsert(key_client_method, method_name(d.method))), ocstats::with_measurements(server_started_rp_cs.m(1)))
    }
}

function handle_rpc_out_payload(ctx: context::Context, s: &stats::OutPayload) {
    let (d, ok) = try_as<&RpcData>(ctx.value(rpc_data_key))
    if not ok {
        if grpclog::v(2) {
            grpclog::infoln("Failed to retrieve *rpcData from context.")
        }
        return
    }
    atomic::add_int64(&d.sent_bytes, (s.length as int64))
    atomic::add_int64(&d.sent_count, 1)
}

function handle_rpc_in_payload(ctx: context::Context, s: &stats::InPayload) {
    let (d, ok) = try_as<&RpcData>(ctx.value(rpc_data_key))
    if not ok {
        if grpclog::v(2) {
            grpclog::infoln("Failed to retrieve *rpcData from context.")
        }
        return
    }
    atomic::add_int64(&d.recv_bytes, (s.length as int64))
    atomic::add_int64(&d.recv_count, 1)
}

function handle_rpc_end(ctx: context::Context, s: &stats::End) {
    let (d, ok) = try_as<&RpcData>(ctx.value(rpc_data_key))
    if not ok {
        if grpclog::v(2) {
            grpclog::infoln("Failed to retrieve *rpcData from context.")
        }
        return
    }
    let elapsed_time = time::since(d.start_time)
    let mutable st: string = ""
    if s.error != nil {
        let (s_1, ok_1) = status::from_error(s.error)
        if ok_1 {
            st = status_code_to_string(s_1)
        }
    } else {
        st = "OK"
    }
    let latency_millis = (elapsed_time as float) / (time::MILLISECOND as float)
    let attachments = get_span_ctx_attachment(ctx)
    if s.client {
        ocstats::record_with_options(ctx, ocstats::with_tags(tag::upsert(key_client_method, method_name(d.method)), tag::upsert(key_client_status, st)), ocstats::with_attachments(attachments), ocstats::with_measurements(client_sent_bytes_per_rpc.m(atomic::load_int64(&d.sent_bytes)), client_sent_messages_per_rpc.m(atomic::load_int64(&d.sent_count)), client_received_messages_per_rpc.m(atomic::load_int64(&d.recv_count)), client_received_bytes_per_rpc.m(atomic::load_int64(&d.recv_bytes)), client_roundtrip_latency.m(latency_millis)))
    } else {
        ocstats::record_with_options(ctx, ocstats::with_tags(tag::upsert(key_server_status, st)), ocstats::with_attachments(attachments), ocstats::with_measurements(server_sent_bytes_per_rpc.m(atomic::load_int64(&d.sent_bytes)), server_sent_messages_per_rpc.m(atomic::load_int64(&d.sent_count)), server_received_messages_per_rpc.m(atomic::load_int64(&d.recv_count)), server_received_bytes_per_rpc.m(atomic::load_int64(&d.recv_bytes)), server_latency.m(latency_millis)))
    }
}

function status_code_to_string(s: &status::Status) -> string {
    {
        let c = s.code()
        when c is {
            codes::OK => {
                return "OK"
            }
            codes::CANCELED => {
                return "CANCELLED"
            }
            codes::UNKNOWN => {
                return "UNKNOWN"
            }
            codes::INVALID_ARGUMENT => {
                return "INVALID_ARGUMENT"
            }
            codes::DEADLINE_EXCEEDED => {
                return "DEADLINE_EXCEEDED"
            }
            codes::NOT_FOUND => {
                return "NOT_FOUND"
            }
            codes::ALREADY_EXISTS => {
                return "ALREADY_EXISTS"
            }
            codes::PERMISSION_DENIED => {
                return "PERMISSION_DENIED"
            }
            codes::RESOURCE_EXHAUSTED => {
                return "RESOURCE_EXHAUSTED"
            }
            codes::FAILED_PRECONDITION => {
                return "FAILED_PRECONDITION"
            }
            codes::ABORTED => {
                return "ABORTED"
            }
            codes::OUT_OF_RANGE => {
                return "OUT_OF_RANGE"
            }
            codes::UNIMPLEMENTED => {
                return "UNIMPLEMENTED"
            }
            codes::INTERNAL => {
                return "INTERNAL"
            }
            codes::UNAVAILABLE => {
                return "UNAVAILABLE"
            }
            codes::DATA_LOSS => {
                return "DATA_LOSS"
            }
            codes::UNAUTHENTICATED => {
                return "UNAUTHENTICATED"
            }
            _ => {
                return "CODE_" + strconv::format_int((c as int64), 10)
            }
        }
    }
}

function get_span_ctx_attachment(ctx: context::Context) -> metricdata::Attachments {
    let mutable attachments = ({string: any})::new()
    let span = trace::from_context(ctx)
    if span == nil {
        return attachments
    }
    let span_ctx = span.span_context()
    if span_ctx.is_sampled() {
        attachments[metricdata::ATTACHMENT_KEY_SPAN_CONTEXT] = span_ctx
    }
    return attachments
}
