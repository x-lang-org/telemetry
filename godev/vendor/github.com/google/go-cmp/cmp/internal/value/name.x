// Copyright 2020, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module value

import reflect
import strconv

let any_type = reflect::type_of((nil as (&any))).elem()

// TypeString is nearly identical to reflect.Type.String,
// but has an additional option to specify that full type names be used.
export function type_string(t: reflect::Type, qualified: boolean) -> string {
    return (append_type_name(nil, t, qualified, false) as string)
}

function append_type_name(mutable b: [byte], t: reflect::Type, qualified: boolean, elide_func: boolean) -> [byte] {
    if t == any_type {
        return b.extend("any")
    }
    if t.name() != "" {
        if qualified and (t.pkg_path() != "") {
            b = b.appending('"')
            b = b.extend(t.pkg_path())
            b = b.appending('"')
            b = b.appending('.')
            b = b.extend(t.name())
        } else {
            b = b.extend(t.string())
        }
        return b
    }
    {
        let k = t.kind()
        when k is {
            reflect::BOOL | reflect::STRING | reflect::UNSAFE_POINTER | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR | reflect::FLOAT32 | reflect::FLOAT64 | reflect::COMPLEX64 | reflect::COMPLEX128 => {
                b = b.extend(k.string())
            }
            reflect::CHAN => {
                if t.chan_dir() == reflect::RECV_DIR {
                    b = b.extend("<-")
                }
                b = b.extend("chan")
                if t.chan_dir() == reflect::SEND_DIR {
                    b = b.extend("<-")
                }
                b = b.appending(' ')
                b = append_type_name(b, t.elem(), qualified, false)
            }
            reflect::FUNC => {
                if not elide_func {
                    b = b.extend("func")
                }
                b = b.appending('(')
                {
                    let mutable i = 0
                    while i < t.num_in() {
                        if i > 0 {
                            b = b.extend(", ")
                        }
                        if (i == (t.num_in() - 1)) and t.is_variadic() {
                            b = b.extend("...")
                            b = append_type_name(b, t.in(i).elem(), qualified, false)
                        } else {
                            b = append_type_name(b, t.in(i), qualified, false)
                        }
                        i += 1
                    }
                }
                b = b.appending(')')
                when t.num_out() is {
                    0 => {
                    }
                    1 => {
                        b = b.appending(' ')
                        b = append_type_name(b, t.out(0), qualified, false)
                    }
                    _ => {
                        b = b.extend(" (")
                        {
                            let mutable i_1 = 0
                            while i_1 < t.num_out() {
                                if i_1 > 0 {
                                    b = b.extend(", ")
                                }
                                b = append_type_name(b, t.out(i_1), qualified, false)
                                i_1 += 1
                            }
                        }
                        b = b.appending(')')
                    }
                }
            }
            reflect::STRUCT => {
                b = b.extend("struct{ ")
                {
                    let mutable i_2 = 0
                    while i_2 < t.num_field() {
                        if i_2 > 0 {
                            b = b.extend("; ")
                        }
                        let sf = t.field(i_2)
                        if not sf.anonymous {
                            if qualified and (sf.pkg_path != "") {
                                b = b.appending('"')
                                b = b.extend(sf.pkg_path)
                                b = b.appending('"')
                                b = b.appending('.')
                            }
                            b = b.extend(sf.name)
                            b = b.appending(' ')
                        }
                        b = append_type_name(b, sf.type, qualified, false)
                        if sf.tag != "" {
                            b = b.appending(' ')
                            b = strconv::append_quote(b, (sf.tag as string))
                        }
                        i_2 += 1
                    }
                }
                if b[b.length() - 1] == ' ' {
                    b = b[..<b.length() - 1]
                } else {
                    b = b.appending(' ')
                }
                b = b.appending('}')
            }
            reflect::SLICE | reflect::ARRAY => {
                b = b.appending('[')
                if k == reflect::ARRAY {
                    b = strconv::append_uint(b, (t.len() as uint64), 10)
                }
                b = b.appending(']')
                b = append_type_name(b, t.elem(), qualified, false)
            }
            reflect::MAP => {
                b = b.extend("map[")
                b = append_type_name(b, t.key(), qualified, false)
                b = b.appending(']')
                b = append_type_name(b, t.elem(), qualified, false)
            }
            reflect::PTR => {
                b = b.appending('*')
                b = append_type_name(b, t.elem(), qualified, false)
            }
            reflect::INTERFACE => {
                b = b.extend("interface{ ")
                {
                    let mutable i_3 = 0
                    while i_3 < t.num_method() {
                        if i_3 > 0 {
                            b = b.extend("; ")
                        }
                        let m = t.method(i_3)
                        if qualified and (m.pkg_path != "") {
                            b = b.appending('"')
                            b = b.extend(m.pkg_path)
                            b = b.appending('"')
                            b = b.appending('.')
                        }
                        b = b.extend(m.name)
                        b = append_type_name(b, m.type, qualified, true)
                        i_3 += 1
                    }
                }
                if b[b.length() - 1] == ' ' {
                    b = b[..<b.length() - 1]
                } else {
                    b = b.appending(' ')
                }
                b = b.appending('}')
            }
            _ => {
                panic("invalid kind: " + k.string())
            }
        }
    }
    return b
}
