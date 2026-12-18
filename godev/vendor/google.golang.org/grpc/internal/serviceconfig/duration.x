/*
 *
 * Copyright 2023 gRPC authors.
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

module serviceconfig

import encoding.json
import fmt
import math
import strconv
import strings
import time

// Duration defines JSON marshal and unmarshal methods to conform to the
// protobuf JSON spec defined [here].
//
// [here]: https://protobuf.dev/reference/protobuf/google.protobuf/#duration
export type Duration = time::Duration

export function (d: Duration).string() -> string {
    return fmt::sprint((d as time::Duration))
}

// MarshalJSON converts from d to a JSON string output.
export function (d: Duration).marshal_json() -> ([byte], Error) {
    let mutable ns = (d as time::Duration).nanoseconds()
    let mutable sec = ns / (time::SECOND as int64)
    ns = ns % (time::SECOND as int64)
    let mutable sign: string = ""
    if (sec < 0) or (ns < 0) {
        (sign, sec, ns) = ("-", -1 * sec, -1 * ns)
    }
    let mutable str = fmt::sprintf("%s%d.%09d", sign, sec, ns)
    str = strings::trim_suffix(str, "000")
    str = strings::trim_suffix(str, "000")
    str = strings::trim_suffix(str, ".000")
    return ((fmt::sprintf("\"%ss\"", str) as [byte]), nil)
}

// UnmarshalJSON unmarshals b as a duration JSON string into d.
export function (d: &Duration).unmarshal_json(b: [byte]) -> Error {
    let mutable s: string = ""
    {
        let mutable err = json::unmarshal(b, &s)
        if err != nil {
            return err
        }
    }
    if not strings::has_suffix(s, "s") {
        return fmt::errorf("malformed duration %q: missing seconds unit", s)
    }
    let mutable neg = false
    if s[0] == '-' {
        neg = true
        s = s[1..]
    }
    let ss = strings::split_n(s[..<s.length() - 1], ".", 3)
    if ss.length() > 2 {
        return fmt::errorf("malformed duration %q: too many decimals", s)
    }
    let mutable has_digits = false
    let mutable sec: int64 = 0
    let mutable ns: int64 = 0
    if ss[0].length() > 0 {
        let mutable err_1: Error = nil
        {
            (sec, err_1) = strconv::parse_int(ss[0], 10, 64)
            if err_1 != nil {
                return fmt::errorf("malformed duration %q: %v", s, err_1)
            }
        }
        const MAX_PROTO_SECONDS = 315_576_000_000
        if sec > MAX_PROTO_SECONDS {
            return fmt::errorf("out of range: %q", s)
        }
        has_digits = true
    }
    if (ss.length() == 2) and (ss[1].length() > 0) {
        if ss[1].length() > 9 {
            return fmt::errorf("malformed duration %q: too many digits after decimal", s)
        }
        let mutable err_2: Error = nil
        {
            (ns, err_2) = strconv::parse_int(ss[1], 10, 64)
            if err_2 != nil {
                return fmt::errorf("malformed duration %q: %v", s, err_2)
            }
        }
        {
            let mutable i = 9
            while i > ss[1].length() {
                ns *= 10
                i -= 1
            }
        }
        has_digits = true
    }
    if not has_digits {
        return fmt::errorf("malformed duration %q: contains no numbers", s)
    }
    if neg {
        sec *= -1
        ns *= -1
    }
    const MAX_SECONDS = math::MAX_INT64 / (time::SECOND as int64)
    const MAX_NANOS_AT_MAX_SECONDS = math::MAX_INT64 % (time::SECOND as int64)
    const MIN_SECONDS = math::MIN_INT64 / (time::SECOND as int64)
    const MIN_NANOS_AT_MIN_SECONDS = math::MIN_INT64 % (time::SECOND as int64)
    if (sec > MAX_SECONDS) or ((sec == MAX_SECONDS) and (ns >= MAX_NANOS_AT_MAX_SECONDS)) {
        *d = (math::MAX_INT64 as Duration)
    } else if (sec < MIN_SECONDS) or ((sec == MIN_SECONDS) and (ns <= MIN_NANOS_AT_MIN_SECONDS)) {
        *d = (math::MIN_INT64 as Duration)
    } else {
        *d = (((sec * (time::SECOND as int64)) + ns) as Duration)
    }
    return nil
}
