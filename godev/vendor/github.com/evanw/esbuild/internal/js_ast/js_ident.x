module js_ast

import strings
import unicode
import unicode.utf8

export function is_identifier(text: string) -> boolean {
    if text.length() == 0 {
        return false
    }
    for (i, code_point) in text {
        if i == 0 {
            if not is_identifier_start(code_point) {
                return false
            }
        } else {
            if not is_identifier_continue(code_point) {
                return false
            }
        }
    }
    return true
}

export function is_identifier_es5_and_es_next(text: string) -> boolean {
    if text.length() == 0 {
        return false
    }
    for (i, code_point) in text {
        if i == 0 {
            if not is_identifier_start_es5_and_es_next(code_point) {
                return false
            }
        } else {
            if not is_identifier_continue_es5_and_es_next(code_point) {
                return false
            }
        }
    }
    return true
}

export function force_valid_identifier(mutable text: string) -> string {
    if is_identifier(text) {
        return text
    }
    let sb = strings::Builder {}
    let (c, width) = utf8::decode_rune_in_string(text)
    text = text[width..]
    if is_identifier_start(c) {
        sb.write_rune(c)
    } else {
        sb.write_rune('_')
    }
    while text != "" {
        let (c_1, width_1) = utf8::decode_rune_in_string(text)
        text = text[width_1..]
        if is_identifier_continue(c_1) {
            sb.write_rune(c_1)
        } else {
            sb.write_rune('_')
        }
    }
    return sb.string()
}

// This does "IsIdentifier(UTF16ToString(text))" without any allocations
export function is_identifier_utf16(text: [uint16]) -> boolean {
    let n = text.length()
    if n == 0 {
        return false
    }
    {
        let mutable i = 0
        while i < n {
            let is_start = i == 0
            let mutable r1 = (text[i] as character)
            if (r1 >= 0xD800) and (r1 <= 0xDBFF) and ((i + 1) < n) {
                {
                    let r2 = (text[i + 1] as character)
                    if (r2 >= 0xDC00) and (r2 <= 0xDFFF) {
                        r1 = (r1 << 10) + r2 + (0x10000 - (0xD800 << 10) - 0xDC00)
                        i += 1
                    }
                }
            }
            if is_start {
                if not is_identifier_start(r1) {
                    return false
                }
            } else {
                if not is_identifier_continue(r1) {
                    return false
                }
            }
            i += 1
        }
    }
    return true
}

// This does "IsIdentifierES5AndESNext(UTF16ToString(text))" without any allocations
export function is_identifier_es5_and_es_next_utf16(text: [uint16]) -> boolean {
    let n = text.length()
    if n == 0 {
        return false
    }
    {
        let mutable i = 0
        while i < n {
            let is_start = i == 0
            let mutable r1 = (text[i] as character)
            if (r1 >= 0xD800) and (r1 <= 0xDBFF) and ((i + 1) < n) {
                {
                    let r2 = (text[i + 1] as character)
                    if (r2 >= 0xDC00) and (r2 <= 0xDFFF) {
                        r1 = (r1 << 10) + r2 + (0x10000 - (0xD800 << 10) - 0xDC00)
                        i += 1
                    }
                }
            }
            if is_start {
                if not is_identifier_start_es5_and_es_next(r1) {
                    return false
                }
            } else {
                if not is_identifier_continue_es5_and_es_next(r1) {
                    return false
                }
            }
            i += 1
        }
    }
    return true
}

export function is_identifier_start(code_point: character) -> boolean {
    when code_point is {
        '_' | '$' | 'a' | 'b' | 'c' | 'd' | 'e' | 'f' | 'g' | 'h' | 'i' | 'j' | 'k' | 'l' | 'm' | 'n' | 'o' | 'p' | 'q' | 'r' | 's' | 't' | 'u' | 'v' | 'w' | 'x' | 'y' | 'z' | 'A' | 'B' | 'C' | 'D' | 'E' | 'F' | 'G' | 'H' | 'I' | 'J' | 'K' | 'L' | 'M' | 'N' | 'O' | 'P' | 'Q' | 'R' | 'S' | 'T' | 'U' | 'V' | 'W' | 'X' | 'Y' | 'Z' => {
            return true
        }
    }
    if code_point < 0x7F {
        return false
    }
    return unicode::is(id_start_es5_or_es_next, code_point)
}

