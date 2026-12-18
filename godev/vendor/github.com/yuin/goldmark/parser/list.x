module parser

import strconv
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

type ListItemType = integer

const NOT_LIST: ListItemType = 0
const BULLET_LIST: ListItemType = 1
const ORDERED_LIST: ListItemType = 2

let skip_list_parser_key = new_context_key()

let empty_list_item_with_blank_lines = new_context_key()

let list_item_flag_value: any = true

// Same as
// `^(([ ]*)([\-\*\+]))(\s+.*)?\n?$`.FindSubmatchIndex or
// `^(([ ]*)(\d{1,9}[\.\)]))(\s+.*)?\n?$`.FindSubmatchIndex
function parse_list_item(line: [byte]) -> ([integer; 6], ListItemType) {
    let mutable i = 0
    let l = line.length()
    let mutable ret = ([integer; 6])::zero()
    while (i < l) and (line[i] == ' ') {
        let c = line[i]
        if c == '\t' {
            return (ret, NOT_LIST)
        }
        i += 1
    }
    if i > 3 {
        return (ret, NOT_LIST)
    }
    ret[0] = 0
    ret[1] = i
    ret[2] = i
    let mutable typ: ListItemType = 0
    if (i < l) and ((line[i] == '-') or (line[i] == '*') or (line[i] == '+')) {
        i += 1
        ret[3] = i
        typ = BULLET_LIST
    } else if i < l {
        while (i < l) and util::is_numeric(line[i]) {
            i += 1
        }
        ret[3] = i
        if (ret[3] == ret[2]) or ((ret[3] - ret[2]) > 9) {
            return (ret, NOT_LIST)
        }
        if (i < l) and ((line[i] == '.') or (line[i] == ')')) {
            i += 1
            ret[3] = i
        } else {
            return (ret, NOT_LIST)
        }
        typ = ORDERED_LIST
    } else {
        return (ret, NOT_LIST)
    }
    if (i < l) and (line[i] != '\n') {
        let (w, _) = util::indent_width(line[i..], 0)
        if w == 0 {
            return (ret, NOT_LIST)
        }
    }
    if i >= l {
        ret[4] = -1
        ret[5] = -1
        return (ret, typ)
    }
    ret[4] = i
    ret[5] = line.length()
    if (line[ret[5] - 1] == '\n') and (line[i] != '\n') {
        ret[5] -= 1
    }
    return (ret, typ)
}

function matches_list_item(source: [byte], strict: boolean) -> ([integer; 6], ListItemType) {
    let (m, typ) = parse_list_item(source)
    if (typ != NOT_LIST) and (not strict or (strict and (m[1] < 4))) {
        return (m, typ)
    }
    return (m, NOT_LIST)
}

function calc_list_offset(source: [byte], match: [integer; 6]) -> integer {
    let mutable offset = 0
    if (match[4] < 0) or util::is_blank(source[match[4]..]) {
        offset = 1
    } else {
        (offset, _) = util::indent_width(source[match[4]..], match[4])
        if offset > 4 {
            offset = 1
        }
    }
    return offset
}

function last_offset(node: ast::Node) -> integer {
    let last_child = node.last_child()
    if last_child != nil {
        return assert_as<&ast::ListItem>(last_child).offset
    }
    return 0
}

struct ListParser {
}

let default_list_parser = &ListParser {}

// NewListParser returns a new BlockParser that
// parses lists.
// This parser must take precedence over the ListItemParser.
export function new_list_parser() -> BlockParser {
    return default_list_parser
}

