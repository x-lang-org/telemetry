module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct ParagraphParser {
}

let default_paragraph_parser = &ParagraphParser {}

// NewParagraphParser returns a new BlockParser that
// parses paragraphs.
export function new_paragraph_parser() -> BlockParser {
    return default_paragraph_parser
}

export function (b: &ParagraphParser).trigger() -> [byte] {
    return nil
}

export function (b: &ParagraphParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let (_, mutable segment) = reader.peek_line()
    segment = segment.trim_left_space(reader.source())
    if segment.is_empty() {
        return (nil, NO_CHILDREN)
    }
    let node = ast::new_paragraph()
    node.lines().append(segment)
    reader.advance(segment.len() - 1)
    return (node, NO_CHILDREN)
}

export function (b: &ParagraphParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    let (line, segment) = reader.peek_line()
    if util::is_blank(line) {
        return CLOSE
    }
    node.lines().append(segment)
    reader.advance(segment.len() - 1)
    return CONTINUE | NO_CHILDREN
}

export function (b: &ParagraphParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
    let lines = node.lines()
    if lines.len() != 0 {
        {
            let mutable i = 0
            while i < lines.len() {
                let l = lines.at(i)
                lines.set(i, l.trim_left_space(reader.source()))
                i += 1
            }
        }
        let length = lines.len()
        let last_line = node.lines().at(length - 1)
        node.lines().set(length - 1, last_line.trim_right_space(reader.source()))
    }
    if lines.len() == 0 {
        node.parent().remove_child(node.parent(), node)
        return
    }
}

export function (b: &ParagraphParser).can_interrupt_paragraph() -> boolean {
    return false
}

export function (b: &ParagraphParser).can_accept_indented_line() -> boolean {
    return false
}
