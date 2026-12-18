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

// Package status implements errors returned by gRPC.  These errors are
// serialized and transmitted on the wire between server and client, and allow
// for additional data to be transmitted via the Details field in the status
// proto.  gRPC service handlers should return an error created by this
// package, and gRPC clients should expect a corresponding error to be
// returned from the RPC call.
//
// This package upholds the invariants that a non-nil error may not
// contain an OK code, and an OK code must result in a nil error.

module status

import context
import errors
import fmt
import "google.golang.org/genproto/googleapis/rpc/status" as spb
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/internal/status"

// Status references google.golang.org/grpc/internal/status. It represents an
// RPC status code, message, and details.  It is immutable and should be
// created with New, Newf, or FromProto.
// https://godoc.org/google.golang.org/grpc/internal/status
export alias Status = status::Status

// New returns a Status representing c and msg.
export function new(c: codes::Code, msg: string) -> &Status {
    return status::new(c, msg)
}

// Newf returns New(c, fmt.Sprintf(format, a...)).
export function newf(c: codes::Code, format: string, a: [any]...) -> &Status {
    return new(c, fmt::sprintf(format, a...))
}

// Error returns an error representing c and msg.  If c is OK, returns nil.
export function error_val(c: codes::Code, msg: string) -> Error {
    return new(c, msg).err()
}

// Errorf returns Error(c, fmt.Sprintf(format, a...)).
export function errorf(c: codes::Code, format: string, a: [any]...) -> Error {
    return error_val(c, fmt::sprintf(format, a...))
}

// ErrorProto returns an error representing s.  If s.Code is OK, returns nil.
export function error_proto(s: &spb::Status) -> Error {
    return from_proto(s).err()
}

// FromProto returns a Status representing s.
export function from_proto(s: &spb::Status) -> &Status {
    return status::from_proto(s)
}

// FromError returns a Status representation of err.
//
//   - If err was produced by this package or implements the method `GRPCStatus()
//     *Status` and `GRPCStatus()` does not return nil, or if err wraps a type
//     satisfying this, the Status from `GRPCStatus()` is returned.  For wrapped
//     errors, the message returned contains the entire err.Error() text and not
//     just the wrapped status. In that case, ok is true.
//
//   - If err is nil, a Status is returned with codes.OK and no message, and ok
//     is true.
//
//   - If err implements the method `GRPCStatus() *Status` and `GRPCStatus()`
//     returns nil (which maps to Codes.OK), or if err wraps a type
//     satisfying this, a Status is returned with codes.Unknown and err's
//     Error() message, and ok is false.
//
//   - Otherwise, err is an error not compatible with this package.  In this
//     case, a Status is returned with codes.Unknown and err's Error() message,
//     and ok is false.
export function from_error(err: Error) -> (&Status, boolean) {
    if err == nil {
        return (nil, true)
    }
    interface Grpcstatus {
        function grpc_status() -> &Status
    }
    {
        let (gs, ok_1) = try_as<Grpcstatus>(err)
        if ok_1 {
            let grpc_status = gs.grpc_status()
            if grpc_status == nil {
                return (new(codes::UNKNOWN, err.error()), false)
            }
            return (grpc_status, true)
        }
    }
    let gs_1: Grpcstatus = nil
    if errors::as(err, &gs_1) {
        let grpc_status_1 = gs_1.grpc_status()
        if grpc_status_1 == nil {
            return (new(codes::UNKNOWN, err.error()), false)
        }
        let mutable p = grpc_status_1.proto()
        p.message = err.error()
        return (status::from_proto(p), true)
    }
    return (new(codes::UNKNOWN, err.error()), false)
}

// Convert is a convenience function which removes the need to handle the
// boolean return value from FromError.
export function convert(err: Error) -> &Status {
    let (s, _) = from_error(err)
    return s
}

// Code returns the Code of the error if it is a Status error or if it wraps a
// Status error. If that is not the case, it returns codes.OK if err is nil, or
// codes.Unknown otherwise.
export function code(err: Error) -> codes::Code {
    if err == nil {
        return codes::OK
    }
    return convert(err).code()
}

// FromContextError converts a context error or wrapped context error into a
// Status.  It returns a Status with codes.OK if err is nil, or a Status with
// codes.Unknown if err is non-nil and not a context error.
export function from_context_error(err: Error) -> &Status {
    if err == nil {
        return nil
    }
    if errors::is(err, context::deadline_exceeded) {
        return new(codes::DEADLINE_EXCEEDED, err.error())
    }
    if errors::is(err, context::canceled) {
        return new(codes::CANCELED, err.error())
    }
    return new(codes::UNKNOWN, err.error())
}
