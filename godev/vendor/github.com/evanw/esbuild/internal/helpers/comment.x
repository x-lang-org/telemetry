module helpers

import strings

export function escape_closing_tag(mutable text: string, slash_tag: string) -> string {
    if slash_tag == "" {
        return text
    }
    let mutable i = strings::index(text, "</")
    if i < 0 {
        return text
    }
    let b: strings::Builder = strings::Builder {}
    loop {
        b.write_string(text[..<i + 1])
        text = text[i + 1..]
        if (text.length() >= slash_tag.length()) and strings::equal_fold(text[..<slash_tag.length()], slash_tag) {
            b.write_byte('\\')
        }
        i = strings::index(text, "</")
        if i < 0 {
            break
        }
    }
    b.write_string(text)
    return b.string()
}
