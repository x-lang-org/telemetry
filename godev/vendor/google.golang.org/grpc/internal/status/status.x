/*
 *
 * Copyright 2020 gRPC authors.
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

import errors
import fmt
import "google.golang.org/genproto/googleapis/rpc/status" as spb
import "google.golang.org/grpc/codes"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/protoadapt"
import "google.golang.org/protobuf/types/known/anypb"

// Status represents an RPC status code, message, and details.  It is immutable
// and should be created with New, Newf, or FromProto.
export struct Status {
    s: &spb::Status,
}

// NewWithProto returns a new status including details from statusProto.  This
// is meant to be used by the gRPC library only.
export function new_with_proto(code: codes::Code, message: string, status_proto: [string]) -> &Status {
    if status_proto.length() != 1 {
        return &Status { s: &spb::Status { code: (code as int32), message: message } }
    }
    let st = &spb::Status {}
    {
        let err_1 = proto::unmarshal((status_proto[0] as [byte]), st)
        if err_1 != nil {
            return &Status { s: &spb::Status { code: (code as int32), message: message } }
        }
    }
    if st.code == (code as int32) {
        return &Status { s: st }
    }
    return &Status { s: &spb::Status { code: (codes::INTERNAL as int32), message: fmt::sprintf("grpc-status-details-bin mismatch: grpc-status=%v, grpc-message=%q, grpc-status-details-bin=%+v", code, message, st) } }
}

// New returns a Status representing c and msg.
export function new(c: codes::Code, msg: string) -> &Status {
    return &Status { s: &spb::Status { code: (c as int32), message: msg } }
}

// Newf returns New(c, fmt.Sprintf(format, a...)).
export function newf(c: codes::Code, format: string, a: [any]...) -> &Status {
    return new(c, fmt::sprintf(format, a...))
}

// FromProto returns a Status representing s.
export function from_proto(s: &spb::Status) -> &Status {
    return &Status { s: assert_as<&spb::Status>(proto::clone(s)) }
}

// Err returns an error representing c and msg.  If c is OK, returns nil.
export function err(c: codes::Code, msg: string) -> Error {
    return new(c, msg).err()
}

// Errorf returns Error(c, fmt.Sprintf(format, a...)).
export function errorf(c: codes::Code, format: string, a: [any]...) -> Error {
    return err(c, fmt::sprintf(format, a...))
}

// Code returns the status code contained in s.
export function (s: &Status).code() -> codes::Code {
    if (s == nil) or (s.s == nil) {
        return codes::OK
    }
    return (s.s.code as codes::Code)
}

// Message returns the message contained in s.
export function (s: &Status).message() -> string {
    if (s == nil) or (s.s == nil) {
        return ""
    }
    return s.s.message
}

// Proto returns s's status as an spb.Status proto message.
export function (s: &Status).proto() -> &spb::Status {
    if s == nil {
        return nil
    }
    return assert_as<&spb::Status>(proto::clone(s.s))
}

// Err returns an immutable error representing s; returns nil if s.Code() is OK.
export function (s: &Status).err() -> Error {
    if s.code() == codes::OK {
        return nil
    }
    return &ErrorValue { s: s }
}

// WithDetails returns a new status with the provided details messages appended to the status.
// If any errors are encountered, it returns nil and the first error encountered.
export function (s: &Status).with_details(details: [protoadapt::MessageV1]...) -> (&Status, Error) {
    if s.code() == codes::OK {
        return (nil, errors::new("no error details for status with code OK"))
    }
    let mutable p = s.proto()
    for detail in details {
        let (m, err_1) = anypb::new(protoadapt::message_v2_of(detail))
        if err_1 != nil {
            return (nil, err_1)
        }
        p.details = p.details.appending(m)
    }
    return (&Status { s: p }, nil)
}

// Details returns a slice of details messages attached to the status.
// If a detail cannot be decoded, the error is returned in place of the detail.
// If the detail can be decoded, the proto message returned is of the same
// type that was given to WithDetails().
export function (s: &Status).details() -> [any] {
    if (s == nil) or (s.s == nil) {
        return nil
    }
    let mutable details = ([any])::with_capacity(s.s.details.length())
    for any_1 in s.s.details {
        let (detail, err_1) = any_1.unmarshal_new()
        if err_1 != nil {
            details = details.appending(err_1)
            continue
        }
        details = details.appending(protoadapt::message_v1_of(detail))
    }
    return details
}

export function (s: &Status).string() -> string {
    return fmt::sprintf("rpc error: code = %s desc = %s", s.code(), s.message())
}

// Error wraps a pointer of a status proto. It implements error and Status,
// and a nil *Error should never be returned by this package.
export struct ErrorValue {
    s: &Status,
}

export function (e: &ErrorValue).error() -> string {
    return e.s.string()
}

// GRPCStatus returns the Status represented by se.
export function (e: &ErrorValue).grpc_status() -> &Status {
    return e.s
}

// Is implements future error.Is functionality.
// A Error is equivalent if the code and message are identical.
export function (e: &ErrorValue).is(target: Error) -> boolean {
    let (tse, ok) = try_as<&ErrorValue>(target)
    if not ok {
        return false
    }
    return proto::equal(e.s.s, tse.s.s)
}

// IsRestrictedControlPlaneCode returns whether the status includes a code
// restricted for control plane usage as defined by gRFC A54.
export function is_restricted_control_plane_code(s: &Status) -> boolean {
    when s.code() is {
        codes::INVALID_ARGUMENT | codes::NOT_FOUND | codes::ALREADY_EXISTS | codes::FAILED_PRECONDITION | codes::ABORTED | codes::OUT_OF_RANGE | codes::DATA_LOSS => {
            return true
        }
    }
    return false
}

// RawStatusProto returns the internal protobuf message for use by gRPC itself.
export function raw_status_proto(s: &Status) -> &spb::Status {
    if s == nil {
        return nil
    }
    return s.s
}
