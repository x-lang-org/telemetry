// Copyright 2018 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module trace

import context
import fmt
import "go.opencensus.io/trace"
import "golang.org/x/xerrors"
import "google.golang.org/api/googleapi"
import "google.golang.org/genproto/googleapis/rpc/code"
import "google.golang.org/grpc/status"

// StartSpan adds a span to the trace with the given name.
export function start_span(mutable ctx: context::Context, name: string) -> context::Context {
    (ctx, _) = trace::start_span(ctx, name)
    return ctx
}

// EndSpan ends a span with the given error.
export function end_span(ctx: context::Context, err: Error) {
    let span = trace::from_context(ctx)
    if err != nil {
        span.set_status(to_status(err))
    }
    span.end()
}

// toStatus interrogates an error and converts it to an appropriate
// OpenCensus status.
function to_status(err: Error) -> trace::Status {
    let err2: &googleapi::ErrorValue = nil
    {
        let ok = xerrors::as_(err, &err2)
        if ok {
            return trace::Status { code: http_status_code_to_oc_code(err2.code), message: err2.message }
        } else {
            {
                let (s, ok_1) = status::from_error(err)
                if ok_1 {
                    return trace::Status { code: (s.code() as int32), message: s.message() }
                } else {
                    return trace::Status { code: (code::CODE_UNKNOWN as int32), message: err.error() }
                }
            }
        }
    }
}

// TODO(deklerk): switch to using OpenCensus function when it becomes available.
// Reference: https://github.com/googleapis/googleapis/blob/26b634d2724ac5dd30ae0b0cbfb01f07f2e4050e/google/rpc/code.proto
function http_status_code_to_oc_code(http_status_code: integer) -> int32 {
    when http_status_code is {
        200 => {
            return (code::CODE_OK as int32)
        }
        499 => {
            return (code::CODE_CANCELLED as int32)
        }
        500 => {
            return (code::CODE_UNKNOWN as int32)
        }
        400 => {
            return (code::CODE_INVALID_ARGUMENT as int32)
        }
        504 => {
            return (code::CODE_DEADLINE_EXCEEDED as int32)
        }
        404 => {
            return (code::CODE_NOT_FOUND as int32)
        }
        409 => {
            return (code::CODE_ALREADY_EXISTS as int32)
        }
        403 => {
            return (code::CODE_PERMISSION_DENIED as int32)
        }
        401 => {
            return (code::CODE_UNAUTHENTICATED as int32)
        }
        429 => {
            return (code::CODE_RESOURCE_EXHAUSTED as int32)
        }
        501 => {
            return (code::CODE_UNIMPLEMENTED as int32)
        }
        503 => {
            return (code::CODE_UNAVAILABLE as int32)
        }
        _ => {
            return (code::CODE_UNKNOWN as int32)
        }
    }
}

// TODO: (odeke-em): perhaps just pass around spans due to the cost
// incurred from using trace.FromContext(ctx) yet we could avoid
// throwing away the work done by ctx, span := trace.StartSpan.
export function trace_printf(ctx: context::Context, attr_map: {string: any}, format: string, args: [any]...) {
    let mutable attrs: [trace::Attribute] = nil
    for (k, v) in attr_map {
        let mutable a: trace::Attribute = trace::Attribute {}
        when v is {
            string as v_1 => {
                a = trace::string_attribute(k, v_1)
            }
            boolean as v_1 => {
                a = trace::bool_attribute(k, v_1)
            }
            integer as v_1 => {
                a = trace::int64_attribute(k, (v_1 as int64))
            }
            int64 as v_1 => {
                a = trace::int64_attribute(k, v_1)
            }
            _ => {
                let v_1 = v
                a = trace::string_attribute(k, fmt::sprintf("%#v", v_1))
            }
        }
        attrs = attrs.appending(a)
    }
    trace::from_context(ctx).annotatef(attrs, format, args...)
}
