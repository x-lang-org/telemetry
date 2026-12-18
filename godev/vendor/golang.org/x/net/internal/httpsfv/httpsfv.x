// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package httpsfv provides functionality for dealing with HTTP Structured
// Field Values.

module httpsfv

import slices
import strconv
import strings
import time
import unicode.utf8

function is_lc_alpha(b: byte) -> boolean {
    return ((b >= 'a') and (b <= 'z'))
}

function is_alpha(b: byte) -> boolean {
    return is_lc_alpha(b) or ((b >= 'A') and (b <= 'Z'))
}

function is_digit(b: byte) -> boolean {
    return (b >= '0') and (b <= '9')
}

function is_v_char(b: byte) -> boolean {
    return (b >= 0x21) and (b <= 0x7e)
}

function is_sp(b: byte) -> boolean {
    return b == 0x20
}

function is_t_char(b: byte) -> boolean {
    if is_alpha(b) or is_digit(b) {
        return true
    }
    return slices::contains(([byte]) { '!', '#', '$', '%', '&', '\'', '*', '+', '-', '.', '^', '_', '`', '|', '~' }, b)
}

function count_left_whitespace(s: string) -> integer {
    let mutable i = 0
    for ch in (s as [byte]) {
        if (ch != ' ') and (ch != '\t') {
            break
        }
        i += 1
    }
    return i
}

// https://www.rfc-editor.org/rfc/rfc4648#section-8.
function dec_octet_hex(mutable ch1: byte, mutable ch2: byte) -> (byte, boolean) {
    let mutable ok: boolean = false
    _ = ok
    let dec_base16 = function(in: byte) -> (byte, boolean) {
        if not is_digit(in) and not ((in >= 'a') and (in <= 'f')) {
            return (0, false)
        }
        if is_digit(in) {
            return (in - '0', true)
        }
        return ((in - 'a') + 10, true)
    }
    {
        (ch1, ok) = dec_base16(ch1)
        if not ok {
            return (0, ok)
        }
    }
    {
        (ch2, ok) = dec_base16(ch2)
        if not ok {
            return (0, ok)
        }
    }
    return ((ch1 << 4) | ch2, true)
}

// ParseList parses a list from a given HTTP Structured Field Values.
//
// Given an HTTP SFV string that represents a list, it will call the given
// function using each of the members and parameters contained in the list.
// This allows the caller to extract information out of the list.
//
// This function will return once it encounters the end of the string, or
// something that is not a list. If it cannot consume the entire given
// string, the ok value returned will be false.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-list.
export function parse_list(mutable s: string, f: (member: string, param: string) -> unit) -> boolean {
    let mutable ok: boolean = false
    _ = ok
    while s.length() != 0 {
        let mutable member: string = ""
        let mutable param: string = ""
        if (s.length() != 0) and (s[0] == '(') {
            {
                (member, s, ok) = consume_bare_inner_list(s, nil)
                if not ok {
                    return ok
                }
            }
        } else {
            {
                (member, s, ok) = consume_bare_item(s)
                if not ok {
                    return ok
                }
            }
        }
        {
            (param, s, ok) = consume_parameter(s, nil)
            if not ok {
                return ok
            }
        }
        if f != nil {
            f(member, param)
        }
        s = s[count_left_whitespace(s)..]
        if s.length() == 0 {
            break
        }
        if s[0] != ',' {
            return false
        }
        s = s[1..]
        s = s[count_left_whitespace(s)..]
        if s.length() == 0 {
            return false
        }
    }
    return true
}

// consumeBareInnerList consumes an inner list
// (https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-an-inner-list),
// except for the inner list's top-most parameter.
// For example, given `(a;b c;d);e`, it will consume only `(a;b c;d)`.
function consume_bare_inner_list(s: string, f: (bare_item: string, param: string) -> unit) -> (string, string, boolean) {
    let mutable rest: string = ""
    _ = rest
    let mutable ok: boolean = false
    _ = ok
    if (s.length() == 0) or (s[0] != '(') {
        return ("", s, false)
    }
    rest = s[1..]
    while rest.length() != 0 {
        let mutable bare_item: string = ""
        let mutable param: string = ""
        rest = rest[count_left_whitespace(rest)..]
        if (rest.length() != 0) and (rest[0] == ')') {
            rest = rest[1..]
            break
        }
        {
            (bare_item, rest, ok) = consume_bare_item(rest)
            if not ok {
                return ("", s, ok)
            }
        }
        {
            (param, rest, ok) = consume_parameter(rest, nil)
            if not ok {
                return ("", s, ok)
            }
        }
        if (rest.length() == 0) or ((rest[0] != ')') and not is_sp(rest[0])) {
            return ("", s, false)
        }
        if f != nil {
            f(bare_item, param)
        }
    }
    return (s[..<s.length() - rest.length()], rest, true)
}

