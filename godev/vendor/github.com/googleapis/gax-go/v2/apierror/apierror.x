// Copyright 2021, Google Inc.
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//
//     * Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//     * Redistributions in binary form must reproduce the above
// copyright notice, this list of conditions and the following disclaimer
// in the documentation and/or other materials provided with the
// distribution.
//     * Neither the name of Google Inc. nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

// Package apierror implements a wrapper error for parsing error details from
// API calls. Both HTTP & gRPC status errors are supported.
//
// For examples of how to use [APIError] with client libraries please reference
// [Inspecting errors](https://pkg.go.dev/cloud.google.com/go#hdr-Inspecting_errors)
// in the client library documentation.

module apierror

import errors
import fmt
import strings
import "github.com/googleapis/gax-go/v2/apierror/internal/proto" as jsonerror
import "google.golang.org/api/googleapi"
import "google.golang.org/genproto/googleapis/rpc/errdetails"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/status"
import "google.golang.org/protobuf/encoding/protojson"
import "google.golang.org/protobuf/proto"

// ErrDetails holds the google/rpc/error_details.proto messages.
export struct ErrDetails {
    export error_info: &errdetails::ErrorInfo `json:"ErrorInfo" xml:"ErrorInfo,xdefault"`,
    export bad_request: &errdetails::BadRequest `json:"BadRequest" xml:"BadRequest,xdefault"`,
    export precondition_failure: &errdetails::PreconditionFailure `json:"PreconditionFailure" xml:"PreconditionFailure,xdefault"`,
    export quota_failure: &errdetails::QuotaFailure `json:"QuotaFailure" xml:"QuotaFailure,xdefault"`,
    export retry_info: &errdetails::RetryInfo `json:"RetryInfo" xml:"RetryInfo,xdefault"`,
    export resource_info: &errdetails::ResourceInfo `json:"ResourceInfo" xml:"ResourceInfo,xdefault"`,
    export request_info: &errdetails::RequestInfo `json:"RequestInfo" xml:"RequestInfo,xdefault"`,
    export debug_info: &errdetails::DebugInfo `json:"DebugInfo" xml:"DebugInfo,xdefault"`,
    export help: &errdetails::Help `json:"Help" xml:"Help,xdefault"`,
    export localized_message: &errdetails::LocalizedMessage `json:"LocalizedMessage" xml:"LocalizedMessage,xdefault"`,
    export unknown: [any] `json:"Unknown" xml:"Unknown,xdefault"`,
}

// ErrMessageNotFound is used to signal ExtractProtoMessage found no matching messages.
export let err_message_not_found = errors::new("message not found")

// ExtractProtoMessage provides a mechanism for extracting protobuf messages from the
// Unknown error details. If ExtractProtoMessage finds an unknown message of the same type,
// the content of the message is copied to the provided message.
//
// ExtractProtoMessage will return ErrMessageNotFound if there are no message matching the
// protocol buffer type of the provided message.
export function (e: ErrDetails).extract_proto_message(v: proto::Message) -> Error {
    if v == nil {
        return err_message_not_found
    }
    for elem in e.unknown {
        {
            let (elem_proto, ok) = try_as<proto::Message>(elem)
            if ok {
                if v.proto_reflect().type() == elem_proto.proto_reflect().type() {
                    proto::merge(v, elem_proto)
                    return nil
                }
            }
        }
    }
    return err_message_not_found
}

