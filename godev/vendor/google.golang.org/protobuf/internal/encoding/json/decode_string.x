// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module json

import strconv
import unicode
import unicode.utf16
import unicode.utf8
import "google.golang.org/protobuf/internal/strs"

function (d: &Decoder).parse_string(mutable in: [byte]) -> (string, integer, Error) {
    let in0 = in
    if in.length() == 0 {
        return ("", 0, err_unexpected_eof)
    }
    if in[0] != '"' {
        return ("", 0, d.new_syntax_error(d.curr_pos(), "invalid character %q at start of string", in[0]))
    }
    in = in[1..]
    let i = index_need_escape_in_bytes(in)
    let (_tmp, mutable out) = (in[i..], in[..<i].with_max_capacity(i))
    in = _tmp
    while in.length() > 0 {
        {
            let (mutable r, n) = utf8::decode_rune(in)
            when {
                ((r == utf8::RUNE_ERROR) and (n == 1)) => {
                    return ("", 0, d.new_syntax_error(d.curr_pos(), "invalid UTF-8 in string"))
                }
                (r < ' ') => {
                    return ("", 0, d.new_syntax_error(d.curr_pos(), "invalid character %q in string", r))
                }
                (r == '"') => {
                    in = in[1..]
                    let n_1 = in0.length() - in.length()
                    return ((out as string), n_1, nil)
                }
                (r == '\\') => {
                    if in.length() < 2 {
                        return ("", 0, err_unexpected_eof)
                    }
                    {
                        let mutable r_1 = in[1]
                        when r_1 is {
                            '"' | '\\' | '/' => {
                                (in, out) = (in[2..], out.appending(r_1))
                            }
                            'b' => {
                                (in, out) = (in[2..], out.appending('\b'))
                            }
                            'f' => {
                                (in, out) = (in[2..], out.appending('\f'))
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
                            'u' => {
                                if in.length() < 6 {
                                    return ("", 0, err_unexpected_eof)
                                }
                                let (v, err) = strconv::parse_uint((in[2..<6] as string), 16, 16)
                                if err != nil {
                                    return ("", 0, d.new_syntax_error(d.curr_pos(), "invalid escape code %q in string", in[..<6]))
                                }
                                in = in[6..]
                                let mutable r_2 = (v as character)
                                if utf16::is_surrogate(r_2) {
                                    if in.length() < 6 {
                                        return ("", 0, err_unexpected_eof)
                                    }
                                    let (v_1, err_1) = strconv::parse_uint((in[2..<6] as string), 16, 16)
                                    r_2 = utf16::decode_rune(r_2, (v_1 as character))
                                    if (in[0] != '\\') or (in[1] != 'u') or (r_2 == unicode::REPLACEMENT_CHAR) or (err_1 != nil) {
                                        return ("", 0, d.new_syntax_error(d.curr_pos(), "invalid escape code %q in string", in[..<6]))
                                    }
                                    in = in[6..]
                                }
                                out = out.extend((r_2 as string))
                            }
                            _ => {
                                return ("", 0, d.new_syntax_error(d.curr_pos(), "invalid escape code %q in string", in[..<2]))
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
    return ("", 0, err_unexpected_eof)
}

// indexNeedEscapeInBytes returns the index of the character that needs
// escaping. If no characters need escaping, this returns the input length.
function index_need_escape_in_bytes(b: [byte]) -> integer {
    return index_need_escape_in_string(strs::unsafe_string(b))
}
