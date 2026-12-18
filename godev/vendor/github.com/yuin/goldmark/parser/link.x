module parser

import fmt
import strings
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let link_label_state_key = new_context_key()

struct LinkLabelState {
    export ast::BaseInline,
    export segment: text::Segment `json:"Segment" xml:"Segment,xdefault"`,
    export is_image: boolean `json:"IsImage" xml:"IsImage,xdefault"`,
    export prev: &LinkLabelState `json:"Prev" xml:"Prev,xdefault"`,
    export next: &LinkLabelState `json:"Next" xml:"Next,xdefault"`,
    export first: &LinkLabelState `json:"First" xml:"First,xdefault"`,
    export last: &LinkLabelState `json:"Last" xml:"Last,xdefault"`,
}

function new_link_label_state(segment: text::Segment, is_image: boolean) -> &LinkLabelState {
    return &LinkLabelState { segment: segment, is_image: is_image }
}

export function (s: &LinkLabelState).text(source: [byte]) -> [byte] {
    return s.segment.value(source)
}

export function (s: &LinkLabelState).dump(source: [byte], level: integer) {
    fmt::printf("%slinkLabelState: \"%s\"\n", strings::repeat("    ", level), s.text(source))
}

let kind_link_label_state = ast::new_node_kind("LinkLabelState")

export function (s: &LinkLabelState).kind() -> ast::NodeKind {
    return kind_link_label_state
}

function link_label_state_length(v: &LinkLabelState) -> integer {
    if (v == nil) or (v.last == nil) or (v.first == nil) {
        return 0
    }
    return v.last.segment.stop - v.first.segment.start
}

function push_link_label_state(pc: Context, mutable v: &LinkLabelState) {
    let tlist = pc.get(link_label_state_key)
    let mutable list: &LinkLabelState = nil
    if tlist == nil {
        list = v
        v.first = v
        v.last = v
        pc.set(link_label_state_key, list)
    } else {
        list = assert_as<&LinkLabelState>(tlist)
        let mutable l = list.last
        list.last = v
        l.next = v
        v.prev = l
    }
}

function remove_link_label_state(pc: Context, mutable d: &LinkLabelState) {
    let tlist = pc.get(link_label_state_key)
    let mutable list: &LinkLabelState = nil
    if tlist == nil {
        return
    }
    list = assert_as<&LinkLabelState>(tlist)
    if d.prev == nil {
        list = d.next
        if list != nil {
            list.first = d
            list.last = d.last
            list.prev = nil
            pc.set(link_label_state_key, list)
        } else {
            pc.set(link_label_state_key, nil)
        }
    } else {
        d.prev.next = d.next
        if d.next != nil {
            d.next.prev = d.prev
        }
    }
    if (list != nil) and (d.next == nil) {
        list.last = d.prev
    }
    d.next = nil
    d.prev = nil
    d.first = nil
    d.last = nil
}

struct LinkParser {
}

let default_link_parser = &LinkParser {}

// NewLinkParser return a new InlineParser that parses links.
export function new_link_parser() -> InlineParser {
    return default_link_parser
}

export function (s: &LinkParser).trigger() -> [byte] {
    return ([byte]) { '!', '[', ']' }
}

let link_bottom = new_context_key()

