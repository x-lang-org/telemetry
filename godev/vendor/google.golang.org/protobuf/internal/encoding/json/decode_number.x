// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module json

import bytes
import strconv

// parseNumber reads the given []byte for a valid JSON number. If it is valid,
// it returns the number of bytes.  Parsing logic follows the definition in
// https://tools.ietf.org/html/rfc7159#section-6, and is based off
// encoding/json.isValidNumber function.
function parse_number(input: [byte]) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable s = input
    if s.length() == 0 {
        return (0, false)
    }
    if s[0] == '-' {
        s = s[1..]
        n += 1
        if s.length() == 0 {
            return (0, false)
        }
    }
    when {
        (s[0] == '0') => {
            s = s[1..]
            n += 1
        }
        (('1' <= s[0]) and (s[0] <= '9')) => {
            s = s[1..]
            n += 1
            while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
                s = s[1..]
                n += 1
            }
        }
        _ => {
            return (0, false)
        }
    }
    if (s.length() >= 2) and (s[0] == '.') and ('0' <= s[1]) and (s[1] <= '9') {
        s = s[2..]
        n += 2
        while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
            s = s[1..]
            n += 1
        }
    }
    if (s.length() >= 2) and ((s[0] == 'e') or (s[0] == 'E')) {
        s = s[1..]
        n += 1
        if (s[0] == '+') or (s[0] == '-') {
            s = s[1..]
            n += 1
            if s.length() == 0 {
                return (0, false)
            }
        }
        while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
            s = s[1..]
            n += 1
        }
    }
    if (n < input.length()) and is_not_delim(input[n]) {
        return (0, false)
    }
    return (n, true)
}

// numberParts is the result of parsing out a valid JSON number. It contains
// the parts of a number. The parts are used for integer conversion.
struct NumberParts {
    neg: boolean,
    intp: [byte],
    frac: [byte],
    exp: [byte],
}

// parseNumber constructs numberParts from given []byte. The logic here is
// similar to consumeNumber above with the difference of having to construct
// numberParts. The slice fields in numberParts are subslices of the input.
function parse_number_parts(input: [byte]) -> (NumberParts, boolean) {
    let mutable neg: boolean = false
    let mutable intp: [byte] = nil
    let mutable frac: [byte] = nil
    let mutable exp: [byte] = nil
    let mutable s = input
    if s.length() == 0 {
        return (NumberParts {}, false)
    }
    if s[0] == '-' {
        neg = true
        s = s[1..]
        if s.length() == 0 {
            return (NumberParts {}, false)
        }
    }
    when {
        (s[0] == '0') => {
            s = s[1..]
        }
        (('1' <= s[0]) and (s[0] <= '9')) => {
            intp = s
            let mutable n = 1
            s = s[1..]
            while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
                s = s[1..]
                n += 1
            }
            intp = intp[..<n]
        }
        _ => {
            return (NumberParts {}, false)
        }
    }
    if (s.length() >= 2) and (s[0] == '.') and ('0' <= s[1]) and (s[1] <= '9') {
        frac = s[1..]
        let mutable n_1 = 1
        s = s[2..]
        while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
            s = s[1..]
            n_1 += 1
        }
        frac = frac[..<n_1]
    }
    if (s.length() >= 2) and ((s[0] == 'e') or (s[0] == 'E')) {
        s = s[1..]
        exp = s
        let mutable n_2 = 0
        if (s[0] == '+') or (s[0] == '-') {
            s = s[1..]
            n_2 += 1
            if s.length() == 0 {
                return (NumberParts {}, false)
            }
        }
        while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
            s = s[1..]
            n_2 += 1
        }
        exp = exp[..<n_2]
    }
    return (NumberParts { neg: neg, intp: intp, frac: bytes::trim_right(frac, "0"), exp: exp }, true)
}

// normalizeToIntString returns an integer string in normal form without the
// E-notation for given numberParts. It will return false if it is not an
// integer or if the exponent exceeds than max/min int value.
function normalize_to_int_string(n: NumberParts) -> (string, boolean) {
    let intp_size = n.intp.length()
    let frac_size = n.frac.length()
    if (intp_size == 0) and (frac_size == 0) {
        return ("0", true)
    }
    let mutable exp: integer = 0
    if n.exp.length() > 0 {
        let (mutable i, err) = strconv::parse_int((n.exp as string), 10, 32)
        if err != nil {
            return ("", false)
        }
        exp = (i as integer)
    }
    let mutable num: [byte] = nil
    if exp >= 0 {
        if frac_size > exp {
            return ("", false)
        }
        const MAX_DIGITS = 20
        if (intp_size + exp) > MAX_DIGITS {
            return ("", false)
        }
        num = n.intp[..<n.intp.length()].with_max_capacity(n.intp.length())
        num = num.extend(n.frac)
        {
            let mutable i_1 = 0
            while i_1 < (exp - frac_size) {
                num = num.appending('0')
                i_1 += 1
            }
        }
    } else {
        if frac_size > 0 {
            return ("", false)
        }
        let index = intp_size + exp
        if index < 0 {
            return ("", false)
        }
        num = n.intp
        {
            let mutable i_2 = index
            while i_2 < intp_size {
                if num[i_2] != '0' {
                    return ("", false)
                }
                i_2 += 1
            }
        }
        num = num[..<index]
    }
    if n.neg {
        return ("-" + (num as string), true)
    }
    return ((num as string), true)
}
