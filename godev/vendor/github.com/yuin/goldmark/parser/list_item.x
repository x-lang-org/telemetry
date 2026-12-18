module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct ListItemParser {
}

let default_list_item_parser = &ListItemParser {}

// NewListItemParser returns a new BlockParser that
// parses list items.
export function new_list_item_parser() -> BlockParser {
    return default_list_item_parser
}

export function (b: &ListItemParser).trigger() -> [byte] {
    return ([byte]) { '-', '+', '*', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9' }
}

export function (b: &ListItemParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let (list, lok) = try_as<&ast::List>(parent)
    if not lok {
        return (nil, NO_CHILDREN)
    }
    let offset = last_offset(list)
    let (line, _) = reader.peek_line()
    let (match, typ) = matches_list_item(line, false)
    if typ == NOT_LIST {
        return (nil, NO_CHILDREN)
    }
    if (match[1] - offset) > 3 {
        return (nil, NO_CHILDREN)
    }
    pc.set(empty_list_item_with_blank_lines, nil)
    let item_offset = calc_list_offset(line, match)
    let node = ast::new_list_item(match[3] + item_offset)
    if (match[4] < 0) or util::is_blank(line[match[4]..<match[5]]) {
        return (node, NO_CHILDREN)
    }
    let (pos, padding) = util::indent_position(line[match[4]..], match[4], item_offset)
    let child = match[3] + pos
    reader.advance_and_set_padding(child, padding)
    return (node, HAS_CHILDREN)
}

export function (b: &ListItemParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    let (line, _) = reader.peek_line()
    if util::is_blank(line) {
        reader.advance(line.length() - 1)
        return CONTINUE | HAS_CHILDREN
    }
    let offset = last_offset(node.parent())
    let is_empty = node.child_count() == 0
    let (indent, _) = util::indent_width(line, reader.line_offset())
    if (is_empty or (indent < offset)) and (indent < 4) {
        let (_, typ) = matches_list_item(line, true)
        if typ != NOT_LIST {
            pc.set(skip_list_parser_key, list_item_flag_value)
            return CLOSE
        }
        if not is_empty {
            return CLOSE
        }
    }
    let (pos, padding) = util::indent_position(line, reader.line_offset(), offset)
    reader.advance_and_set_padding(pos, padding)
    return CONTINUE | HAS_CHILDREN
}

export function (b: &ListItemParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
}

export function (b: &ListItemParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &ListItemParser).can_accept_indented_line() -> boolean {
    return false
}
