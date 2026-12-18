// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import encoding.json
import fmt
import strings

const MAX_LIST_MEMBERS = 32
const LIST_DELIMITERS = ","
const MEMBER_DELIMITER = "="
const ERR_INVALID_KEY: ErrorConst = "invalid tracestate key"
const ERR_INVALID_VALUE: ErrorConst = "invalid tracestate value"
const ERR_INVALID_MEMBER: ErrorConst = "invalid tracestate list-member"
const ERR_MEMBER_NUMBER: ErrorConst = "too many list-members in tracestate"
const ERR_DUPLICATE: ErrorConst = "duplicate list-member in tracestate"

struct Member {
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export value: string `json:"Value" xml:"Value,xdefault"`,
}

// according to (chr = %x20 / (nblk-char = %x21-2B / %x2D-3C / %x3E-7E) )
// means (chr = %x20-2B / %x2D-3C / %x3E-7E) .
function check_value_char(v: byte) -> boolean {
    return (v >= '\x20') and (v <= '\x7e') and (v != '\x2c') and (v != '\x3d')
}

// according to (nblk-chr = %x21-2B / %x2D-3C / %x3E-7E) .
function check_value_last(v: byte) -> boolean {
    return (v >= '\x21') and (v <= '\x7e') and (v != '\x2c') and (v != '\x3d')
}

// based on the W3C Trace Context specification
//
//	value    = (0*255(chr)) nblk-chr
//	nblk-chr = %x21-2B / %x2D-3C / %x3E-7E
//	chr      = %x20 / nblk-chr
//
// see https://www.w3.org/TR/trace-context-1/#value
function check_value(val: string) -> boolean {
    let n = val.length()
    if (n == 0) or (n > 256) {
        return false
    }
    {
        let mutable i = 0
        while i < (n - 1) {
            if not check_value_char(val[i]) {
                return false
            }
            i += 1
        }
    }
    return check_value_last(val[n - 1])
}

function check_key_remain(key: string) -> boolean {
    for v in key {
        if v > 127 {
            return false
        }
        if is_alpha_num_ascii(v) {
            continue
        }
        when v is {
            '_' | '-' | '*' | '/' => {
                continue
            }
        }
        return false
    }
    return true
}

// according to
//
//	simple-key = lcalpha (0*255( lcalpha / DIGIT / "_" / "-"/ "*" / "/" ))
//	system-id = lcalpha (0*13( lcalpha / DIGIT / "_" / "-"/ "*" / "/" ))
//
// param n is remain part length, should be 255 in simple-key or 13 in system-id.
function check_key_part(key: string, n: integer) -> boolean {
    if key == "" {
        return false
    }
    let first = key[0]
    let mutable ret = key[1..].length() <= n
    ret = ret and (first >= 'a') and (first <= 'z')
    return ret and check_key_remain(key[1..])
}

function is_alpha_num_ascii<T: character | byte>(c: T) -> boolean {
    if (c >= 'a') and (c <= 'z') {
        return true
    }
    return (c >= '0') and (c <= '9')
}

// according to
//
//	tenant-id = ( lcalpha / DIGIT ) 0*240( lcalpha / DIGIT / "_" / "-"/ "*" / "/" )
//
// param n is remain part length, should be 240 exactly.
function check_key_tenant(key: string, n: integer) -> boolean {
    if key == "" {
        return false
    }
    return is_alpha_num_ascii(key[0]) and (key[1..].length() <= n) and check_key_remain(key[1..])
}

// based on the W3C Trace Context specification
//
//	key = simple-key / multi-tenant-key
//	simple-key = lcalpha (0*255( lcalpha / DIGIT / "_" / "-"/ "*" / "/" ))
//	multi-tenant-key = tenant-id "@" system-id
//	tenant-id = ( lcalpha / DIGIT ) (0*240( lcalpha / DIGIT / "_" / "-"/ "*" / "/" ))
//	system-id = lcalpha (0*13( lcalpha / DIGIT / "_" / "-"/ "*" / "/" ))
//	lcalpha    = %x61-7A ; a-z
//
// see https://www.w3.org/TR/trace-context-1/#tracestate-header.
function check_key(key: string) -> boolean {
    let (tenant, system, ok) = strings::cut(key, "@")
    if not ok {
        return check_key_part(key, 255)
    }
    return check_key_tenant(tenant, 240) and check_key_part(system, 13)
}

function new_member(key: string, value: string) -> (Member, Error) {
    if not check_key(key) {
        return (Member {}, ERR_INVALID_KEY)
    }
    if not check_value(value) {
        return (Member {}, ERR_INVALID_VALUE)
    }
    return (Member { key: key, value: value }, nil)
}

function parse_member(m: string) -> (Member, Error) {
    let (mutable key, mutable val, ok) = strings::cut(m, MEMBER_DELIMITER)
    if not ok {
        return (Member {}, fmt::errorf("%w: %s", ERR_INVALID_MEMBER, m))
    }
    key = strings::trim_left(key, " \t")
    val = strings::trim_right(val, " \t")
    let (result, e) = new_member(key, val)
    if e != nil {
        return (Member {}, fmt::errorf("%w: %s", ERR_INVALID_MEMBER, m))
    }
    return (result, nil)
}

// String encodes member into a string compliant with the W3C Trace Context
// specification.
export function (m: Member).string() -> string {
    return m.key + "=" + m.value
}

