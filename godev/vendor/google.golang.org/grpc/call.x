/*
 *
 * Copyright 2014 gRPC authors.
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

// Invoke sends the RPC request on the wire and returns after response is
// received.  This is typically called by generated code.
//
// All errors returned by Invoke are compatible with the status package.
export function (cc: &ClientConn).invoke(ctx: context::Context, method_1: string, args: any, reply: any, mutable opts: [CallOption]...) -> Error {
    opts = combine(cc.dopts.call_options, opts)
    if cc.dopts.unary_int != nil {
        return cc.dopts.unary_int(ctx, method_1, args, reply, cc, invoke_1, opts...)
    }
    return invoke_1(ctx, method_1, args, reply, cc, opts...)
}

function combine(o1: [CallOption], o2: [CallOption]) -> [CallOption] {
    if o1.length() == 0 {
        return o2
    } else if o2.length() == 0 {
        return o1
    }
    let ret = ([CallOption])::with_length(o1.length() + o2.length())
    ret.copy_from(o1)
    ret[o1.length()..].copy_from(o2)
    return ret
}

// Invoke sends the RPC request on the wire and returns after response is
// received.  This is typically called by generated code.
//
// DEPRECATED: Use ClientConn.Invoke instead.
export function invoke(ctx: context::Context, method_1: string, args: any, reply: any, cc: &ClientConn, opts: [CallOption]...) -> Error {
    return cc.invoke(ctx, method_1, args, reply, opts...)
}

let unary_stream_desc = &StreamDesc { server_streams: false, client_streams: false }

function invoke_1(ctx: context::Context, method_1: string, req: any, reply: any, cc: &ClientConn, opts: [CallOption]...) -> Error {
    let (cs, err) = new_client_stream_1(ctx, unary_stream_desc, cc, method_1, opts...)
    if err != nil {
        return err
    }
    {
        let err_1 = cs.send_msg(req)
        if err_1 != nil {
            return err_1
        }
    }
    return cs.recv_msg(reply)
}