// ParseBareInnerList parses a bare inner list from a given HTTP Structured
// Field Values.
//
// We define a bare inner list as an inner list
// (https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-an-inner-list),
// without the top-most parameter of the inner list. For example, given the
// inner list `(a;b c;d);e`, the bare inner list would be `(a;b c;d)`.
//
// Given an HTTP SFV string that represents a bare inner list, it will call the
// given function using each of the bare item and parameter within the bare
// inner list. This allows the caller to extract information out of the bare
// inner list.
//
// This function will return once it encounters the end of the bare inner list,
// or something that is not a bare inner list. If it cannot consume the entire
// given string, the ok value returned will be false.
export function parse_bare_inner_list(s: string, f: (bare_item: string, param: string) -> unit) -> boolean {
    let mutable ok: boolean = false
    _ = ok
    let (_, rest, _tmp) = consume_bare_inner_list(s, f)
    ok = _tmp
    return (rest == "") and ok
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-an-item.
function consume_item(s: string, f: (bare_item: string, param: string) -> unit) -> (string, string, boolean) {
    let mutable rest: string = ""
    _ = rest
    let mutable ok: boolean = false
    _ = ok
    let mutable bare_item: string = ""
    let mutable param: string = ""
    {
        (bare_item, rest, ok) = consume_bare_item(s)
        if not ok {
            return ("", s, ok)
        }
    }
    {
        (param, rest, ok) = consume_parameter(rest, nil)
        if not ok {
            return ("", s, ok)
        }
    }
    if f != nil {
        f(bare_item, param)
    }
    return (s[..<s.length() - rest.length()], rest, true)
}

// ParseItem parses an item from a given HTTP Structured Field Values.
//
// Given an HTTP SFV string that represents an item, it will call the given
// function once, with the bare item and the parameter of the item. This allows
// the caller to extract information out of the item.
//
// This function will return once it encounters the end of the string, or
// something that is not an item. If it cannot consume the entire given
// string, the ok value returned will be false.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-an-item.
export function parse_item(s: string, f: (bare_item: string, param: string) -> unit) -> boolean {
    let mutable ok: boolean = false
    _ = ok
    let (_, rest, _tmp) = consume_item(s, f)
    ok = _tmp
    return (rest == "") and ok
}

// ParseDictionary parses a dictionary from a given HTTP Structured Field
// Values.
//
// Given an HTTP SFV string that represents a dictionary, it will call the
// given function using each of the keys, values, and parameters contained in
// the dictionary. This allows the caller to extract information out of the
// dictionary.
//
// This function will return once it encounters the end of the string, or
// something that is not a dictionary. If it cannot consume the entire given
// string, the ok value returned will be false.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-dictionary.
export function parse_dictionary(mutable s: string, f: (key: string, val: string, param: string) -> unit) -> boolean {
    let mutable ok: boolean = false
    _ = ok
    while s.length() != 0 {
        let mutable key: string = ""
        let mutable val: string = ""
        let mutable param: string = ""
        val = "?1"
        {
            (key, s, ok) = consume_key(s)
            if not ok {
                return ok
            }
        }
        if (s.length() != 0) and (s[0] == '=') {
            s = s[1..]
            if (s.length() != 0) and (s[0] == '(') {
                {
                    (val, s, ok) = consume_bare_inner_list(s, nil)
                    if not ok {
                        return ok
                    }
                }
            } else {
                {
                    (val, s, ok) = consume_bare_item(s)
                    if not ok {
                        return ok
                    }
                }
            }
        }
        {
            (param, s, ok) = consume_parameter(s, nil)
            if not ok {
                return ok
            }
        }
        if f != nil {
            f(key, val, param)
        }
        s = s[count_left_whitespace(s)..]
        if s.length() == 0 {
            break
        }
        if s[0] == ',' {
            s = s[1..]
        }
        s = s[count_left_whitespace(s)..]
        if s.length() == 0 {
            return false
        }
    }
    return true
}

// https://www.rfc-editor.org/rfc/rfc9651.html#parse-param.
function consume_parameter(s: string, f: (key: string, val: string) -> unit) -> (string, string, boolean) {
    let mutable rest: string = ""
    _ = rest
    let mutable ok: boolean = false
    _ = ok
    rest = s
    while rest.length() != 0 {
        let mutable key: string = ""
        let mutable val: string = ""
        val = "?1"
        if rest[0] != ';' {
            break
        }
        rest = rest[1..]
        rest = rest[count_left_whitespace(rest)..]
        (key, rest, ok) = consume_key(rest)
        if not ok {
            return ("", s, ok)
        }
        if (rest.length() != 0) and (rest[0] == '=') {
            rest = rest[1..]
            (val, rest, ok) = consume_bare_item(rest)
            if not ok {
                return ("", s, ok)
            }
        }
        if f != nil {
            f(key, val)
        }
    }
    return (s[..<s.length() - rest.length()], rest, true)
}

// ParseParameter parses a parameter from a given HTTP Structured Field Values.
//
// Given an HTTP SFV string that represents a parameter, it will call the given
// function using each of the keys and values contained in the parameter. This
// allows the caller to extract information out of the parameter.
//
// This function will return once it encounters the end of the string, or
// something that is not a parameter. If it cannot consume the entire given
// string, the ok value returned will be false.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#parse-param.
export function parse_parameter(s: string, f: (key: string, val: string) -> unit) -> boolean {
    let mutable ok: boolean = false
    _ = ok
    let (_, rest, _tmp) = consume_parameter(s, f)
    ok = _tmp
    return (rest == "") and ok
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-key.
function consume_key(s: string) -> (string, string, boolean) {
    if (s.length() == 0) or (not is_lc_alpha(s[0]) and (s[0] != '*')) {
        return ("", s, false)
    }
    let mutable i = 0
    for ch in (s as [byte]) {
        if not is_lc_alpha(ch) and not is_digit(ch) and not slices::contains(("_-.*" as [byte]), ch) {
            break
        }
        i += 1
    }
    return (s[..<i], s[i..], true)
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-an-integer-or-decim.
function consume_integer_or_decimal(s: string) -> (string, string, boolean) {
    let mutable i: integer = 0
    let mutable sign_offset: integer = 0
    let mutable period_index: integer = 0
    let mutable is_decimal: boolean = false
    if (i < s.length()) and (s[i] == '-') {
        i += 1
        sign_offset += 1
    }
    if i >= s.length() {
        return ("", s, false)
    }
    if not is_digit(s[i]) {
        return ("", s, false)
    }
    while i < s.length() {
        let ch = s[i]
        if is_digit(ch) {
            i += 1
            continue
        }
        if not is_decimal and (ch == '.') {
            if (i - sign_offset) > 12 {
                return ("", s, false)
            }
            period_index = i
            is_decimal = true
            i += 1
            continue
        }
        break
    }
    if not is_decimal and ((i - sign_offset) > 15) {
        return ("", s, false)
    }
    if is_decimal {
        if (i - sign_offset) > 16 {
            return ("", s, false)
        }
        if s[i - 1] == '.' {
            return ("", s, false)
        }
        if (i - period_index - 1) > 3 {
            return ("", s, false)
        }
    }
    return (s[..<i], s[i..], true)
}

// ParseInteger parses an integer from a given HTTP Structured Field Values.
//
// The entire HTTP SFV string must consist of a valid integer. It returns the
// parsed integer and an ok boolean value, indicating success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-an-integer-or-decim.
export function parse_integer(s: string) -> (int64, boolean) {
    {
        let (_, rest, ok_1) = consume_integer_or_decimal(s)
        if not ok_1 or (rest != "") {
            return (0, false)
        }
    }
    {
        let (n, err) = strconv::parse_int(s, 10, 64)
        if err == nil {
            return (n, true)
        }
    }
    return (0, false)
}

// ParseDecimal parses a decimal from a given HTTP Structured Field Values.
//
// The entire HTTP SFV string must consist of a valid decimal. It returns the
// parsed decimal and an ok boolean value, indicating success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-an-integer-or-decim.
export function parse_decimal(s: string) -> (float, boolean) {
    {
        let (_, rest, ok_1) = consume_integer_or_decimal(s)
        if not ok_1 or (rest != "") {
            return (0, false)
        }
    }
    if not strings::contains(s, ".") {
        return (0, false)
    }
    {
        let (n, err) = strconv::parse_float(s, 64)
        if err == nil {
            return (n, true)
        }
    }
    return (0, false)
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-string.
function consume_string(s: string) -> (string, string, boolean) {
    if (s.length() == 0) or (s[0] != '"') {
        return ("", s, false)
    }
    {
        let mutable i = 1
        while i < s.length() {
            {
                let mutable ch = s[i]
                when ch is {
                    '\\' => {
                        if (i + 1) >= s.length() {
                            return ("", s, false)
                        }
                        i += 1
                        {
                            ch = s[i]
                            if (ch != '"') and (ch != '\\') {
                                return ("", s, false)
                            }
                        }
                    }
                    '"' => {
                        return (s[..<i + 1], s[i + 1..], true)
                    }
                    _ => {
                        if not is_v_char(ch) and not is_sp(ch) {
                            return ("", s, false)
                        }
                    }
                }
            }
            i += 1
        }
    }
    return ("", s, false)
}

// ParseString parses a Go string from a given HTTP Structured Field Values.
//
// The entire HTTP SFV string must consist of a valid string. It returns the
// parsed string and an ok boolean value, indicating success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-string.
export function parse_string(s: string) -> (string, boolean) {
    {
        let (_, rest, ok_1) = consume_string(s)
        if not ok_1 or (rest != "") {
            return ("", false)
        }
    }
    return (s[1..<s.length() - 1], true)
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-token
function consume_token(s: string) -> (string, string, boolean) {
    if (s.length() == 0) or (not is_alpha(s[0]) and (s[0] != '*')) {
        return ("", s, false)
    }
    let mutable i = 0
    for ch in (s as [byte]) {
        if not is_t_char(ch) and not slices::contains((":/" as [byte]), ch) {
            break
        }
        i += 1
    }
    return (s[..<i], s[i..], true)
}

// ParseToken parses a token from a given HTTP Structured Field Values.
//
// The entire HTTP SFV string must consist of a valid token. It returns the
// parsed token and an ok boolean value, indicating success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-token
export function parse_token(s: string) -> (string, boolean) {
    {
        let (_, rest, ok_1) = consume_token(s)
        if not ok_1 or (rest != "") {
            return ("", false)
        }
    }
    return (s, true)
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-byte-sequence.
function consume_byte_sequence(s: string) -> (string, string, boolean) {
    if (s.length() == 0) or (s[0] != ':') {
        return ("", s, false)
    }
    {
        let mutable i = 1
        while i < s.length() {
            {
                let ch = s[i]
                if ch == ':' {
                    return (s[..<i + 1], s[i + 1..], true)
                }
            }
            {
                let ch_1 = s[i]
                if not is_alpha(ch_1) and not is_digit(ch_1) and not slices::contains(("+/=" as [byte]), ch_1) {
                    return ("", s, false)
                }
            }
            i += 1
        }
    }
    return ("", s, false)
}

// ParseByteSequence parses a byte sequence from a given HTTP Structured Field
// Values.
//
// The entire HTTP SFV string must consist of a valid byte sequence. It returns
// the parsed byte sequence and an ok boolean value, indicating success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-byte-sequence.
export function parse_byte_sequence(s: string) -> ([byte], boolean) {
    {
        let (_, rest, ok_1) = consume_byte_sequence(s)
        if not ok_1 or (rest != "") {
            return (nil, false)
        }
    }
    return ((s[1..<s.length() - 1] as [byte]), true)
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-boolean.
function consume_boolean(s: string) -> (string, string, boolean) {
    if (s.length() >= 2) and ((s[..<2] == "?0") or (s[..<2] == "?1")) {
        return (s[..<2], s[2..], true)
    }
    return ("", s, false)
}

// ParseBoolean parses a boolean from a given HTTP Structured Field Values.
//
// The entire HTTP SFV string must consist of a valid boolean. It returns the
// parsed boolean and an ok boolean value, indicating success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-boolean.
export function parse_boolean(s: string) -> (boolean, boolean) {
    {
        let (_, rest, ok_1) = consume_boolean(s)
        if not ok_1 or (rest != "") {
            return (false, false)
        }
    }
    return (s == "?1", true)
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-date.
function consume_date(s: string) -> (string, string, boolean) {
    let mutable consumed: string = ""
    _ = consumed
    let mutable rest: string = ""
    _ = rest
    let mutable ok: boolean = false
    _ = ok
    if (s.length() == 0) or (s[0] != '@') {
        return ("", s, false)
    }
    {
        (_, rest, ok) = consume_integer_or_decimal(s[1..])
        if not ok {
            return ("", s, ok)
        }
    }
    consumed = s[..<s.length() - rest.length()]
    if slices::contains((consumed as [byte]), '.') {
        return ("", s, false)
    }
    return (consumed, rest, ok)
}

// ParseDate parses a date from a given HTTP Structured Field Values.
//
// The entire HTTP SFV string must consist of a valid date. It returns the
// parsed date and an ok boolean value, indicating success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-date.
export function parse_date(s: string) -> (time::Time, boolean) {
    {
        let (_, rest, ok_1) = consume_date(s)
        if not ok_1 or (rest != "") {
            return (time::Time {}, false)
        }
    }
    {
        let (n, ok_2) = parse_integer(s[1..])
        if not ok_2 {
            return (time::Time {}, false)
        } else {
            return (time::unix(n, 0), true)
        }
    }
}

// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-display-string.
function consume_display_string(s: string) -> (string, string, boolean) {
    let mutable ok: boolean = false
    _ = ok
    let mutable last_rune: [byte; 4] = ([byte; 4])::zero()
    let mutable rune_len: integer = 0
    let is_part_of_valid_rune = function(ch: byte) -> boolean {
        last_rune[rune_len] = ch
        rune_len += 1
        if utf8::full_rune(last_rune[..<rune_len]) {
            let (r, s_1) = utf8::decode_rune(last_rune[..<rune_len])
            if r == utf8::RUNE_ERROR {
                return false
            }
            last_rune[..].copy_from(last_rune[s_1..<rune_len])
            rune_len -= s_1
            return true
        }
        return rune_len <= 4
    }
    if (s.length() <= 1) or (s[..<2] != "%\"") {
        return ("", s, false)
    }
    let mutable i = 2
    while i < s.length() {
        let mutable ch_1 = s[i]
        if not is_v_char(ch_1) and not is_sp(ch_1) {
            return ("", s, false)
        }
        when ch_1 is {
            '"' => {
                if rune_len > 0 {
                    return ("", s, false)
                }
                return (s[..<i + 1], s[i + 1..], true)
            }
            '%' => {
                if (i + 2) >= s.length() {
                    return ("", s, false)
                }
                {
                    (ch_1, ok) = dec_octet_hex(s[i + 1], s[i + 2])
                    if not ok {
                        return ("", s, ok)
                    }
                }
                {
                    ok = is_part_of_valid_rune(ch_1)
                    if not ok {
                        return ("", s, ok)
                    }
                }
                i += 3
            }
            _ => {
                {
                    ok = is_part_of_valid_rune(ch_1)
                    if not ok {
                        return ("", s, ok)
                    }
                }
                i += 1
            }
        }
    }
    return ("", s, false)
}

// ParseDisplayString parses a display string from a given HTTP Structured
// Field Values.
//
// The entire HTTP SFV string must consist of a valid display string. It
// returns the parsed display string and an ok boolean value, indicating
// success or not.
//
// https://www.rfc-editor.org/rfc/rfc9651.html#name-parsing-a-display-string.
export function parse_display_string(mutable s: string) -> (string, boolean) {
    {
        let (_, rest, ok_1) = consume_display_string(s)
        if not ok_1 or (rest != "") {
            return ("", false)
        }
    }
    s = s[2..<s.length() - 1]
    let b: strings::Builder = strings::Builder {}
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == '%' {
                let (decoded, _) = dec_octet_hex(s[i + 1], s[i + 2])
                b.write_byte(decoded)
                i += 3
                continue
            }
            b.write_byte(s[i])
            i += 1
        }
    }
    return (b.string(), true)
}

// https://www.rfc-editor.org/rfc/rfc9651.html#parse-bare-item.
function consume_bare_item(s: string) -> (string, string, boolean) {
    if s.length() == 0 {
        return ("", s, false)
    }
    let ch = s[0]
    when {
        ((ch == '-') or is_digit(ch)) => {
            return consume_integer_or_decimal(s)
        }
        (ch == '"') => {
            return consume_string(s)
        }
        ((ch == '*') or is_alpha(ch)) => {
            return consume_token(s)
        }
        (ch == ':') => {
            return consume_byte_sequence(s)
        }
        (ch == '?') => {
            return consume_boolean(s)
        }
        (ch == '@') => {
            return consume_date(s)
        }
        (ch == '%') => {
            return consume_display_string(s)
        }
        _ => {
            return ("", s, false)
        }
    }
}
