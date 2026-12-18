/*
 *
 * Copyright 2018 gRPC authors.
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

module grpcutil

import errors
import strings

// ParseMethod splits service and method from the input. It expects format
// "/service/method".
export function parse_method(mutable method_name: string) -> (string, string, Error) {
    if not strings::has_prefix(method_name, "/") {
        return ("", "", errors::new("invalid method name: should start with /"))
    }
    method_name = method_name[1..]
    let pos = strings::last_index(method_name, "/")
    if pos < 0 {
        return ("", "", errors::new("invalid method name: suffix /method is missing"))
    }
    return (method_name[..<pos], method_name[pos + 1..], nil)
}

// baseContentType is the base content-type for gRPC.  This is a valid
// content-type on its own, but can also include a content-subtype such as
// "proto" as a suffix after "+" or ";".  See
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests
// for more details.
const BASE_CONTENT_TYPE = "application/grpc"

// ContentSubtype returns the content-subtype for the given content-type.  The
// given content-type must be a valid content-type that starts with
// "application/grpc". A content-subtype will follow "application/grpc" after a
// "+" or ";". See
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests for
// more details.
//
// If contentType is not a valid content-type for gRPC, the boolean
// will be false, otherwise true. If content-type == "application/grpc",
// "application/grpc+", or "application/grpc;", the boolean will be true,
// but no content-subtype will be returned.
//
// contentType is assumed to be lowercase already.
export function content_subtype(content_type_1: string) -> (string, boolean) {
    if content_type_1 == BASE_CONTENT_TYPE {
        return ("", true)
    }
    if not strings::has_prefix(content_type_1, BASE_CONTENT_TYPE) {
        return ("", false)
    }
    when content_type_1[BASE_CONTENT_TYPE.length()] is {
        '+' | ';' => {
            return (content_type_1[BASE_CONTENT_TYPE.length() + 1..], true)
        }
        _ => {
            return ("", false)
        }
    }
}

// ContentType builds full content type with the given sub-type.
//
// contentSubtype is assumed to be lowercase
export function content_type(content_subtype_1: string) -> string {
    if content_subtype_1 == "" {
        return BASE_CONTENT_TYPE
    }
    return BASE_CONTENT_TYPE + "+" + content_subtype_1
}
