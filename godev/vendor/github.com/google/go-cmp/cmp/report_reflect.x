// Copyright 2019, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import bytes
import fmt
import reflect
import strconv
import strings
import unicode
import unicode.utf8
import "github.com/google/go-cmp/cmp/internal/value"

let any_type = reflect::type_of((nil as (&any))).elem()
let string_type = reflect::type_of((nil as (&string))).elem()
let bytes_type = reflect::type_of((nil as (&[byte]))).elem()
let byte_type = reflect::type_of((nil as (&byte))).elem()

struct FormatValueOptions {
    export avoid_stringer: boolean `json:"AvoidStringer" xml:"AvoidStringer,xdefault"`,
    export print_addresses: boolean `json:"PrintAddresses" xml:"PrintAddresses,xdefault"`,
    export qualified_names: boolean `json:"QualifiedNames" xml:"QualifiedNames,xdefault"`,
    export verbosity_level: integer `json:"VerbosityLevel" xml:"VerbosityLevel,xdefault"`,
    export limit_verbosity: boolean `json:"LimitVerbosity" xml:"LimitVerbosity,xdefault"`,
}

// FormatType prints the type as if it were wrapping s.
// This may return s as-is depending on the current type and TypeMode mode.
export function (opts: FormatOptions).format_type(t: reflect::Type, s: TextNode) -> TextNode {
    when opts.type_mode is {
        AUTO_TYPE => {
            when t.kind() is {
                reflect::STRUCT | reflect::SLICE | reflect::ARRAY | reflect::MAP => {
                    if s.equal(text_nil) {
                        return s
                    }
                }
                _ => {
                    return s
                }
            }
            if opts.diff_mode == DIFF_IDENTICAL {
                return s
            }
        }
        ELIDE_TYPE => {
            return s
        }
    }
    let mutable type_name = value::type_string(t, opts.qualified_names)
    if t.name() == "" {
        when t.kind() is {
            reflect::CHAN | reflect::FUNC | reflect::PTR => {
                type_name = "(" + type_name + ")"
            }
        }
    }
    return &TextWrap { prefix: type_name, value: wrap_parens(s) }
}

// wrapParens wraps s with a set of parenthesis, but avoids it if the
// wrapped node itself is already surrounded by a pair of parenthesis or braces.
// It handles unwrapping one level of pointer-reference nodes.
function wrap_parens(s: TextNode) -> TextNode {
    let mutable ref_node: &TextWrap = nil
    {
        let (mutable s2, ok) = try_as<&TextWrap>(s)
        if ok {
            when s2.metadata is {
                LeafReference | TrunkReference | TrunkReferences => {
                    ref_node = s2
                    {
                        let (s3, ok_1) = try_as<&TextWrap>(ref_node.value)
                        if ok_1 {
                            s2 = s3
                        }
                    }
                }
            }
            let has_parens = strings::has_prefix(s2.prefix, "(") and strings::has_suffix(s2.suffix, ")")
            let has_braces = strings::has_prefix(s2.prefix, "{") and strings::has_suffix(s2.suffix, "}")
            if has_parens or has_braces {
                return s
            }
        }
    }
    if ref_node != nil {
        ref_node.value = &TextWrap { prefix: "(", value: ref_node.value, suffix: ")" }
        return s
    }
    return &TextWrap { prefix: "(", value: s, suffix: ")" }
}

