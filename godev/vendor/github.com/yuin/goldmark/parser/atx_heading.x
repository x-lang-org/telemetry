module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

// A HeadingConfig struct is a data structure that holds configuration of the renderers related to headings.
export struct HeadingConfig {
    export auto_heading_id: boolean `json:"AutoHeadingID" xml:"AutoHeadingID,xdefault"`,
    export attribute: boolean `json:"Attribute" xml:"Attribute,xdefault"`,
}

// SetOption implements SetOptioner.
export function (mutable b: &HeadingConfig).set_option(name: OptionName, value: any) {
    when name is {
        OPT_AUTO_HEADING_ID => {
            b.auto_heading_id = true
        }
        OPT_ATTRIBUTE => {
            b.attribute = true
        }
    }
}

// A HeadingOption interface sets options for heading parsers.
export interface HeadingOption extends Option {
    function set_heading_option(&HeadingConfig)
}

// AutoHeadingID is an option name that enables auto IDs for headings.
const OPT_AUTO_HEADING_ID: OptionName = "AutoHeadingID"

struct WithAutoHeadingID {
}

export function (o: &WithAutoHeadingID).set_parser_option(mutable c: &Config) {
    c.options[OPT_AUTO_HEADING_ID] = true
}

export function (o: &WithAutoHeadingID).set_heading_option(mutable p: &HeadingConfig) {
    p.auto_heading_id = true
}

// WithAutoHeadingID is a functional option that enables custom heading ids and
// auto generated heading ids.
export function with_auto_heading_id() -> HeadingOption {
    return &WithAutoHeadingID {}
}

struct WithHeadingAttribute {
    export Option,
}

export function (o: &WithHeadingAttribute).set_heading_option(mutable p: &HeadingConfig) {
    p.attribute = true
}

// WithHeadingAttribute is a functional option that enables custom heading attributes.
export function with_heading_attribute() -> HeadingOption {
    return &WithHeadingAttribute { Option: with_attribute() }
}

struct AtxHeadingParser {
    export HeadingConfig,
}

// NewATXHeadingParser return a new BlockParser that can parse ATX headings.
export function new_atx_heading_parser(opts: [HeadingOption]...) -> BlockParser {
    let p = &AtxHeadingParser {}
    for o in opts {
        o.set_heading_option(&p.HeadingConfig)
    }
    return p
}

export function (b: &AtxHeadingParser).trigger() -> [byte] {
    return ([byte]) { '#' }
}

export function (b: &AtxHeadingParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let (line, segment) = reader.peek_line()
    let pos = pc.block_offset()
    if pos < 0 {
        return (nil, NO_CHILDREN)
    }
    let mutable i = pos
    while (i < line.length()) and (line[i] == '#') {
        i += 1
    }
    let level = i - pos
    if (i == pos) or (level > 6) {
        return (nil, NO_CHILDREN)
    }
    if i == line.length() {
        return (ast::new_heading(level), NO_CHILDREN)
    }
    let l = util::trim_left_space_length(line[i..])
    if l == 0 {
        return (nil, NO_CHILDREN)
    }
    let mutable start = i + l
    if start >= line.length() {
        start = line.length() - 1
    }
    let origstart = start
    let mutable stop = line.length() - util::trim_right_space_length(line)
    let node = ast::new_heading(level)
    let mutable parsed = false
    if b.attribute {
        start -= 1
        let mutable closure_close = -1
        let mutable closure_open = -1
        {
            let mutable j = start
            while j < stop {
                let c = line[j]
                if util::is_escaped_punctuation(line, j) {
                    j += 2
                } else if util::is_space(c) and (j < (stop - 1)) and (line[j + 1] == '#') {
                    closure_open = j + 1
                    let mutable k = j + 1
                    while (k < stop) and (line[k] == '#') {
                        k += 1
                    }
                    closure_close = k
                    break
                } else {
                    j += 1
                }
            }
        }
        if closure_close > 0 {
            reader.advance(closure_close)
            let (attrs, ok) = parse_attributes(reader)
            let (rest, _) = reader.peek_line()
            parsed = ok and util::is_blank(rest)
            if parsed {
                for attr in attrs {
                    node.set_attribute(attr.name, attr.value)
                }
                node.lines().append(text::new_segment((segment.start + start + 1) - segment.padding, (segment.start + closure_open) - segment.padding))
            }
        }
    }
    if not parsed {
        start = origstart
        let mutable stop_1 = line.length() - util::trim_right_space_length(line)
        if stop_1 <= start {
            stop_1 = start
        } else {
            i = stop_1 - 1
            while (line[i] == '#') and (i >= start) {
                i -= 1
            }
            if (i != (stop_1 - 1)) and not util::is_space(line[i]) {
                i = stop_1 - 1
            }
            i += 1
            stop_1 = i
        }
        if util::trim_right(line[start..<stop_1], ([byte]) { '#' }).length() != 0 {
            node.lines().append(text::new_segment((segment.start + start) - segment.padding, (segment.start + stop_1) - segment.padding))
        }
    }
    return (node, NO_CHILDREN)
}

export function (b: &AtxHeadingParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    return CLOSE
}

export function (b: &AtxHeadingParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
    if b.attribute {
        let (_, ok) = node.attribute_string("id")
        if not ok {
            parse_last_line_attributes(node, reader, pc)
        }
    }
    if b.auto_heading_id {
        let (id, ok_1) = node.attribute_string("id")
        if not ok_1 {
            generate_auto_heading_id(assert_as<&ast::Heading>(node), reader, pc)
        } else {
            pc.i_ds().put(assert_as<[byte]>(id))
        }
    }
}

export function (b: &AtxHeadingParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &AtxHeadingParser).can_accept_indented_line() -> boolean {
    return false
}

function generate_auto_heading_id(node: &ast::Heading, reader: text::Reader, pc: Context) {
    let mutable line: [byte] = nil
    let last_index = node.lines().len() - 1
    if last_index > -1 {
        let last_line = node.lines().at(last_index)
        line = last_line.value(reader.source())
    }
    let heading_id = pc.i_ds().generate(line, ast::kind_heading)
    node.set_attribute(attr_name_id, heading_id)
}

function parse_last_line_attributes(node: ast::Node, reader: text::Reader, pc: Context) {
    let last_index = node.lines().len() - 1
    if last_index < 0 {
        return
    }
    let mutable last_line = node.lines().at(last_index)
    let line = last_line.value(reader.source())
    let lr = text::new_reader(line)
    let mutable attrs: Attributes = nil
    let mutable ok: boolean = false
    let mutable start: text::Segment = text::Segment {}
    let mutable sl: integer = 0
    let mutable end: text::Segment = text::Segment {}
    loop {
        let c = lr.peek()
        if c == text::EOF {
            break
        }
        if c == '\\' {
            lr.advance(1)
            if lr.peek() == '{' {
                lr.advance(1)
            }
            continue
        }
        if c == '{' {
            (sl, start) = lr.position()
            (attrs, ok) = parse_attributes(lr)
            (_, end) = lr.position()
            lr.set_position(sl, start)
        }
        lr.advance(1)
    }
    if ok and util::is_blank(line[end.start..]) {
        for attr in attrs {
            node.set_attribute(attr.name, attr.value)
        }
        last_line.stop = last_line.start + start.start
        node.lines().set(last_index, last_line)
    }
}
