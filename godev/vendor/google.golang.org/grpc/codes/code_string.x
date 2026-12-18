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

module codes

import strconv
import "google.golang.org/grpc/internal"

function init() {
    internal::canonical_string = canonical_string
}

export function (c: Code).string() -> string {
    when c is {
        OK => {
            return "OK"
        }
        CANCELED => {
            return "Canceled"
        }
        UNKNOWN => {
            return "Unknown"
        }
        INVALID_ARGUMENT => {
            return "InvalidArgument"
        }
        DEADLINE_EXCEEDED => {
            return "DeadlineExceeded"
        }
        NOT_FOUND => {
            return "NotFound"
        }
        ALREADY_EXISTS => {
            return "AlreadyExists"
        }
        PERMISSION_DENIED => {
            return "PermissionDenied"
        }
        RESOURCE_EXHAUSTED => {
            return "ResourceExhausted"
        }
        FAILED_PRECONDITION => {
            return "FailedPrecondition"
        }
        ABORTED => {
            return "Aborted"
        }
        OUT_OF_RANGE => {
            return "OutOfRange"
        }
        UNIMPLEMENTED => {
            return "Unimplemented"
        }
        INTERNAL => {
            return "Internal"
        }
        UNAVAILABLE => {
            return "Unavailable"
        }
        DATA_LOSS => {
            return "DataLoss"
        }
        UNAUTHENTICATED => {
            return "Unauthenticated"
        }
        _ => {
            return "Code(" + strconv::format_int((c as int64), 10) + ")"
        }
    }
}

function canonical_string(c: Code) -> string {
    when c is {
        OK => {
            return "OK"
        }
        CANCELED => {
            return "CANCELLED"
        }
        UNKNOWN => {
            return "UNKNOWN"
        }
        INVALID_ARGUMENT => {
            return "INVALID_ARGUMENT"
        }
        DEADLINE_EXCEEDED => {
            return "DEADLINE_EXCEEDED"
        }
        NOT_FOUND => {
            return "NOT_FOUND"
        }
        ALREADY_EXISTS => {
            return "ALREADY_EXISTS"
        }
        PERMISSION_DENIED => {
            return "PERMISSION_DENIED"
        }
        RESOURCE_EXHAUSTED => {
            return "RESOURCE_EXHAUSTED"
        }
        FAILED_PRECONDITION => {
            return "FAILED_PRECONDITION"
        }
        ABORTED => {
            return "ABORTED"
        }
        OUT_OF_RANGE => {
            return "OUT_OF_RANGE"
        }
        UNIMPLEMENTED => {
            return "UNIMPLEMENTED"
        }
        INTERNAL => {
            return "INTERNAL"
        }
        UNAVAILABLE => {
            return "UNAVAILABLE"
        }
        DATA_LOSS => {
            return "DATA_LOSS"
        }
        UNAUTHENTICATED => {
            return "UNAUTHENTICATED"
        }
        _ => {
            return "CODE(" + strconv::format_int((c as int64), 10) + ")"
        }
    }
}