export function is_identifier_continue(code_point: character) -> boolean {
    when code_point is {
        '_' | '$' | '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | 'a' | 'b' | 'c' | 'd' | 'e' | 'f' | 'g' | 'h' | 'i' | 'j' | 'k' | 'l' | 'm' | 'n' | 'o' | 'p' | 'q' | 'r' | 's' | 't' | 'u' | 'v' | 'w' | 'x' | 'y' | 'z' | 'A' | 'B' | 'C' | 'D' | 'E' | 'F' | 'G' | 'H' | 'I' | 'J' | 'K' | 'L' | 'M' | 'N' | 'O' | 'P' | 'Q' | 'R' | 'S' | 'T' | 'U' | 'V' | 'W' | 'X' | 'Y' | 'Z' => {
            return true
        }
    }
    if code_point < 0x7F {
        return false
    }
    if (code_point == 0x200C) or (code_point == 0x200D) {
        return true
    }
    return unicode::is(id_continue_es5_or_es_next, code_point)
}

export function is_identifier_start_es5_and_es_next(code_point: character) -> boolean {
    when code_point is {
        '_' | '$' | 'a' | 'b' | 'c' | 'd' | 'e' | 'f' | 'g' | 'h' | 'i' | 'j' | 'k' | 'l' | 'm' | 'n' | 'o' | 'p' | 'q' | 'r' | 's' | 't' | 'u' | 'v' | 'w' | 'x' | 'y' | 'z' | 'A' | 'B' | 'C' | 'D' | 'E' | 'F' | 'G' | 'H' | 'I' | 'J' | 'K' | 'L' | 'M' | 'N' | 'O' | 'P' | 'Q' | 'R' | 'S' | 'T' | 'U' | 'V' | 'W' | 'X' | 'Y' | 'Z' => {
            return true
        }
    }
    if code_point < 0x7F {
        return false
    }
    return unicode::is(id_start_es5_and_es_next, code_point)
}

export function is_identifier_continue_es5_and_es_next(code_point: character) -> boolean {
    when code_point is {
        '_' | '$' | '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | 'a' | 'b' | 'c' | 'd' | 'e' | 'f' | 'g' | 'h' | 'i' | 'j' | 'k' | 'l' | 'm' | 'n' | 'o' | 'p' | 'q' | 'r' | 's' | 't' | 'u' | 'v' | 'w' | 'x' | 'y' | 'z' | 'A' | 'B' | 'C' | 'D' | 'E' | 'F' | 'G' | 'H' | 'I' | 'J' | 'K' | 'L' | 'M' | 'N' | 'O' | 'P' | 'Q' | 'R' | 'S' | 'T' | 'U' | 'V' | 'W' | 'X' | 'Y' | 'Z' => {
            return true
        }
    }
    if code_point < 0x7F {
        return false
    }
    if (code_point == 0x200C) or (code_point == 0x200D) {
        return true
    }
    return unicode::is(id_continue_es5_and_es_next, code_point)
}

// See the "White Space Code Points" table in the ECMAScript standard
export function is_whitespace(code_point: character) -> boolean {
    when code_point is {
        '\u0009' | '\u000B' | '\u000C' | '\u0020' | '\u00A0' | '\u1680' | '\u2000' | '\u2001' | '\u2002' | '\u2003' | '\u2004' | '\u2005' | '\u2006' | '\u2007' | '\u2008' | '\u2009' | '\u200A' | '\u202F' | '\u205F' | '\u3000' | '\uFEFF' => {
            return true
        }
        _ => {
            return false
        }
    }
}
