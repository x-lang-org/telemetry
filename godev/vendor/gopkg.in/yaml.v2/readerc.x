module yaml

import io

// Set the reader error and return 0.
function yaml_parser_set_reader_error(mutable parser: &Yaml_parser_t, problem: string, offset: integer, value: integer) -> boolean {
    parser.error = YAML_READER_ERROR
    parser.problem = problem
    parser.problem_offset = offset
    parser.problem_value = value
    return false
}

// Byte order marks.
const BOM_UTF8 = "\xef\xbb\xbf"
const BOM_UTF16_LE = "\xff\xfe"
const BOM_UTF16_BE = "\xfe\xff"

// Determine the input stream encoding by checking the BOM symbol. If no BOM is
// found, the UTF-8 encoding is assumed. Return 1 on success, 0 on failure.
function yaml_parser_determine_encoding(mutable parser: &Yaml_parser_t) -> boolean {
    while not parser.eof and ((parser.raw_buffer.length() - parser.raw_buffer_pos) < 3) {
        if not yaml_parser_update_raw_buffer(parser) {
            return false
        }
    }
    let buf = parser.raw_buffer
    let pos = parser.raw_buffer_pos
    let avail = buf.length() - pos
    if (avail >= 2) and (buf[pos] == BOM_UTF16_LE[0]) and (buf[pos + 1] == BOM_UTF16_LE[1]) {
        parser.encoding = YAML_UTF16_LE_ENCODING
        parser.raw_buffer_pos += 2
        parser.offset += 2
    } else if (avail >= 2) and (buf[pos] == BOM_UTF16_BE[0]) and (buf[pos + 1] == BOM_UTF16_BE[1]) {
        parser.encoding = YAML_UTF16_BE_ENCODING
        parser.raw_buffer_pos += 2
        parser.offset += 2
    } else if (avail >= 3) and (buf[pos] == BOM_UTF8[0]) and (buf[pos + 1] == BOM_UTF8[1]) and (buf[pos + 2] == BOM_UTF8[2]) {
        parser.encoding = YAML_UTF8_ENCODING
        parser.raw_buffer_pos += 3
        parser.offset += 3
    } else {
        parser.encoding = YAML_UTF8_ENCODING
    }
    return true
}

// Update the raw buffer.
function yaml_parser_update_raw_buffer(mutable parser: &Yaml_parser_t) -> boolean {
    let mutable size_read = 0
    if (parser.raw_buffer_pos == 0) and (parser.raw_buffer.length() == parser.raw_buffer.capacity()) {
        return true
    }
    if parser.eof {
        return true
    }
    if (parser.raw_buffer_pos > 0) and (parser.raw_buffer_pos < parser.raw_buffer.length()) {
        parser.raw_buffer.copy_from(parser.raw_buffer[parser.raw_buffer_pos..])
    }
    parser.raw_buffer = parser.raw_buffer[..<parser.raw_buffer.length() - parser.raw_buffer_pos]
    parser.raw_buffer_pos = 0
    let (_tmp, err) = parser.read_handler(parser, parser.raw_buffer[parser.raw_buffer.length()..<parser.raw_buffer.capacity()])
    size_read = _tmp
    parser.raw_buffer = parser.raw_buffer[..<parser.raw_buffer.length() + size_read]
    if err == io::eof {
        parser.eof = true
    } else if err != nil {
        return yaml_parser_set_reader_error(parser, "input error: " + err.error(), parser.offset, -1)
    }
    return true
}

