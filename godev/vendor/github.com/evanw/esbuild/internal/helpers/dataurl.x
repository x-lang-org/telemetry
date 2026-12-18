module helpers

import strings
import unicode.utf8

// See "scripts/dataurl-escapes.html" for how this was derived
export function encode_string_as_percent_escaped_data_url(mime_type: string, text: string) -> (string, boolean) {
    let hex = "0123456789ABCDEF"
    let sb = strings::Builder {}
    let n = text.length()
    let mutable i = 0
    let mutable run_start = 0
    sb.write_string("data:")
    sb.write_string(mime_type)
    sb.write_byte(',')
    let mutable trailing_start = n
    while trailing_start > 0 {
        {
            let c = text[trailing_start - 1]
            if (c > 0x20) or (c == '\t') or (c == '\n') or (c == '\r') {
                break
            }
        }
        trailing_start -= 1
    }
    while i < n {
        let (c_1, width) = utf8::decode_rune_in_string(text[i..])
        if (c_1 == utf8::RUNE_ERROR) and (width == 1) {
            return ("", false)
        }
        if (c_1 == '\t') or (c_1 == '\n') or (c_1 == '\r') or (c_1 == '#') or (i >= trailing_start) or ((c_1 == '%') and ((i + 2) < n) and is_hex(text[i + 1]) and is_hex(text[i + 2])) {
            if run_start < i {
                sb.write_string(text[run_start..<i])
            }
            sb.write_byte('%')
            sb.write_byte(hex[c_1 >> 4])
            sb.write_byte(hex[c_1 & 15])
            run_start = i + width
        }
        i += width
    }
    if run_start < n {
        sb.write_string(text[run_start..])
    }
    return (sb.string(), true)
}

function is_hex(c: byte) -> boolean {
    return ((c >= '0') and (c <= '9')) or ((c >= 'a') and (c <= 'f')) or ((c >= 'A') and (c <= 'F'))
}
