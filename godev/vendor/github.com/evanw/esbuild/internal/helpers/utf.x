module helpers

import strings
import unicode.utf8

export function contains_non_bmp_code_point(text: string) -> boolean {
    for c in text {
        if c > 0xFFFF {
            return true
        }
    }
    return false
}

// This does "ContainsNonBMPCodePoint(UTF16ToString(text))" without any allocations
export function contains_non_bmp_code_point_utf16(text: [uint16]) -> boolean {
    {
        let n = text.length()
        if n > 0 {
            for (i, c) in text[..<n - 1] {
                if (c >= 0xD800) and (c <= 0xDBFF) {
                    {
                        let c2 = text[i + 1]
                        if (c2 >= 0xDC00) and (c2 <= 0xDFFF) {
                            return true
                        }
                    }
                }
            }
        }
    }
    return false
}

export function string_to_utf16(text: string) -> [uint16] {
    let mutable decoded = ([uint16])::with_capacity(text.length())
    for c in text {
        if c <= 0xFFFF {
            decoded = decoded.appending((c as uint16))
        } else {
            c -= 0x10000
            decoded = decoded.appending_all([((0xD800 + ((c >> 10) & 0x3FF)) as uint16), ((0xDC00 + (c & 0x3FF)) as uint16)])
        }
    }
    return decoded
}

export function utf16_to_string(text: [uint16]) -> string {
    let temp: [byte; utf8::UTF_MAX] = ([byte; utf8::UTF_MAX])::zero()
    let b = strings::Builder {}
    let n = text.length()
    {
        let mutable i = 0
        while i < n {
            let mutable r1 = (text[i] as character)
            if (r1 >= 0xD800) and (r1 <= 0xDBFF) and ((i + 1) < n) {
                {
                    let r2 = (text[i + 1] as character)
                    if (r2 >= 0xDC00) and (r2 <= 0xDFFF) {
                        r1 = (((r1 - 0xD800) << 10) | (r2 - 0xDC00)) + 0x10000
                        i += 1
                    }
                }
            }
            let width = encode_wtf8_rune(temp[..], r1)
            b.write(temp[..<width])
            i += 1
        }
    }
    return b.string()
}

export function utf16_to_string_with_validation(text: [uint16]) -> (string, uint16, boolean) {
    let temp: [byte; utf8::UTF_MAX] = ([byte; utf8::UTF_MAX])::zero()
    let b = strings::Builder {}
    let n = text.length()
    {
        let mutable i = 0
        while i < n {
            let mutable r1 = (text[i] as character)
            if (r1 >= 0xD800) and (r1 <= 0xDBFF) {
                if (i + 1) < n {
                    {
                        let r2 = (text[i + 1] as character)
                        if (r2 >= 0xDC00) and (r2 <= 0xDFFF) {
                            r1 = (((r1 - 0xD800) << 10) | (r2 - 0xDC00)) + 0x10000
                            i += 1
                        } else {
                            return ("", (r1 as uint16), false)
                        }
                    }
                } else {
                    return ("", (r1 as uint16), false)
                }
            } else if (r1 >= 0xDC00) and (r1 <= 0xDFFF) {
                return ("", (r1 as uint16), false)
            }
            let width = encode_wtf8_rune(temp[..], r1)
            b.write(temp[..<width])
            i += 1
        }
    }
    return (b.string(), 0, true)
}

// Does "UTF16ToString(text) == str" without a temporary allocation
export function utf16_equals_string(text: [uint16], str: string) -> boolean {
    if text.length() > str.length() {
        return false
    }
    let temp: [byte; utf8::UTF_MAX] = ([byte; utf8::UTF_MAX])::zero()
    let n = text.length()
    let mutable j = 0
    {
        let mutable i = 0
        while i < n {
            let mutable r1 = (text[i] as character)
            if (r1 >= 0xD800) and (r1 <= 0xDBFF) and ((i + 1) < n) {
                {
                    let r2 = (text[i + 1] as character)
                    if (r2 >= 0xDC00) and (r2 <= 0xDFFF) {
                        r1 = (((r1 - 0xD800) << 10) | (r2 - 0xDC00)) + 0x10000
                        i += 1
                    }
                }
            }
            let width = encode_wtf8_rune(temp[..], r1)
            if (j + width) > str.length() {
                return false
            }
            {
                let mutable k = 0
                while k < width {
                    if temp[k] != str[j] {
                        return false
                    }
                    j += 1
                    k += 1
                }
            }
            i += 1
        }
    }
    return j == str.length()
}