// FormatValue prints the reflect.Value, taking extra care to avoid descending
// into pointers already in ptrs. As pointers are visited, ptrs is also updated.
export function (mutable opts: FormatOptions).format_value(v: reflect::Value, parent_kind: reflect::Kind, ptrs: &PointerReferences) -> TextNode {
    let mutable out: TextNode = nil
    function() {
        if not v.is_valid() {
            out = nil
            return
        }
        let t = v.type()
        if parent_kind == reflect::SLICE {
            let (ptr_ref, visited) = ptrs.push(v.addr())
            if visited {
                out = make_leaf_reference(ptr_ref, false)
                return
            }
            defer ptrs.pop()
            defer function() {
                out = wrap_trunk_reference(ptr_ref, false, out)
            }()
        }
        if not opts.avoid_stringer and v.can_interface() {
            if ((t.kind() != reflect::PTR) and (t.kind() != reflect::INTERFACE)) or not v.is_nil() {
                let mutable prefix: string = ""
                let mutable str_val: string = ""
                function() {
                    defer function() {
                        recover()
                    }()
                    when v.interface() is {
                        Error as v_1 => {
                            str_val = v_1.error()
                            prefix = "e"
                        }
                        fmt::Stringer as v_1 => {
                            str_val = v_1.string()
                            prefix = "s"
                        }
                    }
                }()
                if prefix != "" {
                    out = opts.format_string(prefix, str_val)
                    return
                }
            }
        }
        let mutable skip_type: boolean = false
        defer function() {
            if not skip_type {
                out = opts.format_type(t, out)
            }
        }()
        when t.kind() is {
            reflect::BOOL => {
                out = (fmt::sprint(v.bool()) as TextLine)
                return
            }
            reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                out = (fmt::sprint(v.int()) as TextLine)
                return
            }
            reflect::UINT | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
                out = (fmt::sprint(v.uint()) as TextLine)
                return
            }
            reflect::UINT8 => {
                if (parent_kind == reflect::SLICE) or (parent_kind == reflect::ARRAY) {
                    out = (format_hex(v.uint()) as TextLine)
                    return
                }
                out = (fmt::sprint(v.uint()) as TextLine)
                return
            }
            reflect::UINTPTR => {
                out = (format_hex(v.uint()) as TextLine)
                return
            }
            reflect::FLOAT32 | reflect::FLOAT64 => {
                out = (fmt::sprint(v.float()) as TextLine)
                return
            }
            reflect::COMPLEX64 | reflect::COMPLEX128 => {
                out = (fmt::sprint(v.complex()) as TextLine)
                return
            }
            reflect::STRING => {
                out = opts.format_string("", v.string())
                return
            }
            reflect::UNSAFE_POINTER | reflect::CHAN | reflect::FUNC => {
                out = (format_pointer(value::pointer_of(v), true) as TextLine)
                return
            }
            reflect::STRUCT => {
                let mutable list: TextList = nil
                let v_2 = make_addressable(v)
                let mutable max_len = v_2.num_field()
                if opts.limit_verbosity {
                    max_len = ((1 << opts.verbosity()) >> 1) << 2
                    opts.verbosity_level -= 1
                }
                {
                    let mutable i = 0
                    while i < v_2.num_field() {
                        let mutable vv = v_2.field(i)
                        if vv.is_zero() {
                            i += 1
                            continue
                        }
                        if list.length() == max_len {
                            list.append_ellipsis(DiffStats {})
                            break
                        }
                        let sf = t.field(i)
                        if not is_exported(sf.name) {
                            vv = retrieve_unexported_field(v_2, sf, true)
                        }
                        let s = opts.with_type_mode(AUTO_TYPE).format_value(vv, t.kind(), ptrs)
                        list = list.appending(TextRecord { key: sf.name, value: s })
                        i += 1
                    }
                }
                out = &TextWrap { prefix: "{", value: list, suffix: "}" }
                return
            }
            reflect::SLICE => {
                if v.is_nil() {
                    out = text_nil
                    return
                }
                if t.elem() == byte_type {
                    let b = v.bytes()
                    let is_print_space = function(r: character) -> boolean {
                        return unicode::is_print(r) or unicode::is_space(r)
                    }
                    if (b.length() > 0) and utf8::valid(b) and (bytes::trim_func(b, is_print_space).length() == 0) {
                        out = opts.format_string("", (b as string))
                        skip_type = true
                        out = opts.format_type(t, out)
                        return
                    }
                }
                {
                    let mutable max_len_1 = v.len()
                    if opts.limit_verbosity {
                        max_len_1 = ((1 << opts.verbosity()) >> 1) << 2
                        opts.verbosity_level -= 1
                    }
                    let mutable list_1: TextList = nil
                    {
                        let mutable i_1 = 0
                        while i_1 < v.len() {
                            if list_1.length() == max_len_1 {
                                list_1.append_ellipsis(DiffStats {})
                                break
                            }
                            let s_1 = opts.with_type_mode(ELIDE_TYPE).format_value(v.index(i_1), t.kind(), ptrs)
                            list_1 = list_1.appending(TextRecord { value: s_1 })
                            i_1 += 1
                        }
                    }
                    out = &TextWrap { prefix: "{", value: list_1, suffix: "}" }
                    if (t.kind() == reflect::SLICE) and opts.print_addresses {
                        let header = fmt::sprintf("ptr:%v, len:%d, cap:%d", format_pointer(value::pointer_of(v), false), v.len(), v.cap())
                        out = &TextWrap { prefix: POINTER_DELIM_PREFIX + header + POINTER_DELIM_SUFFIX, value: out }
                    }
                    out = out
                    return
                }
            }
            reflect::ARRAY => {
                let mutable max_len_2 = v.len()
                if opts.limit_verbosity {
                    max_len_2 = ((1 << opts.verbosity()) >> 1) << 2
                    opts.verbosity_level -= 1
                }
                let mutable list_2: TextList = nil
                {
                    let mutable i_2 = 0
                    while i_2 < v.len() {
                        if list_2.length() == max_len_2 {
                            list_2.append_ellipsis(DiffStats {})
                            break
                        }
                        let s_2 = opts.with_type_mode(ELIDE_TYPE).format_value(v.index(i_2), t.kind(), ptrs)
                        list_2 = list_2.appending(TextRecord { value: s_2 })
                        i_2 += 1
                    }
                }
                out = &TextWrap { prefix: "{", value: list_2, suffix: "}" }
                if (t.kind() == reflect::SLICE) and opts.print_addresses {
                    let header_1 = fmt::sprintf("ptr:%v, len:%d, cap:%d", format_pointer(value::pointer_of(v), false), v.len(), v.cap())
                    out = &TextWrap { prefix: POINTER_DELIM_PREFIX + header_1 + POINTER_DELIM_SUFFIX, value: out }
                }
                out = out
                return
            }
            reflect::MAP => {
                if v.is_nil() {
                    out = text_nil
                    return
                }
                let (ptr_ref_1, visited_1) = ptrs.push(v)
                if visited_1 {
                    out = make_leaf_reference(ptr_ref_1, opts.print_addresses)
                    return
                }
                defer ptrs.pop()
                let mutable max_len_3 = v.len()
                if opts.limit_verbosity {
                    max_len_3 = ((1 << opts.verbosity()) >> 1) << 2
                    opts.verbosity_level -= 1
                }
                let mutable list_3: TextList = nil
                for k in value::sort_keys(v.map_keys()) {
                    if list_3.length() == max_len_3 {
                        list_3.append_ellipsis(DiffStats {})
                        break
                    }
                    let sk = format_map_key(k, false, ptrs)
                    let sv = opts.with_type_mode(ELIDE_TYPE).format_value(v.map_index(k), t.kind(), ptrs)
                    list_3 = list_3.appending(TextRecord { key: sk, value: sv })
                }
                out = &TextWrap { prefix: "{", value: list_3, suffix: "}" }
                out = wrap_trunk_reference(ptr_ref_1, opts.print_addresses, out)
                out = out
                return
            }
            reflect::PTR => {
                if v.is_nil() {
                    out = text_nil
                    return
                }
                let (ptr_ref_2, visited_2) = ptrs.push(v)
                if visited_2 {
                    out = make_leaf_reference(ptr_ref_2, opts.print_addresses)
                    out = &TextWrap { prefix: "&", value: out }
                    return
                }
                defer ptrs.pop()
                if v.type().name() == "" {
                    skip_type = true
                }
                out = opts.format_value(v.elem(), t.kind(), ptrs)
                out = wrap_trunk_reference(ptr_ref_2, opts.print_addresses, out)
                out = &TextWrap { prefix: "&", value: out }
                out = out
                return
            }
            reflect::INTERFACE => {
                if v.is_nil() {
                    out = text_nil
                    return
                }
                out = opts.with_type_mode(EMIT_TYPE).format_value(v.elem(), t.kind(), ptrs)
                return
            }
            _ => {
                panic(fmt::sprintf("%v kind not handled", v.kind()))
            }
        }
    }()
    return out
}