export function (b: &ListParser).trigger() -> [byte] {
    return ([byte]) { '-', '+', '*', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9' }
}

export function (b: &ListParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let last = pc.last_opened_block().node
    {
        let (_, lok) = try_as<&ast::List>(last)
        if lok or (pc.get(skip_list_parser_key) != nil) {
            pc.set(skip_list_parser_key, nil)
            return (nil, NO_CHILDREN)
        }
    }
    let (line, _) = reader.peek_line()
    let (match, typ) = matches_list_item(line, true)
    if typ == NOT_LIST {
        return (nil, NO_CHILDREN)
    }
    let mutable start = -1
    if typ == ORDERED_LIST {
        let number = line[match[2]..<match[3] - 1]
        (start, _) = strconv::atoi((number as string))
    }
    if ast::is_paragraph(last) and (last.parent() == parent) {
        if (typ == ORDERED_LIST) and (start != 1) {
            return (nil, NO_CHILDREN)
        }
        if (match[4] < 0) or util::is_blank(line[match[4]..<match[5]]) {
            return (nil, NO_CHILDREN)
        }
    }
    let marker = line[match[3] - 1]
    let mutable node = ast::new_list(marker)
    if start > -1 {
        node.start = start
    }
    pc.set(empty_list_item_with_blank_lines, nil)
    return (node, HAS_CHILDREN)
}

export function (b: &ListParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    let list = assert_as<&ast::List>(node)
    let (line, _) = reader.peek_line()
    if util::is_blank(line) {
        if node.last_child().child_count() == 0 {
            pc.set(empty_list_item_with_blank_lines, list_item_flag_value)
        }
        return CONTINUE | HAS_CHILDREN
    }
    let offset = last_offset(node)
    let last_is_empty = node.last_child().child_count() == 0
    let (indent, _) = util::indent_width(line, reader.line_offset())
    if (indent < offset) or last_is_empty {
        if indent < 4 {
            let (match, typ) = matches_list_item(line, false)
            if (typ != NOT_LIST) and ((match[1] - offset) < 4) {
                let marker = line[match[3] - 1]
                if not list.can_continue(marker, typ == ORDERED_LIST) {
                    return CLOSE
                }
                if is_thematic_break(line[match[3] - 1..], 0) {
                    let mutable is_heading = false
                    let last = pc.last_opened_block().node
                    if ast::is_paragraph(last) {
                        let (c, ok) = matches_setext_heading_bar(line[match[3] - 1..])
                        if ok and (c == '-') {
                            is_heading = true
                        }
                    }
                    if not is_heading {
                        return CLOSE
                    }
                }
                return CONTINUE | HAS_CHILDREN
            }
        }
        if not last_is_empty {
            return CLOSE
        }
    }
    if last_is_empty and (indent < offset) {
        return CLOSE
    }
    if pc.get(empty_list_item_with_blank_lines) != nil {
        return CLOSE
    }
    return CONTINUE | HAS_CHILDREN
}

export function (b: &ListParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
    let mutable list = assert_as<&ast::List>(node)
    {
        let mutable c = node.first_child()
        while (c != nil) and list.is_tight {
            if (c.first_child() != nil) and (c.first_child() != c.last_child()) {
                {
                    let mutable c1 = c.first_child().next_sibling()
                    while c1 != nil {
                        {
                            let (bl, ok) = try_as<ast::Node>(c1)
                            if ok and bl.has_blank_previous_lines() {
                                list.is_tight = false
                                break
                            }
                        }
                        c1 = c1.next_sibling()
                    }
                }
            }
            if c != node.first_child() {
                {
                    let (bl_1, ok_1) = try_as<ast::Node>(c)
                    if ok_1 and bl_1.has_blank_previous_lines() {
                        list.is_tight = false
                    }
                }
            }
            c = c.next_sibling()
        }
    }
    if list.is_tight {
        {
            let mutable child = node.first_child()
            while child != nil {
                {
                    let mutable gc = child.first_child()
                    while gc != nil {
                        let (paragraph, ok_2) = try_as<&ast::Paragraph>(gc)
                        gc = gc.next_sibling()
                        if ok_2 {
                            let text_block = ast::new_text_block()
                            text_block.set_lines(paragraph.lines())
                            child.replace_child(child, paragraph, text_block)
                        }
                    }
                }
                child = child.next_sibling()
            }
        }
    }
}

export function (b: &ListParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &ListParser).can_accept_indented_line() -> boolean {
    return false
}
