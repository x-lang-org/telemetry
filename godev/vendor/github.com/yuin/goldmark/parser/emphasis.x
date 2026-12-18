module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"

struct EmphasisDelimiterProcessor {
}

export function (p: &EmphasisDelimiterProcessor).is_delimiter(b: byte) -> boolean {
    return (b == '*') or (b == '_')
}

export function (p: &EmphasisDelimiterProcessor).can_open_closer(opener: &Delimiter, closer: &Delimiter) -> boolean {
    return opener.char == closer.char
}

export function (p: &EmphasisDelimiterProcessor).on_match(consumes: integer) -> ast::Node {
    return ast::new_emphasis(consumes)
}

let default_emphasis_delimiter_processor = &EmphasisDelimiterProcessor {}

struct EmphasisParser {
}

let default_emphasis_parser = &EmphasisParser {}

// NewEmphasisParser return a new InlineParser that parses emphasises.
export function new_emphasis_parser() -> InlineParser {
    return default_emphasis_parser
}

export function (s: &EmphasisParser).trigger() -> [byte] {
    return ([byte]) { '*', '_' }
}

export function (s: &EmphasisParser).parse(parent: ast::Node, block: text::Reader, pc: Context) -> ast::Node {
    let before = block.precending_character()
    let (line, segment) = block.peek_line()
    let mutable node = scan_delimiter(line, before, 1, default_emphasis_delimiter_processor)
    if node == nil {
        return nil
    }
    node.segment = segment.with_stop(segment.start + node.original_length)
    block.advance(node.original_length)
    pc.push_delimiter(node)
    return node
}
