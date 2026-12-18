// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module text

// parseNumberValue parses a number from the input and returns a Token object.
function (d: &Decoder).parse_number_value() -> (Token, boolean) {
    let in = d.in
    let num = parse_number(in)
    if num.size == 0 {
        return (Token {}, false)
    }
    let mutable num_attrs = num.kind
    if num.neg {
        num_attrs |= IS_NEGATIVE
    }
    let tok = Token { kind_field: SCALAR, attrs: NUMBER_VALUE, pos_field: d.orig.length() - d.in.length(), raw: d.in[..<num.size], str: num.string_1(d.in), num_attrs: num_attrs }
    d.consume(num.size)
    return (tok, true)
}

const NUM_DEC: uint8 = (1 << 0) / 2
const NUM_HEX: uint8 = (1 << 1) / 2
const NUM_OCT: uint8 = (1 << 2) / 2
const NUM_FLOAT: uint8 = (1 << 3) / 2

// number is the result of parsing out a valid number from parseNumber. It
// contains data for doing float or integer conversion via the strconv package
// in conjunction with the input bytes.
struct Number {
    kind: uint8,
    neg: boolean,
    size: integer,
    sep: integer,
}

function (num: Number).string_1(data: [byte]) -> string {
    let mutable str_size = num.size
    let last = num.size - 1
    if (num.kind == NUM_FLOAT) and ((data[last] == 'f') or (data[last] == 'F')) {
        str_size = last
    }
    if num.neg and (num.sep > 0) {
        let str_len = str_size - num.sep
        let mutable str = ([byte])::with_length(str_len)
        str[0] = data[0]
        str[1..].copy_from(data[num.sep + 1..<str_size])
        return (str as string)
    }
    return (data[..<str_size] as string)
}

// parseNumber constructs a number object from given input. It allows for the
// following patterns:
//
//	integer: ^-?([1-9][0-9]*|0[xX][0-9a-fA-F]+|0[0-7]*)
//	float: ^-?((0|[1-9][0-9]*)?([.][0-9]*)?([eE][+-]?[0-9]+)?[fF]?)
//
// It also returns the number of parsed bytes for the given number, 0 if it is
// not a number.
function parse_number(input: [byte]) -> Number {
    let mutable kind = NUM_DEC
    let mutable size: integer = 0
    let mutable neg: boolean = false
    let mutable s = input
    if s.length() == 0 {
        return Number {}
    }
    let mutable sep: integer = 0
    if s[0] == '-' {
        neg = true
        s = s[1..]
        size += 1
        let len_before = s.length()
        s = consume(s, 0)
        sep = len_before - s.length()
        size += sep
        if s.length() == 0 {
            return Number {}
        }
    }
    when {
        (s[0] == '0') => {
            if s.length() > 1 {
                when {
                    ((s[1] == 'x') or (s[1] == 'X')) => {
                        kind = NUM_HEX
                        let mutable n = 2
                        s = s[2..]
                        while (s.length() > 0) and ((('0' <= s[0]) and (s[0] <= '9')) or (('a' <= s[0]) and (s[0] <= 'f')) or (('A' <= s[0]) and (s[0] <= 'F'))) {
                            s = s[1..]
                            n += 1
                        }
                        if n == 2 {
                            return Number {}
                        }
                        size += n
                    }
                    (('0' <= s[1]) and (s[1] <= '7')) => {
                        kind = NUM_OCT
                        let mutable n_1 = 2
                        s = s[2..]
                        while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '7') {
                            s = s[1..]
                            n_1 += 1
                        }
                        size += n_1
                    }
                }
                if (kind & (NUM_HEX | NUM_OCT)) > 0 {
                    if (s.length() > 0) and not is_delim(s[0]) {
                        return Number {}
                    }
                    return Number { kind: kind, neg: neg, size: size, sep: sep }
                }
            }
            s = s[1..]
            size += 1
        }
        (('1' <= s[0]) and (s[0] <= '9')) => {
            let mutable n_2 = 1
            s = s[1..]
            while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
                s = s[1..]
                n_2 += 1
            }
            size += n_2
        }
        (s[0] == '.') => {
            kind = NUM_FLOAT
        }
        _ => {
            return Number {}
        }
    }
    if (s.length() > 0) and (s[0] == '.') {
        let mutable n_3 = 1
        s = s[1..]
        if (s.length() == 0) and (kind == NUM_FLOAT) {
            return Number {}
        }
        while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
            s = s[1..]
            n_3 += 1
        }
        size += n_3
        kind = NUM_FLOAT
    }
    if (s.length() >= 2) and ((s[0] == 'e') or (s[0] == 'E')) {
        kind = NUM_FLOAT
        s = s[1..]
        let mutable n_4 = 1
        if (s[0] == '+') or (s[0] == '-') {
            s = s[1..]
            n_4 += 1
            if s.length() == 0 {
                return Number {}
            }
        }
        while (s.length() > 0) and ('0' <= s[0]) and (s[0] <= '9') {
            s = s[1..]
            n_4 += 1
        }
        size += n_4
    }
    if (s.length() > 0) and ((s[0] == 'f') or (s[0] == 'F')) {
        kind = NUM_FLOAT
        s = s[1..]
        size += 1
    }
    if (s.length() > 0) and not is_delim(s[0]) {
        return Number {}
    }
    return Number { kind: kind, neg: neg, size: size, sep: sep }
}