function (opts: FormatOptions).format_string(prefix: string, s: string) -> TextNode {
    let mutable max_len = s.length()
    let mutable max_lines = strings::count(s, "\n") + 1
    if opts.limit_verbosity {
        max_len = (1 << opts.verbosity()) << 5
        max_lines = (1 << opts.verbosity()) << 2
    }
    let mutable lines = strings::split(strings::trim_suffix(s, "\n"), "\n")
    let mutable is_triple_quoted = (lines.length() >= 4) and ((opts.diff_mode == '-') or (opts.diff_mode == '+'))
    {
        let mutable i = 0
        while (i < lines.length()) and is_triple_quoted {
            lines[i] = strings::trim_prefix(strings::trim_suffix(lines[i], "\r"), "\r")
            let is_printable = function(r: character) -> boolean {
                return unicode::is_print(r) or (r == '\t')
            }
            let line = lines[i]
            is_triple_quoted = not strings::has_prefix(strings::trim_prefix(line, prefix), "\"\"\"") and not strings::has_prefix(line, "...") and (strings::trim_func(line, is_printable) == "") and (line.length() <= max_len)
            i += 1
        }
    }
    if is_triple_quoted {
        let mutable list: TextList = nil
        list = list.appending(TextRecord { diff: opts.diff_mode, value: ((prefix + "\"\"\"") as TextLine), elide_comma: true })
        for (i_1, line_1) in lines {
            {
                let num_elided = lines.length() - i_1
                if (i_1 == (max_lines - 1)) and (num_elided > 1) {
                    let comment = (fmt::sprintf("%d elided lines", num_elided) as CommentString)
                    list = list.appending(TextRecord { diff: opts.diff_mode, value: text_ellipsis, elide_comma: true, comment: comment })
                    break
                }
            }
            list = list.appending(TextRecord { diff: opts.diff_mode, value: (line_1 as TextLine), elide_comma: true })
        }
        list = list.appending(TextRecord { diff: opts.diff_mode, value: ((prefix + "\"\"\"") as TextLine), elide_comma: true })
        return &TextWrap { prefix: "(", value: list, suffix: ")" }
    }
    if s.length() > (max_len + text_ellipsis.length()) {
        return ((prefix + format_string(s[..<max_len]) + (text_ellipsis as string)) as TextLine)
    }
    return ((prefix + format_string(s)) as TextLine)
}