// TraceState provides additional vendor-specific trace identification
// information across different distributed tracing systems. It represents an
// immutable list consisting of key/value pairs, each pair is referred to as a
// list-member.
//
// TraceState conforms to the W3C Trace Context specification
// (https://www.w3.org/TR/trace-context-1). All operations that create or copy
// a TraceState do so by validating all input and will only produce TraceState
// that conform to the specification. Specifically, this means that all
// list-member's key/value pairs are valid, no duplicate list-members exist,
// and the maximum number of list-members (32) is not exceeded.
export struct TraceState {
    list: [Member],
}

let _: json::Marshaler = TraceState {}

// ParseTraceState attempts to decode a TraceState from the passed
// string. It returns an error if the input is invalid according to the W3C
// Trace Context specification.
export function parse_trace_state(mutable ts: string) -> (TraceState, Error) {
    if ts == "" {
        return (TraceState {}, nil)
    }
    let wrap_err = function(err: Error) -> Error {
        return fmt::errorf("failed to parse tracestate: %w", err)
    }
    let mutable members: [Member] = nil
    let mutable found = ({string: struct {}})::new()
    while ts != "" {
        let mutable member_str: string = ""
        (member_str, ts, _) = strings::cut(ts, LIST_DELIMITERS)
        if member_str == "" {
            continue
        }
        let (m, err_1) = parse_member(member_str)
        if err_1 != nil {
            return (TraceState {}, wrap_err(err_1))
        }
        {
            let (_, ok) = found[m.key]
            if ok {
                return (TraceState {}, wrap_err(ERR_DUPLICATE))
            }
        }
        found[m.key] = struct {} {}
        members = members.appending(m)
        {
            let n = members.length()
            if n > MAX_LIST_MEMBERS {
                return (TraceState {}, wrap_err(ERR_MEMBER_NUMBER))
            }
        }
    }
    return (TraceState { list: members }, nil)
}

// MarshalJSON marshals the TraceState into JSON.
export function (ts: TraceState).marshal_json() -> ([byte], Error) {
    return json::marshal(ts.string())
}

// String encodes the TraceState into a string compliant with the W3C
// Trace Context specification. The returned string will be invalid if the
// TraceState contains any invalid members.
export function (ts: TraceState).string() -> string {
    if ts.list.length() == 0 {
        return ""
    }
    let mutable n: integer = 0
    n += ts.list.length()
    n += ts.list.length() - 1
    for mem in ts.list {
        n += mem.key.length()
        n += mem.value.length()
    }
    let sb: strings::Builder = strings::Builder {}
    sb.grow(n)
    (_, _) = sb.write_string(ts.list[0].key)
    _ = sb.write_byte('=')
    (_, _) = sb.write_string(ts.list[0].value)
    {
        let mutable i = 1
        while i < ts.list.length() {
            _ = sb.write_byte(LIST_DELIMITERS[0])
            (_, _) = sb.write_string(ts.list[i].key)
            _ = sb.write_byte('=')
            (_, _) = sb.write_string(ts.list[i].value)
            i += 1
        }
    }
    return sb.string()
}

// Get returns the value paired with key from the corresponding TraceState
// list-member if it exists, otherwise an empty string is returned.
export function (ts: TraceState).get(key: string) -> string {
    for member in ts.list {
        if member.key == key {
            return member.value
        }
    }
    return ""
}

// Walk walks all key value pairs in the TraceState by calling f
// Iteration stops if f returns false.
export function (ts: TraceState).walk(f: (key: string, value: string) -> boolean) {
    for m in ts.list {
        if not f(m.key, m.value) {
            break
        }
    }
}

// Insert adds a new list-member defined by the key/value pair to the
// TraceState. If a list-member already exists for the given key, that
// list-member's value is updated. The new or updated list-member is always
// moved to the beginning of the TraceState as specified by the W3C Trace
// Context specification.
//
// If key or value are invalid according to the W3C Trace Context
// specification an error is returned with the original TraceState.
//
// If adding a new list-member means the TraceState would have more members
// then is allowed, the new list-member will be inserted and the right-most
// list-member will be dropped in the returned TraceState.
export function (ts: TraceState).insert(key: string, value: string) -> (TraceState, Error) {
    let (m, err) = new_member(key, value)
    if err != nil {
        return (ts, err)
    }
    let n = ts.list.length()
    let mutable found = n
    for i in 0..<ts.list.length() {
        if ts.list[i].key == key {
            found = i
        }
    }
    let mutable c_ts = TraceState {}
    if (found == n) and (n < MAX_LIST_MEMBERS) {
        c_ts.list = ([Member])::with_length(n + 1)
    } else {
        c_ts.list = ([Member])::with_length(n)
    }
    c_ts.list[0] = m
    c_ts.list[1..].copy_from(ts.list[0..<found])
    if found < n {
        c_ts.list[1 + found..].copy_from(ts.list[found + 1..])
    }
    return (c_ts, nil)
}

// Delete returns a copy of the TraceState with the list-member identified by
// key removed.
export function (ts: TraceState).delete(key: string) -> TraceState {
    let mutable members = ([Member])::with_length(ts.len())
    members.copy_from(ts.list)
    for (i, member) in ts.list {
        if member.key == key {
            members = members[..<i].extend(members[i + 1..])
            break
        }
    }
    return TraceState { list: members }
}

// Len returns the number of list-members in the TraceState.
export function (ts: TraceState).len() -> integer {
    return ts.list.length()
}