export function (e: ErrDetails).string() -> string {
    let d: strings::Builder = strings::Builder {}
    if e.error_info != nil {
        d.write_string(fmt::sprintf("error details: name = ErrorInfo reason = %s domain = %s metadata = %s\n", e.error_info.get_reason(), e.error_info.get_domain(), e.error_info.get_metadata()))
    }
    if e.bad_request != nil {
        let v = e.bad_request.get_field_violations()
        let mutable f: [string] = nil
        let mutable desc: [string] = nil
        for x in v {
            f = f.appending(x.get_field())
            desc = desc.appending(x.get_description())
        }
        d.write_string(fmt::sprintf("error details: name = BadRequest field = %s desc = %s\n", strings::join(f, " "), strings::join(desc, " ")))
    }
    if e.precondition_failure != nil {
        let v_1 = e.precondition_failure.get_violations()
        let mutable t: [string] = nil
        let mutable s: [string] = nil
        let mutable desc_1: [string] = nil
        for x_1 in v_1 {
            t = t.appending(x_1.get_type())
            s = s.appending(x_1.get_subject())
            desc_1 = desc_1.appending(x_1.get_description())
        }
        d.write_string(fmt::sprintf("error details: name = PreconditionFailure type = %s subj = %s desc = %s\n", strings::join(t, " "), strings::join(s, " "), strings::join(desc_1, " ")))
    }
    if e.quota_failure != nil {
        let v_2 = e.quota_failure.get_violations()
        let mutable s_1: [string] = nil
        let mutable desc_2: [string] = nil
        for x_2 in v_2 {
            s_1 = s_1.appending(x_2.get_subject())
            desc_2 = desc_2.appending(x_2.get_description())
        }
        d.write_string(fmt::sprintf("error details: name = QuotaFailure subj = %s desc = %s\n", strings::join(s_1, " "), strings::join(desc_2, " ")))
    }
    if e.request_info != nil {
        d.write_string(fmt::sprintf("error details: name = RequestInfo id = %s data = %s\n", e.request_info.get_request_id(), e.request_info.get_serving_data()))
    }
    if e.resource_info != nil {
        d.write_string(fmt::sprintf("error details: name = ResourceInfo type = %s resourcename = %s owner = %s desc = %s\n", e.resource_info.get_resource_type(), e.resource_info.get_resource_name(), e.resource_info.get_owner(), e.resource_info.get_description()))
    }
    if e.retry_info != nil {
        d.write_string(fmt::sprintf("error details: retry in %s\n", e.retry_info.get_retry_delay().as_duration()))
    }
    if e.unknown != nil {
        let mutable s_2: [string] = nil
        for x_3 in e.unknown {
            s_2 = s_2.appending(fmt::sprintf("%v", x_3))
        }
        d.write_string(fmt::sprintf("error details: name = Unknown  desc = %s\n", strings::join(s_2, " ")))
    }
    if e.debug_info != nil {
        d.write_string(fmt::sprintf("error details: name = DebugInfo detail = %s stack = %s\n", e.debug_info.get_detail(), strings::join(e.debug_info.get_stack_entries(), " ")))
    }
    if e.help != nil {
        let mutable desc_3: [string] = nil
        let mutable url: [string] = nil
        for x_4 in e.help.links {
            desc_3 = desc_3.appending(x_4.get_description())
            url = url.appending(x_4.get_url())
        }
        d.write_string(fmt::sprintf("error details: name = Help desc = %s url = %s\n", strings::join(desc_3, " "), strings::join(url, " ")))
    }
    if e.localized_message != nil {
        d.write_string(fmt::sprintf("error details: name = LocalizedMessage locale = %s msg = %s\n", e.localized_message.get_locale(), e.localized_message.get_message()))
    }
    return d.string()
}

// APIError wraps either a gRPC Status error or a HTTP googleapi.Error. It
// implements error and Status interfaces.
export struct APIError {
    err: Error,
    status: &status::Status,
    http_err: &googleapi::ErrorValue,
    details_field: ErrDetails,
}

// Details presents the error details of the APIError.
export function (a: &APIError).details() -> ErrDetails {
    return a.details_field
}

// Unwrap extracts the original error.
export function (a: &APIError).unwrap() -> Error {
    return a.err
}

// Error returns a readable representation of the APIError.
export function (a: &APIError).error() -> string {
    let mutable msg: string = ""
    if a.http_err != nil {
        msg = fmt::sprintf("googleapi: Error %d: %s", a.http_err.code, a.http_err.message)
    } else if a.status != nil {
        msg = a.err.error()
    }
    return strings::trim_space(fmt::sprintf("%s\n%s", msg, a.details_field))
}

// GRPCStatus extracts the underlying gRPC Status error.
// This method is necessary to fulfill the interface
// described in https://pkg.go.dev/google.golang.org/grpc/status#FromError.
export function (a: &APIError).grpc_status() -> &status::Status {
    return a.status
}

// Reason returns the reason in an ErrorInfo.
// If ErrorInfo is nil, it returns an empty string.
export function (a: &APIError).reason() -> string {
    return a.details_field.error_info.get_reason()
}

// Domain returns the domain in an ErrorInfo.
// If ErrorInfo is nil, it returns an empty string.
export function (a: &APIError).domain() -> string {
    return a.details_field.error_info.get_domain()
}

