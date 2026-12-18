// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module text

import bytes
import strconv
import strings
import unicode
import unicode.utf16
import unicode.utf8
import "google.golang.org/protobuf/internal/strs"

// parseStringValue parses string field token.
// This differs from parseString since the text format allows
// multiple back-to-back string literals where they are semantically treated
// as a single large string with all values concatenated.
//
// E.g., `"foo" "bar" "baz"` => "foobarbaz"
function (d: &Decoder).parse_string_value() -> (Token, Error) {
    let in0 = d.in
    let mutable ss: [string] = nil
    while (d.in.length() > 0) and ((d.in[0] == '"') or (d.in[0] == '\'')) {
        let (s, err) = d.parse_string()
        if err != nil {
            return (Token {}, err)
        }
        ss = ss.appending(s)
    }
    return (Token { kind_field: SCALAR, attrs: STRING_VALUE, pos_field: d.orig.length() - in0.length(), raw: in0[..<in0.length() - d.in.length()], str: strings::join(ss, "") }, nil)
}

// parseString parses a string value enclosed in " or '.
function (d: &Decoder).parse_string() -> (string, Error) {
    let mutable in = d.in
    if in.length() == 0 {
        return ("", err_unexpected_eof)
    }
    let quote = in[0]
    in = in[1..]
    let i = index_need_escape_in_bytes(in)
    let (_tmp, mutable out) = (in[i..], in[..<i].with_max_capacity(i))
    in = _tmp
    while in.length() > 0 {
        {
            let (mutable r, mutable n) = utf8::decode_rune(in)
            when {
                ((r == utf8::RUNE_ERROR) and (n == 1)) => {
                    return ("", d.new_syntax_error("invalid UTF-8 detected"))
                }
                ((r == 0) or (r == '\n')) => {
                    return ("", d.new_syntax_error("invalid character %q in string", r))
                }
                (r == (quote as character)) => {
                    in = in[1..]
                    d.consume(d.in.length() - in.length())
                    return ((out as string), nil)
                }
                (r == '\\') => {
                    if in.length() < 2 {
                        return ("", err_unexpected_eof)
                    }
                    {
                        let mutable r_1 = in[1]
                        when r_1 is {
                            '"' | '\'' | '\\' | '?' => {
                                (in, out) = (in[2..], out.appending(r_1))
                            }
                            'a' => {
                                (in, out) = (in[2..], out.appending('\a'))
                            }
                            'b' => {
                                (in, out) = (in[2..], out.appending('\b'))
                            }
                            'n' => {
                                (in, out) = (in[2..], out.appending('\n'))
                            }
                            'r' => {
                                (in, out) = (in[2..], out.appending('\r'))
                            }
                            't' => {
                                (in, out) = (in[2..], out.appending('\t'))
                            }
                            'v' => {
                                (in, out) = (in[2..], out.appending('\v'))
                            }
                            'f' => {
                                (in, out) = (in[2..], out.appending('\f'))
                            }
                            '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
                                let mutable n_1 = in[1..].length() - bytes::trim_left(in[1..], "01234567").length()
                                if n_1 > 3 {
                                    n_1 = 3
                                }
                                let (v, err) = strconv::parse_uint((in[1..<1 + n_1] as string), 8, 8)
                                if err != nil {
                                    return ("", d.new_syntax_error("invalid octal escape code %q in string", in[..<1 + n_1]))
                                }
                                (in, out) = (in[1 + n_1..], out.appending((v as byte)))
                            }
                            'x' => {
                                let mutable n_2 = in[2..].length() - bytes::trim_left(in[2..], "0123456789abcdefABCDEF").length()
                                if n_2 > 2 {
                                    n_2 = 2
                                }
                                let (v_1, err_1) = strconv::parse_uint((in[2..<2 + n_2] as string), 16, 8)
                                if err_1 != nil {
                                    return ("", d.new_syntax_error("invalid hex escape code %q in string", in[..<2 + n_2]))
                                }
                                (in, out) = (in[2 + n_2..], out.appending((v_1 as byte)))
                            }
                            'u' | 'U' => {
                                let mutable n_3 = 6
                                if r_1 == 'U' {
                                    n_3 = 10
                                }
                                if in.length() < n_3 {
                                    return ("", err_unexpected_eof)
                                }
                                let (v_2, err_2) = strconv::parse_uint((in[2..<n_3] as string), 16, 32)
                                if (utf8::MAX_RUNE < v_2) or (err_2 != nil) {
                                    return ("", d.new_syntax_error("invalid Unicode escape code %q in string", in[..<n_3]))
                                }
                                in = in[n_3..]
                                let mutable r_2 = (v_2 as character)
                                if utf16::is_surrogate(r_2) {
                                    if in.length() < 6 {
                                        return ("", err_unexpected_eof)
                                    }
                                    let (v_3, err_3) = strconv::parse_uint((in[2..<6] as string), 16, 16)
                                    r_2 = utf16::decode_rune(r_2, (v_3 as character))
                                    if (in[0] != '\\') or (in[1] != 'u') or (r_2 == unicode::REPLACEMENT_CHAR) or (err_3 != nil) {
                                        return ("", d.new_syntax_error("invalid Unicode escape code %q in string", in[..<6]))
                                    }
                                    in = in[6..]
                                }
                                out = out.extend((r_2 as string))
                            }
                            _ => {
                                return ("", d.new_syntax_error("invalid escape code %q in string", in[..<2]))
                            }
                        }
                    }
                }
                _ => {
                    let i_1 = index_need_escape_in_bytes(in[n..])
                    (in, out) = (in[n + i_1..], out.extend(in[..<n + i_1]))
                }
            }
        }
    }
    return ("", err_unexpected_eof)
}

// indexNeedEscapeInString returns the index of the character that needs
// escaping. If no characters need escaping, this returns the input length.
function index_need_escape_in_bytes(b: [byte]) -> integer {
    return index_need_escape_in_string(strs::unsafe_string(b))
}

// UnmarshalString returns an unescaped string given a textproto string value.
// String value needs to contain single or double quotes. This is only used by
// internal/encoding/defval package for unmarshaling bytes.
export function unmarshal_string(s: string) -> (string, Error) {
    let d = new_decoder((s as [byte]))
    return d.parse_string()
}
