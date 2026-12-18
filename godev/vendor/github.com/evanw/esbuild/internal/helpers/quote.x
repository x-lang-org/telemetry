module helpers

import unicode.utf8

const HEX_CHARS = "0123456789ABCDEF"

const FIRST_ASCII = 0x20

const LAST_ASCII = 0x7E

const FIRST_HIGH_SURROGATE = 0xD800

const FIRST_LOW_SURROGATE = 0xDC00

const LAST_LOW_SURROGATE = 0xDFFF

function can_print_without_escape(c: character, ascii_only: boolean) -> boolean {
    if c <= LAST_ASCII {
        return (c >= FIRST_ASCII) and (c != '\\') and (c != '"')
    } else {
        return not ascii_only and (c != '\uFEFF') and ((c < FIRST_HIGH_SURROGATE) or (c > LAST_LOW_SURROGATE))
    }
}

export function quote_single(text: string, ascii_only: boolean) -> [byte] {
    return internal_quote(text, ascii_only, '\'')
}

export function quote_for_json(text: string, ascii_only: boolean) -> [byte] {
    return internal_quote(text, ascii_only, '"')
}

function internal_quote(text: string, ascii_only: boolean, quote_char: byte) -> [byte] {
    let mutable len_estimate = 2
    for c in text {
        if can_print_without_escape(c, ascii_only) {
            len_estimate += utf8::rune_len(c)
        } else {
            when c is {
                '\b' | '\f' | '\n' | '\r' | '\t' | '\\' => {
                    len_estimate += 2
                }
                '"' => {
                    if quote_char == '"' {
                        len_estimate += 2
                    }
                }
                '\'' => {
                    if quote_char == '\'' {
                        len_estimate += 2
                    }
                }
                _ => {
                    if c <= 0xFFFF {
                        len_estimate += 6
                    } else {
                        len_estimate += 12
                    }
                }
            }
        }
    }
    let mutable bytes = ([byte])::with_capacity(len_estimate)
    let mutable i = 0
    let n = text.length()
    bytes = bytes.appending(quote_char)
    while i < n {
        let (mutable c_1, mutable width) = decode_wtf8_rune(text[i..])
        if can_print_without_escape(c_1, ascii_only) {
            let start = i
            i += width
            while i < n {
                (c_1, width) = decode_wtf8_rune(text[i..])
                if not can_print_without_escape(c_1, ascii_only) {
                    break
                }
                i += width
            }
            bytes = bytes.extend(text[start..<i])
            continue
        }
        when c_1 is {
            '\b' => {
                bytes = bytes.extend("\\b")
                i += 1
            }
            '\f' => {
                bytes = bytes.extend("\\f")
                i += 1
            }
            '\n' => {
                bytes = bytes.extend("\\n")
                i += 1
            }
            '\r' => {
                bytes = bytes.extend("\\r")
                i += 1
            }
            '\t' => {
                bytes = bytes.extend("\\t")
                i += 1
            }
            '\\' => {
                bytes = bytes.extend("\\\\")
                i += 1
            }
            '"' => {
                if quote_char == '"' {
                    bytes = bytes.extend("\\\"")
                } else {
                    bytes = bytes.appending('"')
                }
                i += 1
            }
            '\'' => {
                if quote_char == '\'' {
                    bytes = bytes.extend("\\'")
                } else {
                    bytes = bytes.appending('\'')
                }
                i += 1
            }
            _ => {
                i += width
                if c_1 <= 0xFFFF {
                    bytes = bytes.appending_all(['\\', 'u', HEX_CHARS[c_1 >> 12], HEX_CHARS[(c_1 >> 8) & 15], HEX_CHARS[(c_1 >> 4) & 15], HEX_CHARS[c_1 & 15]])
                } else {
                    c_1 -= 0x10000
                    let lo = FIRST_HIGH_SURROGATE + ((c_1 >> 10) & 0x3FF)
                    let hi = FIRST_LOW_SURROGATE + (c_1 & 0x3FF)
                    bytes = bytes.appending_all(['\\', 'u', HEX_CHARS[lo >> 12], HEX_CHARS[(lo >> 8) & 15], HEX_CHARS[(lo >> 4) & 15], HEX_CHARS[lo & 15], '\\', 'u', HEX_CHARS[hi >> 12], HEX_CHARS[(hi >> 8) & 15], HEX_CHARS[(hi >> 4) & 15], HEX_CHARS[hi & 15]])
                }
            }
        }
    }
    return bytes.appending(quote_char)
}