// Metadata returns the metadata in an ErrorInfo.
// If ErrorInfo is nil, it returns nil.
export function (a: &APIError).metadata() -> {string: string} {
    return a.details_field.error_info.get_metadata()
}

// setDetailsFromError parses a Status error or a googleapi.Error
// and sets status and details or httpErr and details, respectively.
// It returns false if neither Status nor googleapi.Error can be parsed.
// When err is a googleapi.Error, the status of the returned error will
// be set to an Unknown error, rather than nil, since a nil code is
// interpreted as OK in the gRPC status package.
function (mutable a: &APIError).set_details_from_error(err: Error) -> boolean {
    let (st, is_status) = status::from_error(err)
    let herr: &googleapi::ErrorValue = nil
    let is_http_err = errors::as(err, &herr)
    when {
        is_status => {
            a.status = st
            a.details_field = parse_details(st.details())
        }
        is_http_err => {
            a.http_err = herr
            a.details_field = parse_http_details(herr)
            a.status = status::new(codes::UNKNOWN, herr.message)
        }
        _ => {
            return false
        }
    }
    return true
}

// FromError parses a Status error or a googleapi.Error and builds an
// APIError, wrapping the provided error in the new APIError. It
// returns false if neither Status nor googleapi.Error can be parsed.
export function from_error(err: Error) -> (&APIError, boolean) {
    return parse_error(err, true)
}

// ParseError parses a Status error or a googleapi.Error and builds an
// APIError. If wrap is true, it wraps the error in the new APIError.
// It returns false if neither Status nor googleapi.Error can be parsed.
export function parse_error(err: Error, wrap: boolean) -> (&APIError, boolean) {
    if err == nil {
        return (nil, false)
    }
    let mutable ae = APIError {}
    if wrap {
        ae = APIError { err: err }
    }
    if not ae.set_details_from_error(err) {
        return (nil, false)
    }
    return (&ae, true)
}

// parseDetails accepts a slice of interface{} that should be backed by some
// sort of proto.Message that can be cast to the google/rpc/error_details.proto
// types.
//
// This is for internal use only.
function parse_details(details: [any]) -> ErrDetails {
    let mutable ed: ErrDetails = ErrDetails {}
    for d in details {
        when d is {
            &errdetails::ErrorInfo as d_1 => {
                ed.error_info = d_1
            }
            &errdetails::BadRequest as d_1 => {
                ed.bad_request = d_1
            }
            &errdetails::PreconditionFailure as d_1 => {
                ed.precondition_failure = d_1
            }
            &errdetails::QuotaFailure as d_1 => {
                ed.quota_failure = d_1
            }
            &errdetails::RetryInfo as d_1 => {
                ed.retry_info = d_1
            }
            &errdetails::ResourceInfo as d_1 => {
                ed.resource_info = d_1
            }
            &errdetails::RequestInfo as d_1 => {
                ed.request_info = d_1
            }
            &errdetails::DebugInfo as d_1 => {
                ed.debug_info = d_1
            }
            &errdetails::Help as d_1 => {
                ed.help = d_1
            }
            &errdetails::LocalizedMessage as d_1 => {
                ed.localized_message = d_1
            }
            _ => {
                let d_1 = d
                ed.unknown = ed.unknown.appending(d_1)
            }
        }
    }
    return ed
}

// parseHTTPDetails will convert the given googleapi.Error into the protobuf
// representation then parse the Any values that contain the error details.
//
// This is for internal use only.
function parse_http_details(gae: &googleapi::ErrorValue) -> ErrDetails {
    let e = &jsonerror::ErrorValue {}
    {
        let err = protojson::unmarshal((gae.body as [byte]), e)
        if err != nil {
            return ErrDetails {}
        }
    }
    let mutable details = ([any])::with_length(0)
    for any_1 in e.get_error().get_details() {
        let (m, err_1) = any_1.unmarshal_new()
        if err_1 != nil {
            continue
        }
        details = details.appending(m)
    }
    return parse_details(details)
}

// HTTPCode returns the underlying HTTP response status code. This method returns
// `-1` if the underlying error is a [google.golang.org/grpc/status.Status]. To
// check gRPC error codes use [google.golang.org/grpc/status.Code].
export function (a: &APIError).http_code() -> integer {
    if a.http_err == nil {
        return -1
    }
    return a.http_err.code
}
