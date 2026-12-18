module yaml

import encoding.base64
import math
import regexp
import strconv
import strings
import time

struct ResolveMapItem {
    value: any,
    tag: string,
}

let resolve_table = ([byte])::with_length(256)

let resolve_map = ({string: ResolveMapItem})::new()

function init() {
    let mutable t = resolve_table
    t[('+' as integer)] = 'S'
    t[('-' as integer)] = 'S'
    for c in "0123456789" {
        t[(c as integer)] = 'D'
    }
    for c_1 in "yYnNtTfFoO~" {
        t[(c_1 as integer)] = 'M'
    }
    t[('.' as integer)] = '.'
    let resolve_map_list = ([struct { v: any, tag: string, l: [string] }]) { struct { v: any, tag: string, l: [string] } { v: true, tag: YAML_BOOL_TAG, l: ([string]) { "y", "Y", "yes", "Yes", "YES" } }, struct { v: any, tag: string, l: [string] } { v: true, tag: YAML_BOOL_TAG, l: ([string]) { "true", "True", "TRUE" } }, struct { v: any, tag: string, l: [string] } { v: true, tag: YAML_BOOL_TAG, l: ([string]) { "on", "On", "ON" } }, struct { v: any, tag: string, l: [string] } { v: false, tag: YAML_BOOL_TAG, l: ([string]) { "n", "N", "no", "No", "NO" } }, struct { v: any, tag: string, l: [string] } { v: false, tag: YAML_BOOL_TAG, l: ([string]) { "false", "False", "FALSE" } }, struct { v: any, tag: string, l: [string] } { v: false, tag: YAML_BOOL_TAG, l: ([string]) { "off", "Off", "OFF" } }, struct { v: any, tag: string, l: [string] } { v: nil, tag: YAML_NULL_TAG, l: ([string]) { "", "~", "null", "Null", "NULL" } }, struct { v: any, tag: string, l: [string] } { v: math::nan(), tag: YAML_FLOAT_TAG, l: ([string]) { ".nan", ".NaN", ".NAN" } }, struct { v: any, tag: string, l: [string] } { v: math::inf(+1), tag: YAML_FLOAT_TAG, l: ([string]) { ".inf", ".Inf", ".INF" } }, struct { v: any, tag: string, l: [string] } { v: math::inf(+1), tag: YAML_FLOAT_TAG, l: ([string]) { "+.inf", "+.Inf", "+.INF" } }, struct { v: any, tag: string, l: [string] } { v: math::inf(-1), tag: YAML_FLOAT_TAG, l: ([string]) { "-.inf", "-.Inf", "-.INF" } }, struct { v: any, tag: string, l: [string] } { v: "<<", tag: YAML_MERGE_TAG, l: ([string]) { "<<" } } }
    let mutable m = resolve_map
    for item in resolve_map_list {
        for s in item.l {
            m[s] = ResolveMapItem { value: item.v, tag: item.tag }
        }
    }
}

const LONG_TAG_PREFIX = "tag:yaml.org,2002:"

function short_tag(tag: string) -> string {
    if strings::has_prefix(tag, LONG_TAG_PREFIX) {
        return "!!" + tag[LONG_TAG_PREFIX.length()..]
    }
    return tag
}

function long_tag(tag: string) -> string {
    if strings::has_prefix(tag, "!!") {
        return LONG_TAG_PREFIX + tag[2..]
    }
    return tag
}

function resolvable_tag(tag: string) -> boolean {
    when tag is {
        "" | YAML_STR_TAG | YAML_BOOL_TAG | YAML_INT_TAG | YAML_FLOAT_TAG | YAML_NULL_TAG | YAML_TIMESTAMP_TAG => {
            return true
        }
    }
    return false
}

let yaml_style_float = regexp::must_compile("^[-+]?(\\.[0-9]+|[0-9]+(\\.[0-9]*)?)([eE][-+]?[0-9]+)?$")