// Ensure that the buffer contains at least `length` characters.
// Return true on success, false on failure.
//
// The length is supposed to be significantly less that the buffer size.
function yaml_parser_update_buffer(mutable parser: &Yaml_parser_t, length: integer) -> boolean {
    if parser.read_handler == nil {
        panic("read handler must be set")
    }
    if parser.eof and (parser.raw_buffer_pos == parser.raw_buffer.length()) {
    }
    if parser.unread >= length {
        return true
    }
    if parser.encoding == YAML_ANY_ENCODING {
        if not yaml_parser_determine_encoding(parser) {
            return false
        }
    }
    let mutable buffer_len = parser.buffer.length()
    if (parser.buffer_pos > 0) and (parser.buffer_pos < buffer_len) {
        parser.buffer.copy_from(parser.buffer[parser.buffer_pos..])
        buffer_len -= parser.buffer_pos
        parser.buffer_pos = 0
    } else if parser.buffer_pos == buffer_len {
        buffer_len = 0
        parser.buffer_pos = 0
    }
    parser.buffer = parser.buffer[..<parser.buffer.capacity()]
    let mutable first = true
    while parser.unread < length {
        if not first or (parser.raw_buffer_pos == parser.raw_buffer.length()) {
            if not yaml_parser_update_raw_buffer(parser) {
                parser.buffer = parser.buffer[..<buffer_len]
                return false
            }
        }
        first = false
        label 'inner:
        while parser.raw_buffer_pos != parser.raw_buffer.length() {
            let mutable value: character = 0
            let mutable width_1: integer = 0
            let raw_unread = parser.raw_buffer.length() - parser.raw_buffer_pos
            when parser.encoding is {
                YAML_UTF8_ENCODING => {
                    let mutable octet = parser.raw_buffer[parser.raw_buffer_pos]
                    when {
                        ((octet & 0x80) == 0x00) => {
                            width_1 = 1
                        }
                        ((octet & 0xE0) == 0xC0) => {
                            width_1 = 2
                        }
                        ((octet & 0xF0) == 0xE0) => {
                            width_1 = 3
                        }
                        ((octet & 0xF8) == 0xF0) => {
                            width_1 = 4
                        }
                        _ => {
                            return yaml_parser_set_reader_error(parser, "invalid leading UTF-8 octet", parser.offset, (octet as integer))
                        }
                    }
                    if width_1 > raw_unread {
                        if parser.eof {
                            return yaml_parser_set_reader_error(parser, "incomplete UTF-8 octet sequence", parser.offset, -1)
                        }
                        break 'inner
                    }
                    when {
                        ((octet & 0x80) == 0x00) => {
                            value = ((octet & 0x7F) as character)
                        }
                        ((octet & 0xE0) == 0xC0) => {
                            value = ((octet & 0x1F) as character)
                        }
                        ((octet & 0xF0) == 0xE0) => {
                            value = ((octet & 0x0F) as character)
                        }
                        ((octet & 0xF8) == 0xF0) => {
                            value = ((octet & 0x07) as character)
                        }
                        _ => {
                            value = 0
                        }
                    }
                    {
                        let mutable k = 1
                        while k < width_1 {
                            octet = parser.raw_buffer[parser.raw_buffer_pos + k]
                            if (octet & 0xC0) != 0x80 {
                                return yaml_parser_set_reader_error(parser, "invalid trailing UTF-8 octet", parser.offset + k, (octet as integer))
                            }
                            value = (value << 6) + ((octet & 0x3F) as character)
                            k += 1
                        }
                    }
                    when {
                        (width_1 == 1) => {
                        }
                        ((width_1 == 2) and (value >= 0x80)) => {
                        }
                        ((width_1 == 3) and (value >= 0x800)) => {
                        }
                        ((width_1 == 4) and (value >= 0x10000)) => {
                        }
                        _ => {
                            return yaml_parser_set_reader_error(parser, "invalid length of a UTF-8 sequence", parser.offset, -1)
                        }
                    }
                    if ((value >= 0xD800) and (value <= 0xDFFF)) or (value > 0x10FFFF) {
                        return yaml_parser_set_reader_error(parser, "invalid Unicode character", parser.offset, (value as integer))
                    }
                }
                YAML_UTF16_LE_ENCODING | YAML_UTF16_BE_ENCODING => {
                    let mutable low: integer = 0
                    let mutable high: integer = 0
                    if parser.encoding == YAML_UTF16_LE_ENCODING {
                        (low, high) = (0, 1)
                    } else {
                        (low, high) = (1, 0)
                    }
                    if raw_unread < 2 {
                        if parser.eof {
                            return yaml_parser_set_reader_error(parser, "incomplete UTF-16 character", parser.offset, -1)
                        }
                        break 'inner
                    }
                    value = (parser.raw_buffer[parser.raw_buffer_pos + low] as character) + ((parser.raw_buffer[parser.raw_buffer_pos + high] as character) << 8)
                    if (value & 0xFC00) == 0xDC00 {
                        return yaml_parser_set_reader_error(parser, "unexpected low surrogate area", parser.offset, (value as integer))
                    }
                    if (value & 0xFC00) == 0xD800 {
                        width_1 = 4
                        if raw_unread < 4 {
                            if parser.eof {
                                return yaml_parser_set_reader_error(parser, "incomplete UTF-16 surrogate pair", parser.offset, -1)
                            }
                            break 'inner
                        }
                        let value2 = (parser.raw_buffer[parser.raw_buffer_pos + low + 2] as character) + ((parser.raw_buffer[parser.raw_buffer_pos + high + 2] as character) << 8)
                        if (value2 & 0xFC00) != 0xDC00 {
                            return yaml_parser_set_reader_error(parser, "expected low surrogate area", parser.offset + 2, (value2 as integer))
                        }
                        value = 0x10000 + ((value & 0x3FF) << 10) + (value2 & 0x3FF)
                    } else {
                        width_1 = 2
                    }
                }
                _ => {
                    panic("impossible")
                }
            }
            when {
                (value == 0x09) => {
                }
                (value == 0x0A) => {
                }
                (value == 0x0D) => {
                }
                ((value >= 0x20) and (value <= 0x7E)) => {
                }
                (value == 0x85) => {
                }
                ((value >= 0xA0) and (value <= 0xD7FF)) => {
                }
                ((value >= 0xE000) and (value <= 0xFFFD)) => {
                }
                ((value >= 0x10000) and (value <= 0x10FFFF)) => {
                }
                _ => {
                    return yaml_parser_set_reader_error(parser, "control characters are not allowed", parser.offset, (value as integer))
                }
            }
            parser.raw_buffer_pos += width_1
            parser.offset += width_1
            if value <= 0x7F {
                parser.buffer[buffer_len + 0] = (value as byte)
                buffer_len += 1
            } else if value <= 0x7FF {
                parser.buffer[buffer_len + 0] = ((0xC0 + (value >> 6)) as byte)
                parser.buffer[buffer_len + 1] = ((0x80 + (value & 0x3F)) as byte)
                buffer_len += 2
            } else if value <= 0xFFFF {
                parser.buffer[buffer_len + 0] = ((0xE0 + (value >> 12)) as byte)
                parser.buffer[buffer_len + 1] = ((0x80 + ((value >> 6) & 0x3F)) as byte)
                parser.buffer[buffer_len + 2] = ((0x80 + (value & 0x3F)) as byte)
                buffer_len += 3
            } else {
                parser.buffer[buffer_len + 0] = ((0xF0 + (value >> 18)) as byte)
                parser.buffer[buffer_len + 1] = ((0x80 + ((value >> 12) & 0x3F)) as byte)
                parser.buffer[buffer_len + 2] = ((0x80 + ((value >> 6) & 0x3F)) as byte)
                parser.buffer[buffer_len + 3] = ((0x80 + (value & 0x3F)) as byte)
                buffer_len += 4
            }
            parser.unread += 1
        }
        if parser.eof {
            parser.buffer[buffer_len] = 0
            buffer_len += 1
            parser.unread += 1
            break
        }
    }
    while buffer_len < length {
        parser.buffer[buffer_len] = 0
        buffer_len += 1
    }
    parser.buffer = parser.buffer[..<buffer_len]
    return true
}
