module parser

import bytes
import io
import strconv
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let attr_name_id = ("id" as [byte])

let attr_name_class = ("class" as [byte])

// An Attribute is an attribute of the markdown elements
export struct Attribute {
    export name: [byte] `json:"Name" xml:"Name,xdefault"`,
    export value: any `json:"Value" xml:"Value,xdefault"`,
}

// An Attributes is a collection of attributes.
export type Attributes = [Attribute]

// Find returns a (value, true) if an attribute correspond with given name is found, otherwise (nil, false).
export function (as_: Attributes).find(name: [byte]) -> (any, boolean) {
    for a in as_ {
        if bytes::equal(a.name, name) {
            return (a.value, true)
        }
    }
    return (nil, false)
}

function (mutable as_: Attributes).find_update(name: [byte], cb: (v: any) -> any) -> boolean {
    for (i, a) in as_ {
        if bytes::equal(a.name, name) {
            as_[i].value = cb(a.value)
            return true
        }
    }
    return false
}

// ParseAttributes parses attributes into a map.
// ParseAttributes returns a parsed attributes and true if could parse
// attributes, otherwise nil and false.
export function parse_attributes(reader: text::Reader) -> (Attributes, boolean) {
    let (saved_line, saved_position) = reader.position()
    reader.skip_spaces()
    if reader.peek() != '{' {
        reader.set_position(saved_line, saved_position)
        return (nil, false)
    }
    reader.advance(1)
    let mutable attrs = Attributes::with_length(0)
    loop {
        if reader.peek() == '}' {
            reader.advance(1)
            return (attrs, true)
        }
        let (attr, ok) = parse_attribute(reader)
        if not ok {
            reader.set_position(saved_line, saved_position)
            return (nil, false)
        }
        if bytes::equal(attr.name, attr_name_class) {
            if not attrs.find_update(attr_name_class, function(v: any) -> any {
                let mutable ret = ([byte])::with_capacity(assert_as<[byte]>(v).length() + 1 + assert_as<[byte]>(attr.value).length())
                ret = ret.extend(assert_as<[byte]>(v))
                return ret.appending(' ').extend(assert_as<[byte]>(attr.value))
            }) {
                attrs = attrs.appending(attr)
            }
        } else {
            attrs = attrs.appending(attr)
        }
        reader.skip_spaces()
        if reader.peek() == ',' {
            reader.advance(1)
            reader.skip_spaces()
        }
    }
}