function resolve(tag: string, in: string) -> (string, any) {
    let mutable rtag: string = ""
    let mutable out: any = nil
    function() {
        if not resolvable_tag(tag) {
            (rtag, out) = (tag, in)
            return
        }
        defer function() {
            when tag is {
                "" | rtag | YAML_STR_TAG | YAML_BINARY_TAG => {
                    return
                }
                YAML_FLOAT_TAG => {
                    if rtag == YAML_INT_TAG {
                        when out is {
                            int64 as v => {
                                rtag = YAML_FLOAT_TAG
                                out = (v as float)
                                return
                            }
                            integer as v => {
                                rtag = YAML_FLOAT_TAG
                                out = (v as float)
                                return
                            }
                        }
                    }
                }
            }
            failf("cannot decode %s `%s` as a %s", short_tag(rtag), in, short_tag(tag))
        }()
        let mutable hint = ('N' as byte)
        if in != "" {
            hint = resolve_table[in[0]]
        }
        if (hint != 0) and (tag != YAML_STR_TAG) and (tag != YAML_BINARY_TAG) {
            {
                let (item, ok) = resolve_map[in]
                if ok {
                    (rtag, out) = (item.tag, item.value)
                    return
                }
            }
            when hint is {
                'M' => {
                }
                '.' => {
                    let (floatv, mutable err) = strconv::parse_float(in, 64)
                    if err == nil {
                        (rtag, out) = (YAML_FLOAT_TAG, floatv)
                        return
                    }
                }
                'D' | 'S' => {
                    if (tag == "") or (tag == YAML_TIMESTAMP_TAG) {
                        let (t, ok_1) = parse_timestamp(in)
                        if ok_1 {
                            (rtag, out) = (YAML_TIMESTAMP_TAG, t)
                            return
                        }
                    }
                    let plain = strings::replace(in, "_", "", -1)
                    let (intv, mutable err_1) = strconv::parse_int(plain, 0, 64)
                    if err_1 == nil {
                        if intv == ((intv as integer) as int64) {
                            (rtag, out) = (YAML_INT_TAG, (intv as integer))
                            return
                        } else {
                            (rtag, out) = (YAML_INT_TAG, intv)
                            return
                        }
                    }
                    let (uintv, _tmp) = strconv::parse_uint(plain, 0, 64)
                    err_1 = _tmp
                    if err_1 == nil {
                        (rtag, out) = (YAML_INT_TAG, uintv)
                        return
                    }
                    if yaml_style_float.match_string(plain) {
                        let (floatv_1, mutable err_2) = strconv::parse_float(plain, 64)
                        if err_2 == nil {
                            (rtag, out) = (YAML_FLOAT_TAG, floatv_1)
                            return
                        }
                    }
                    if strings::has_prefix(plain, "0b") {
                        let (intv_1, mutable err_3) = strconv::parse_int(plain[2..], 2, 64)
                        if err_3 == nil {
                            if intv_1 == ((intv_1 as integer) as int64) {
                                (rtag, out) = (YAML_INT_TAG, (intv_1 as integer))
                                return
                            } else {
                                (rtag, out) = (YAML_INT_TAG, intv_1)
                                return
                            }
                        }
                        let (uintv_1, _tmp_1) = strconv::parse_uint(plain[2..], 2, 64)
                        err_3 = _tmp_1
                        if err_3 == nil {
                            (rtag, out) = (YAML_INT_TAG, uintv_1)
                            return
                        }
                    } else if strings::has_prefix(plain, "-0b") {
                        let (intv_2, mutable err_4) = strconv::parse_int("-" + plain[3..], 2, 64)
                        if err_4 == nil {
                            if true or (intv_2 == ((intv_2 as integer) as int64)) {
                                (rtag, out) = (YAML_INT_TAG, (intv_2 as integer))
                                return
                            } else {
                                (rtag, out) = (YAML_INT_TAG, intv_2)
                                return
                            }
                        }
                    }
                }
                _ => {
                    panic("resolveTable item not yet handled: " + ((hint as character) as string) + " (with " + in + ")")
                }
            }
        }
        (rtag, out) = (YAML_STR_TAG, in)
        return
    }()
    return (rtag, out)
}

// encodeBase64 encodes s as base64 that is broken up into multiple lines
// as appropriate for the resulting length.
function encode_base64(s: string) -> string {
    const LINE_LEN = 70
    let enc_len = base64::std_encoding.encoded_len(s.length())
    let lines = (enc_len / LINE_LEN) + 1
    let buf = ([byte])::with_length((enc_len * 2) + lines)
    let in = buf[0..<enc_len]
    let mutable out = buf[enc_len..]
    base64::std_encoding.encode(in, (s as [byte]))
    let mutable k = 0
    {
        let mutable i = 0
        while i < in.length() {
            let mutable j = i + LINE_LEN
            if j > in.length() {
                j = in.length()
            }
            k += out[k..].copy_from(in[i..<j])
            if lines > 1 {
                out[k] = '\n'
                k += 1
            }
            i += LINE_LEN
        }
    }
    return (out[..<k] as string)
}

// This is a subset of the formats allowed by the regular expression
// defined at http://yaml.org/type/timestamp.html.
let allowed_timestamp_formats = ([string]) { "2006-1-2T15:4:5.999999999Z07:00", "2006-1-2t15:4:5.999999999Z07:00", "2006-1-2 15:4:5.999999999", "2006-1-2" }

// parseTimestamp parses s as a timestamp string and
// returns the timestamp and reports whether it succeeded.
// Timestamp formats are defined at http://yaml.org/type/timestamp.html
function parse_timestamp(s: string) -> (time::Time, boolean) {
    let mutable i = 0
    while i < s.length() {
        {
            let c = s[i]
            if (c < '0') or (c > '9') {
                break
            }
        }
        i += 1
    }
    if (i != 4) or (i == s.length()) or (s[i] != '-') {
        return (time::Time {}, false)
    }
    for format in allowed_timestamp_formats {
        {
            let (t, err) = time::parse(format, s)
            if err == nil {
                return (t, true)
            }
        }
    }
    return (time::Time {}, false)
}
