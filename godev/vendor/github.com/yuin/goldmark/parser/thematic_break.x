module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct ThematicBreakPraser {
}

let default_thematic_break_praser = &ThematicBreakPraser {}

// NewThematicBreakParser returns a new BlockParser that
// parses thematic breaks.
export function new_thematic_break_parser() -> BlockParser {
    return default_thematic_break_praser
}

function is_thematic_break(line: [byte], offset: integer) -> boolean {
    let (w, pos) = util::indent_width(line, offset)
    if w > 3 {
        return false
    }
    let mutable mark = (0 as byte)
    let mutable count = 0
    {
        let mutable i = pos
        while i < line.length() {
            let c = line[i]
            if util::is_space(c) {
                i += 1
                continue
            }
            if mark == 0 {
                mark = c
                count = 1
                if (mark == '*') or (mark == '-') or (mark == '_') {
                    i += 1
                    continue
                }
                return false
            }
            if c != mark {
                return false
            }
            count += 1
            i += 1
        }
    }
    return count > 2
}

export function (b: &ThematicBreakPraser).trigger() -> [byte] {
    return ([byte]) { '-', '*', '_' }
}

export function (b: &ThematicBreakPraser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let (line, segment) = reader.peek_line()
    if is_thematic_break(line, reader.line_offset()) {
        reader.advance(segment.len() - 1)
        return (ast::new_thematic_break(), NO_CHILDREN)
    }
    return (nil, NO_CHILDREN)
}

export function (b: &ThematicBreakPraser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    return CLOSE
}

export function (b: &ThematicBreakPraser).close(node: ast::Node, reader: text::Reader, pc: Context) {
}

export function (b: &ThematicBreakPraser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &ThematicBreakPraser).can_accept_indented_line() -> boolean {
    return false
}
