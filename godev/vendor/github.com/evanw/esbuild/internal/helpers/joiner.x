module helpers

import bytes
import strings

// This provides an efficient way to join lots of big string and byte slices
// together. It avoids the cost of repeatedly reallocating as the buffer grows
// by measuring exactly how big the buffer should be and then allocating once.
// This is a measurable speedup.
export struct Joiner {
    strings: [JoinerString],
    bytes: [JoinerBytes],
    length_field: uint32,
    last_byte_field: byte,
}

struct JoinerString {
    data: string,
    offset: uint32,
}

struct JoinerBytes {
    data: [byte],
    offset: uint32,
}

export function (mutable j: &Joiner).add_string(data: string) {
    if data.length() > 0 {
        j.last_byte_field = data[data.length() - 1]
    }
    j.strings = j.strings.appending(JoinerString { data: data, offset: j.length_field })
    j.length_field += (data.length() as uint32)
}

export function (mutable j: &Joiner).add_bytes(data: [byte]) {
    if data.length() > 0 {
        j.last_byte_field = data[data.length() - 1]
    }
    j.bytes = j.bytes.appending(JoinerBytes { data: data, offset: j.length_field })
    j.length_field += (data.length() as uint32)
}

export function (j: &Joiner).last_byte() -> byte {
    return j.last_byte_field
}

export function (j: &Joiner).length() -> uint32 {
    return j.length_field
}

export function (j: &Joiner).ensure_newline_at_end() {
    if (j.length_field > 0) and (j.last_byte_field != '\n') {
        j.add_string("\n")
    }
}

export function (j: &Joiner).done() -> [byte] {
    if (j.strings.length() == 0) and (j.bytes.length() == 1) and (j.bytes[0].offset == 0) {
        return j.bytes[0].data
    }
    let buffer = ([byte])::with_length(j.length_field)
    for item in j.strings {
        buffer[item.offset..].copy_from(item.data)
    }
    for item_1 in j.bytes {
        buffer[item_1.offset..].copy_from(item_1.data)
    }
    return buffer
}

export function (j: &Joiner).contains(s: string, b: [byte]) -> boolean {
    for item in j.strings {
        if strings::contains(item.data, s) {
            return true
        }
    }
    for item_1 in j.bytes {
        if bytes::contains(item_1.data, b) {
            return true
        }
    }
    return false
}