export function (s: &LinkParser).parse(parent: ast::Node, block: text::Reader, pc: Context) -> ast::Node {
    let (line, segment) = block.peek_line()
    if line[0] == '!' {
        if (line.length() > 1) and (line[1] == '[') {
            block.advance(1)
            pc.set(link_bottom, pc.last_delimiter())
            return process_link_label_open(block, segment.start + 1, true, pc)
        }
        return nil
    }
    if line[0] == '[' {
        pc.set(link_bottom, pc.last_delimiter())
        return process_link_label_open(block, segment.start, false, pc)
    }
    let tlist = pc.get(link_label_state_key)
    if tlist == nil {
        return nil
    }
    let last = assert_as<&LinkLabelState>(tlist).last
    if last == nil {
        return nil
    }
    block.advance(1)
    remove_link_label_state(pc, last)
    if link_label_state_length(assert_as<&LinkLabelState>(tlist)) > 998 {
        ast::merge_or_replace_text_segment(last.parent(), last, last.segment)
        return nil
    }
    if not last.is_image and s.contains_link(last) {
        ast::merge_or_replace_text_segment(last.parent(), last, last.segment)
        return nil
    }
    let c = block.peek()
    let (l, pos) = block.position()
    let mutable link: &ast::Link = nil
    let mutable has_value: boolean = false
    if c == '(' {
        link = s.parse_link(parent, last, block, pc)
    } else if c == '[' {
        (link, has_value) = s.parse_reference_link(parent, last, block, pc)
        if (link == nil) and has_value {
            ast::merge_or_replace_text_segment(last.parent(), last, last.segment)
            return nil
        }
    }
    if link == nil {
        block.set_position(l, pos)
        let ssegment = text::new_segment(last.segment.stop, segment.start)
        let maybe_reference = block.value(ssegment)
        if maybe_reference.length() > 999 {
            ast::merge_or_replace_text_segment(last.parent(), last, last.segment)
            return nil
        }
        let (ref, ok) = pc.reference(util::to_link_reference(maybe_reference))
        if not ok {
            ast::merge_or_replace_text_segment(last.parent(), last, last.segment)
            return nil
        }
        link = ast::new_link()
        s.process_link_label(parent, link, last, pc)
        link.title = ref.title()
        link.destination = ref.destination()
    }
    if last.is_image {
        last.parent().remove_child(last.parent(), last)
        return ast::new_image(link)
    }
    last.parent().remove_child(last.parent(), last)
    return link
}

function (s: &LinkParser).contains_link(n: ast::Node) -> boolean {
    if n == nil {
        return false
    }
    {
        let mutable c = n
        while c != nil {
            {
                let (_, ok) = try_as<&ast::Link>(c)
                if ok {
                    return true
                }
            }
            if s.contains_link(c.first_child()) {
                return true
            }
            c = c.next_sibling()
        }
    }
    return false
}

function process_link_label_open(block: text::Reader, pos: integer, is_image: boolean, pc: Context) -> &LinkLabelState {
    let mutable start = pos
    if is_image {
        start -= 1
    }
    let state = new_link_label_state(text::new_segment(start, pos + 1), is_image)
    push_link_label_state(pc, state)
    block.advance(1)
    return state
}

function (s: &LinkParser).process_link_label(parent: ast::Node, link: &ast::Link, last: &LinkLabelState, pc: Context) {
    let mutable bottom: ast::Node = nil
    {
        let v = pc.get(link_bottom)
        if v != nil {
            bottom = assert_as<ast::Node>(v)
        }
    }
    pc.set(link_bottom, nil)
    process_delimiters(bottom, pc)
    {
        let mutable c = last.next_sibling()
        while c != nil {
            let next = c.next_sibling()
            parent.remove_child(parent, c)
            link.append_child(link, c)
            c = next
        }
    }
}

let link_find_closure_options: text::FindClosureOptions = text::FindClosureOptions { nesting: false, newline: true, advance: true }

function (s: &LinkParser).parse_reference_link(parent: ast::Node, last: &LinkLabelState, block: text::Reader, pc: Context) -> (&ast::Link, boolean) {
    let (_, orgpos) = block.position()
    block.advance(1)
    let (segments, found) = block.find_closure('[', ']', link_find_closure_options)
    if not found {
        return (nil, false)
    }
    let mutable maybe_reference: [byte] = nil
    if segments.len() == 1 {
        maybe_reference = block.value(segments.at(0))
    } else {
        maybe_reference = ([byte])::with_length(0)
        {
            let mutable i = 0
            while i < segments.len() {
                let s_1 = segments.at(i)
                maybe_reference = maybe_reference.extend(block.value(s_1))
                i += 1
            }
        }
    }
    if util::is_blank(maybe_reference) {
        let s_2 = text::new_segment(last.segment.stop, orgpos.start - 1)
        maybe_reference = block.value(s_2)
    }
    if maybe_reference.length() > 999 {
        return (nil, true)
    }
    let (ref, ok) = pc.reference(util::to_link_reference(maybe_reference))
    if not ok {
        return (nil, true)
    }
    let mutable link = ast::new_link()
    s.process_link_label(parent, link, last, pc)
    link.title = ref.title()
    link.destination = ref.destination()
    return (link, true)
}