export function utf16_equals_utf16(a: [uint16], b: [uint16]) -> boolean {
    if a.length() == b.length() {
        for (i, c) in a {
            if c != b[i] {
                return false
            }
        }
        return true
    }
    return false
}

// This is a clone of "utf8.EncodeRune" that has been modified to encode using
// WTF-8 instead. See https://simonsapin.github.io/wtf-8/ for more info.
function encode_wtf8_rune(mutable p: [byte], mutable r: character) -> integer {
    {
        let i = (r as uint32)
        when {
            (i <= 0x7F) => {
                p[0] = (r as byte)
                return 1
            }
            (i <= 0x7FF) => {
                _ = p[1]
                p[0] = 0xC0 | ((r >> 6) as byte)
                p[1] = 0x80 | ((r as byte) & 0x3F)
                return 2
            }
            (i > utf8::MAX_RUNE) => {
                r = utf8::RUNE_ERROR
                {
                    _ = p[2]
                    p[0] = 0xE0 | ((r >> 12) as byte)
                    p[1] = 0x80 | (((r >> 6) as byte) & 0x3F)
                    p[2] = 0x80 | ((r as byte) & 0x3F)
                    return 3
                }
            }
            (i <= 0xFFFF) => {
                _ = p[2]
                p[0] = 0xE0 | ((r >> 12) as byte)
                p[1] = 0x80 | (((r >> 6) as byte) & 0x3F)
                p[2] = 0x80 | ((r as byte) & 0x3F)
                return 3
            }
            _ => {
                _ = p[3]
                p[0] = 0xF0 | ((r >> 18) as byte)
                p[1] = 0x80 | (((r >> 12) as byte) & 0x3F)
                p[2] = 0x80 | (((r >> 6) as byte) & 0x3F)
                p[3] = 0x80 | ((r as byte) & 0x3F)
                return 4
            }
        }
    }
}

// This is a clone of "utf8.DecodeRuneInString" that has been modified to
// decode using WTF-8 instead. See https://simonsapin.github.io/wtf-8/ for
// more info.
export function decode_wtf8_rune(s: string) -> (character, integer) {
    let n = s.length()
    if n < 1 {
        return (utf8::RUNE_ERROR, 0)
    }
    let s0 = s[0]
    if s0 < 0x80 {
        return ((s0 as character), 1)
    }
    let mutable sz: integer = 0
    if (s0 & 0xE0) == 0xC0 {
        sz = 2
    } else if (s0 & 0xF0) == 0xE0 {
        sz = 3
    } else if (s0 & 0xF8) == 0xF0 {
        sz = 4
    } else {
        return (utf8::RUNE_ERROR, 1)
    }
    if n < sz {
        return (utf8::RUNE_ERROR, 0)
    }
    let s1 = s[1]
    if (s1 & 0xC0) != 0x80 {
        return (utf8::RUNE_ERROR, 1)
    }
    if sz == 2 {
        let cp = (((s0 & 0x1F) as character) << 6) | ((s1 & 0x3F) as character)
        if cp < 0x80 {
            return (utf8::RUNE_ERROR, 1)
        }
        return (cp, 2)
    }
    let s2 = s[2]
    if (s2 & 0xC0) != 0x80 {
        return (utf8::RUNE_ERROR, 1)
    }
    if sz == 3 {
        let cp_1 = (((s0 & 0x0F) as character) << 12) | (((s1 & 0x3F) as character) << 6) | ((s2 & 0x3F) as character)
        if cp_1 < 0x0800 {
            return (utf8::RUNE_ERROR, 1)
        }
        return (cp_1, 3)
    }
    let s3 = s[3]
    if (s3 & 0xC0) != 0x80 {
        return (utf8::RUNE_ERROR, 1)
    }
    let cp_2 = (((s0 & 0x07) as character) << 18) | (((s1 & 0x3F) as character) << 12) | (((s2 & 0x3F) as character) << 6) | ((s3 & 0x3F) as character)
    if (cp_2 < 0x010000) or (cp_2 > 0x10FFFF) {
        return (utf8::RUNE_ERROR, 1)
    }
    return (cp_2, 4)
}
