module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct BlockquoteParser {
}

let default_blockquote_parser = &BlockquoteParser {}

// NewBlockquoteParser returns a new BlockParser that
// parses blockquotes.
export function new_blockquote_parser() -> BlockParser {
    return default_blockquote_parser
}

function (b: &BlockquoteParser).process(reader: text::Reader) -> boolean {
    let (line, _) = reader.peek_line()
    let (w, mutable pos) = util::indent_width(line, reader.line_offset())
    if (w > 3) or (pos >= line.length()) or (line[pos] != '>') {
        return false
    }
    pos += 1
    if (pos >= line.length()) or (line[pos] == '\n') {
        reader.advance(pos)
        return true
    }
    if (line[pos] == ' ') or (line[pos] == '\t') {
        pos += 1
    }
    reader.advance(pos)
    if line[pos - 1] == '\t' {
        reader.set_padding(2)
    }
    return true
}

export function (b: &BlockquoteParser).trigger() -> [byte] {
    return ([byte]) { '>' }
}

export function (b: &BlockquoteParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    if b.process(reader) {
        return (ast::new_blockquote(), HAS_CHILDREN)
    }
    return (nil, NO_CHILDREN)
}

export function (b: &BlockquoteParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    if b.process(reader) {
        return CONTINUE | HAS_CHILDREN
    }
    return CLOSE
}

export function (b: &BlockquoteParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
}

export function (b: &BlockquoteParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &BlockquoteParser).can_accept_indented_line() -> boolean {
    return false
}