function (s: &LinkParser).parse_link(parent: ast::Node, last: &LinkLabelState, block: text::Reader, pc: Context) -> &ast::Link {
    block.advance(1)
    block.skip_spaces()
    let mutable title: [byte] = nil
    let mutable destination: [byte] = nil
    let mutable ok: boolean = false
    if block.peek() == ')' {
        block.advance(1)
    } else {
        (destination, ok) = parse_link_destination(block)
        if not ok {
            return nil
        }
        block.skip_spaces()
        if block.peek() == ')' {
            block.advance(1)
        } else {
            (title, ok) = parse_link_title(block)
            if not ok {
                return nil
            }
            block.skip_spaces()
            if block.peek() == ')' {
                block.advance(1)
            } else {
                return nil
            }
        }
    }
    let mutable link = ast::new_link()
    s.process_link_label(parent, link, last, pc)
    link.destination = destination
    link.title = title
    return link
}

function parse_link_destination(block: text::Reader) -> ([byte], boolean) {
    block.skip_spaces()
    let (line, _) = block.peek_line()
    if block.peek() == '<' {
        let mutable i = 1
        while i < line.length() {
            let c = line[i]
            if (c == '\\') and (i < (line.length() - 1)) and util::is_punct(line[i + 1]) {
                i += 2
                continue
            } else if c == '>' {
                block.advance(i + 1)
                return (line[1..<i], true)
            }
            i += 1
        }
        return (nil, false)
    }
    let mutable opened = 0
    let mutable i_1 = 0
    while i_1 < line.length() {
        let c_1 = line[i_1]
        if (c_1 == '\\') and (i_1 < (line.length() - 1)) and util::is_punct(line[i_1 + 1]) {
            i_1 += 2
            continue
        } else if c_1 == '(' {
            opened += 1
        } else if c_1 == ')' {
            opened -= 1
            if opened < 0 {
                break
            }
        } else if util::is_space(c_1) {
            break
        }
        i_1 += 1
    }
    block.advance(i_1)
    return (line[..<i_1], line[..<i_1].length() != 0)
}

function parse_link_title(block: text::Reader) -> ([byte], boolean) {
    block.skip_spaces()
    let opener = block.peek()
    if (opener != '"') and (opener != '\'') and (opener != '(') {
        return (nil, false)
    }
    let mutable closer = opener
    if opener == '(' {
        closer = ')'
    }
    block.advance(1)
    let (segments, found) = block.find_closure(opener, closer, link_find_closure_options)
    if found {
        if segments.len() == 1 {
            return (block.value(segments.at(0)), true)
        }
        let mutable title: [byte] = nil
        {
            let mutable i = 0
            while i < segments.len() {
                let s = segments.at(i)
                title = title.extend(block.value(s))
                i += 1
            }
        }
        return (title, true)
    }
    return (nil, false)
}

export function (mutable s: &LinkParser).close_block(parent: ast::Node, block: text::Reader, pc: Context) {
    pc.set(link_bottom, nil)
    let tlist = pc.get(link_label_state_key)
    if tlist == nil {
        return
    }
    {
        let mutable s_1 = assert_as<&LinkLabelState>(tlist)
        while s_1 != nil {
            let next = s_1.next
            remove_link_label_state(pc, s_1)
            s_1.parent().replace_child(s_1.parent(), s_1, ast::new_text_segment(s_1.segment))
            s_1 = next
        }
    }
}
