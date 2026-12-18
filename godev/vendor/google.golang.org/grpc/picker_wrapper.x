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

module grpc

import context
import fmt
import io
import sync.atomic
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/status" as istatus
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/status"

// pickerGeneration stores a picker and a channel used to signal that a picker
// newer than this one is available.
struct PickerGeneration {
    picker: balancer::Picker,
    blocking_ch: Channel<struct {}>,
}

// pickerWrapper is a wrapper of balancer.Picker. It blocks on certain pick
// actions and unblock when there's a picker update.
struct PickerWrapper {
    picker_gen: atomic::Pointer<PickerGeneration>,
}

function new_picker_wrapper() -> &PickerWrapper {
    let pw = &PickerWrapper {}
    pw.picker_gen.store(&PickerGeneration { blocking_ch: Channel<struct {}>::new() })
    return pw
}

// updatePicker is called by UpdateState calls from the LB policy. It
// unblocks all blocked pick.
function (pw: &PickerWrapper).update_picker(p: balancer::Picker) {
    let old = pw.picker_gen.swap(&PickerGeneration { picker: p, blocking_ch: Channel<struct {}>::new() })
    close(old.blocking_ch)
}

// doneChannelzWrapper performs the following:
//   - increments the calls started channelz counter
//   - wraps the done function in the passed in result to increment the calls
//     failed or calls succeeded channelz counter before invoking the actual
//     done function.
function done_channelz_wrapper(acbw: &AcBalancerWrapper, mutable result: &balancer::PickResult) {
    let ac = acbw.ac
    ac.incr_calls_started()
    let done = result.done
    result.done = function(b: balancer::DoneInfo) {
        if (b.err != nil) and (b.err != io::eof) {
            ac.incr_calls_failed()
        } else {
            ac.incr_calls_succeeded()
        }
        if done != nil {
            done(b)
        }
    }
}

struct Pick {
    transport: transport::ClientTransport,
    result: balancer::PickResult,
    blocked: boolean,
}

// pick returns the transport that will be used for the RPC.
// It may block in the following cases:
// - there's no picker
// - the current picker returns ErrNoSubConnAvailable
// - the current picker returns other errors and failfast is false.
// - the subConn returned by the current picker is not READY
// When one of these situations happens, pick blocks until the picker gets updated.
function (pw: &PickerWrapper).pick(ctx: context::Context, failfast: boolean, info: balancer::PickInfo) -> (Pick, Error) {
    let mutable ch: Channel<struct {}> = nil
    let mutable last_pick_err: Error = nil
    let mutable pick_blocked = false
    loop {
        let pg = pw.picker_gen.load()
        if pg == nil {
            return (Pick {}, err_client_conn_closing)
        }
        if pg.picker == nil {
            ch = pg.blocking_ch
        }
        if ch == pg.blocking_ch {
            wait race {
                ctx.done().receive() => {
                    let mutable err_str: string = ""
                    if last_pick_err != nil {
                        err_str = "latest balancer error: " + last_pick_err.error()
                    } else {
                        err_str = fmt::sprintf("%v while waiting for connections to become ready", ctx.err())
                    }
                    when ctx.err() is {
                        context::deadline_exceeded => {
                            return (Pick {}, status::error_val(codes::DEADLINE_EXCEEDED, err_str))
                        }
                        context::canceled => {
                            return (Pick {}, status::error_val(codes::CANCELED, err_str))
                        }
                    }
                }
                ch.receive() => {
                }
            }
            continue
        }
        if ch != nil {
            pick_blocked = true
        }
        ch = pg.blocking_ch
        let p = pg.picker
        let (pick_result, mutable err) = p.pick(info)
        if err != nil {
            if err == balancer::err_no_sub_conn_available {
                continue
            }
            {
                let (st, ok) = status::from_error(err)
                if ok {
                    if istatus::is_restricted_control_plane_code(st) {
                        err = status::errorf(codes::INTERNAL, "received picker error with illegal status: %v", err)
                    }
                    return (Pick {}, DropError { Error: err })
                }
            }
            if not failfast {
                last_pick_err = err
                continue
            }
            return (Pick {}, status::error_val(codes::UNAVAILABLE, err.error()))
        }
        let (acbw, ok_1) = try_as<&AcBalancerWrapper>(pick_result.sub_conn)
        if not ok_1 {
            logger.errorf("subconn returned from pick is type %T, not *acBalancerWrapper", pick_result.sub_conn)
            continue
        }
        {
            let t = acbw.ac.get_ready_transport()
            if t != nil {
                if channelz::is_on() {
                    done_channelz_wrapper(acbw, &pick_result)
                }
                return (Pick { transport: t, result: pick_result, blocked: pick_blocked }, nil)
            }
        }
        if pick_result.done != nil {
            pick_result.done(balancer::DoneInfo {})
        }
        if logger.v(2) {
            logger.infof("blockingPicker: the picked transport is not ready, loop back to repick")
        }
    }
}

function (pw: &PickerWrapper).close_1() {
    let old = pw.picker_gen.swap(nil)
    close(old.blocking_ch)
}

// reset clears the pickerWrapper and prepares it for being used again when idle
// mode is exited.
function (pw: &PickerWrapper).reset() {
    let old = pw.picker_gen.swap(&PickerGeneration { blocking_ch: Channel<struct {}>::new() })
    close(old.blocking_ch)
}

// dropError is a wrapper error that indicates the LB policy wishes to drop the
// RPC and not retry it.
struct DropError {
    private Error,
}