function parse_attribute(reader: text::Reader) -> (Attribute, boolean) {
    reader.skip_spaces()
    let mutable c = reader.peek()
    if (c == '#') or (c == '.') {
        reader.advance(1)
        let (line, _) = reader.peek_line()
        let mutable i = 0
        while (i < line.length()) and not util::is_space(line[i]) and (not util::is_punct(line[i]) or (line[i] == '_') or (line[i] == '-') or (line[i] == ':') or (line[i] == '.')) {
            i += 1
        }
        let mutable name = attr_name_class
        if c == '#' {
            name = attr_name_id
        }
        reader.advance(i)
        return (Attribute { name: name, value: line[0..<i] }, true)
    }
    let (line_1, _) = reader.peek_line()
    if line_1.length() == 0 {
        return (Attribute {}, false)
    }
    c = line_1[0]
    if not (((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z')) or (c == '_') or (c == ':')) {
        return (Attribute {}, false)
    }
    let mutable i_1 = 0
    while i_1 < line_1.length() {
        c = line_1[i_1]
        if not (((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z')) or ((c >= '0') and (c <= '9')) or (c == '_') or (c == ':') or (c == '.') or (c == '-')) {
            break
        }
        i_1 += 1
    }
    let mutable name_1 = line_1[..<i_1]
    reader.advance(i_1)
    reader.skip_spaces()
    c = reader.peek()
    if c != '=' {
        return (Attribute {}, false)
    }
    reader.advance(1)
    reader.skip_spaces()
    let (value, mutable ok) = parse_attribute_value(reader)
    if not ok {
        return (Attribute {}, false)
    }
    if bytes::equal(name_1, attr_name_class) {
        {
            (_, ok) = assert_as<[byte]>(value)
            if not ok {
                return (Attribute {}, false)
            }
        }
    }
    return (Attribute { name: name_1, value: value }, true)
}

function parse_attribute_value(reader: text::Reader) -> (any, boolean) {
    reader.skip_spaces()
    let c = reader.peek()
    let mutable value: any = nil
    let mutable ok = false
    when c is {
        text::EOF => {
            return (Attribute {}, false)
        }
        '{' => {
            (value, ok) = parse_attributes(reader)
        }
        '[' => {
            (value, ok) = parse_attribute_array(reader)
        }
        '"' => {
            (value, ok) = parse_attribute_string(reader)
        }
        _ => {
            if (c == '-') or (c == '+') or util::is_numeric(c) {
                (value, ok) = parse_attribute_number(reader)
            } else {
                (value, ok) = parse_attribute_others(reader)
            }
        }
    }
    if not ok {
        return (nil, false)
    }
    return (value, true)
}

function parse_attribute_array(reader: text::Reader) -> ([any], boolean) {
    reader.advance(1)
    let mutable ret = ([any])::with_length(0)
    {
        let mutable i = 0
        loop {
            let c = reader.peek()
            let mutable comma = false
            if (i != 0) and (c == ',') {
                reader.advance(1)
                comma = true
            }
            if c == ']' {
                if not comma {
                    reader.advance(1)
                    return (ret, true)
                }
                return (nil, false)
            }
            reader.skip_spaces()
            let (value, ok) = parse_attribute_value(reader)
            if not ok {
                return (nil, false)
            }
            ret = ret.appending(value)
            reader.skip_spaces()
            i += 1
        }
    }
}

function parse_attribute_string(reader: text::Reader) -> ([byte], boolean) {
    reader.advance(1)
    let (line, _) = reader.peek_line()
    let mutable i = 0
    let l = line.length()
    let buf: bytes::Buffer = bytes::Buffer {}
    while i < l {
        let c = line[i]
        if (c == '\\') and (i != (l - 1)) {
            let n = line[i + 1]
            when n is {
                '"' | '/' | '\\' => {
                    buf.write_byte(n)
                    i += 2
                }
                'b' => {
                    buf.write_string("\b")
                    i += 2
                }
                'f' => {
                    buf.write_string("\f")
                    i += 2
                }
                'n' => {
                    buf.write_string("\n")
                    i += 2
                }
                'r' => {
                    buf.write_string("\r")
                    i += 2
                }
                't' => {
                    buf.write_string("\t")
                    i += 2
                }
                _ => {
                    buf.write_byte('\\')
                    i += 1
                }
            }
            continue
        }
        if c == '"' {
            reader.advance(i + 1)
            return (buf.bytes(), true)
        }
        buf.write_byte(c)
        i += 1
    }
    return (nil, false)
}

function scan_attribute_decimal(reader: text::Reader, w: io::ByteWriter) {
    loop {
        let c = reader.peek()
        if util::is_numeric(c) {
            w.write_byte(c)
        } else {
            return
        }
        reader.advance(1)
    }
}

function parse_attribute_number(reader: text::Reader) -> (float, boolean) {
    let mutable sign = 1
    let mutable c = reader.peek()
    if c == '-' {
        sign = -1
        reader.advance(1)
    } else if c == '+' {
        reader.advance(1)
    }
    let buf: bytes::Buffer = bytes::Buffer {}
    if not util::is_numeric(reader.peek()) {
        return (0, false)
    }
    scan_attribute_decimal(reader, &buf)
    if buf.len() == 0 {
        return (0, false)
    }
    c = reader.peek()
    if c == '.' {
        buf.write_byte(c)
        reader.advance(1)
        scan_attribute_decimal(reader, &buf)
    }
    c = reader.peek()
    if (c == 'e') or (c == 'E') {
        buf.write_byte(c)
        reader.advance(1)
        c = reader.peek()
        if (c == '-') or (c == '+') {
            buf.write_byte(c)
            reader.advance(1)
        }
        scan_attribute_decimal(reader, &buf)
    }
    let (f, err) = strconv::parse_float(buf.string(), 10)
    if err != nil {
        return (0, false)
    }
    return ((sign as float) * f, true)
}

let bytes_true = ("true" as [byte])

let bytes_false = ("false" as [byte])

let bytes_null = ("null" as [byte])

function parse_attribute_others(reader: text::Reader) -> (any, boolean) {
    let (line, _) = reader.peek_line()
    let c = line[0]
    if not (((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z')) or (c == '_') or (c == ':')) {
        return (nil, false)
    }
    let mutable i = 0
    while i < line.length() {
        let c_1 = line[i]
        if not (((c_1 >= 'a') and (c_1 <= 'z')) or ((c_1 >= 'A') and (c_1 <= 'Z')) or ((c_1 >= '0') and (c_1 <= '9')) or (c_1 == '_') or (c_1 == ':') or (c_1 == '.') or (c_1 == '-')) {
            break
        }
        i += 1
    }
    let value = line[..<i]
    reader.advance(i)
    if bytes::equal(value, bytes_true) {
        return (true, true)
    }
    if bytes::equal(value, bytes_false) {
        return (false, true)
    }
    if bytes::equal(value, bytes_null) {
        return (nil, true)
    }
    return (value, true)
}
