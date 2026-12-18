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

module grpcutil

import strconv
import time

const MAX_TIMEOUT_VALUE: int64 = 100000000 - 1

// div does integer division and round-up the result. Note that this is
// equivalent to (d+r-1)/r but has less chance to overflow.
function div(d: time::Duration, r: time::Duration) -> int64 {
    if (d % r) > 0 {
        return (((d / r) + 1) as int64)
    }
    return ((d / r) as int64)
}

// EncodeDuration encodes the duration to the format grpc-timeout header
// accepts.
//
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests
export function encode_duration(t: time::Duration) -> string {
    if t <= 0 {
        return "0n"
    }
    {
        let d = div(t, time::NANOSECOND)
        if d <= MAX_TIMEOUT_VALUE {
            return strconv::format_int(d, 10) + "n"
        }
    }
    {
        let d_1 = div(t, time::MICROSECOND)
        if d_1 <= MAX_TIMEOUT_VALUE {
            return strconv::format_int(d_1, 10) + "u"
        }
    }
    {
        let d_2 = div(t, time::MILLISECOND)
        if d_2 <= MAX_TIMEOUT_VALUE {
            return strconv::format_int(d_2, 10) + "m"
        }
    }
    {
        let d_3 = div(t, time::SECOND)
        if d_3 <= MAX_TIMEOUT_VALUE {
            return strconv::format_int(d_3, 10) + "S"
        }
    }
    {
        let d_4 = div(t, time::MINUTE)
        if d_4 <= MAX_TIMEOUT_VALUE {
            return strconv::format_int(d_4, 10) + "M"
        }
    }
    return strconv::format_int(div(t, time::HOUR), 10) + "H"
}