// formatMapKey formats v as if it were a map key.
// The result is guaranteed to be a single line.
function format_map_key(v: reflect::Value, disambiguate: boolean, ptrs: &PointerReferences) -> string {
    let mutable opts: FormatOptions = FormatOptions {}
    opts.diff_mode = DIFF_IDENTICAL
    opts.type_mode = ELIDE_TYPE
    opts.print_addresses = disambiguate
    opts.avoid_stringer = disambiguate
    opts.qualified_names = disambiguate
    opts.verbosity_level = MAX_VERBOSITY_PRESET
    opts.limit_verbosity = true
    let s = opts.format_value(v, reflect::MAP, ptrs).string()
    return strings::trim_space(s)
}

// formatString prints s as a double-quoted or backtick-quoted string.
function format_string(s: string) -> string {
    let qs = strconv::quote(s)
    if qs.length() == (1 + s.length() + 1) {
        return qs
    }
    let raw_invalid = function(r: character) -> boolean {
        return (r == '`') or (r == '\n') or not (unicode::is_print(r) or (r == '\t'))
    }
    if utf8::valid_string(s) and (strings::index_func(s, raw_invalid) < 0) {
        return "`" + s + "`"
    }
    return qs
}

// formatHex prints u as a hexadecimal integer in Go notation.
function format_hex(u: uint64) -> string {
    let mutable f: string = ""
    when {
        (u <= 0xff) => {
            f = "0x%02x"
        }
        (u <= 0xffff) => {
            f = "0x%04x"
        }
        (u <= 0xffffff) => {
            f = "0x%06x"
        }
        (u <= 0xffffffff) => {
            f = "0x%08x"
        }
        (u <= 0xffffffffff) => {
            f = "0x%010x"
        }
        (u <= 0xffffffffffff) => {
            f = "0x%012x"
        }
        (u <= 0xffffffffffffff) => {
            f = "0x%014x"
        }
        (u <= 0xffffffffffffffff) => {
            f = "0x%016x"
        }
    }
    return fmt::sprintf(f, u)
}
