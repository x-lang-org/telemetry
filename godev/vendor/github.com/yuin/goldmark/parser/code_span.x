module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"

struct CodeSpanParser {
}

let default_code_span_parser = &CodeSpanParser {}

// NewCodeSpanParser return a new InlineParser that parses inline codes
// surrounded by '`' .
export function new_code_span_parser() -> InlineParser {
    return default_code_span_parser
}

export function (s: &CodeSpanParser).trigger() -> [byte] {
    return ([byte]) { '`' }
}

export function (s: &CodeSpanParser).parse(parent: ast::Node, block: text::Reader, pc: Context) -> ast::Node {
    let (line, start_segment) = block.peek_line()
    let mutable opener = 0
    while (opener < line.length()) and (line[opener] == '`') {
        opener += 1
    }
    block.advance(opener)
    let (l, pos) = block.position()
    let node = ast::new_code_span()
    loop {
        let (line_1, mutable segment) = block.peek_line()
        if line_1 == nil {
            block.set_position(l, pos)
            return ast::new_text_segment(start_segment.with_stop(start_segment.start + opener))
        }
        {
            let mutable i = 0
            while i < line_1.length() {
                let c = line_1[i]
                if c == '`' {
                    let oldi = i
                    while (i < line_1.length()) and (line_1[i] == '`') {
                        i += 1
                    }
                    let closure = i - oldi
                    if (closure == opener) and ((i >= line_1.length()) or (line_1[i] != '`')) {
                        segment = segment.with_stop((segment.start + i) - closure)
                        if not segment.is_empty() {
                            node.append_child(node, ast::new_raw_text_segment(segment))
                        }
                        block.advance(i)
                        jump 'end
                    }
                }
                i += 1
            }
        }
        node.append_child(node, ast::new_raw_text_segment(segment))
        block.advance_line()
    }
    label 'end:
    if not node.is_blank(block.source()) {
        let mutable segment_1 = assert_as<&ast::Text>(node.first_child()).segment
        let mutable should_trimmed = true
        if not (not segment_1.is_empty() and is_space_or_newline(block.source()[segment_1.start])) {
            should_trimmed = false
        }
        segment_1 = assert_as<&ast::Text>(node.last_child()).segment
        if not (not segment_1.is_empty() and is_space_or_newline(block.source()[segment_1.stop - 1])) {
            should_trimmed = false
        }
        if should_trimmed {
            let mutable t = assert_as<&ast::Text>(node.first_child())
            let mutable segment_2 = t.segment
            t.segment = segment_2.with_start(segment_2.start + 1)
            t = assert_as<&ast::Text>(node.last_child())
            segment_2 = assert_as<&ast::Text>(node.last_child()).segment
            t.segment = segment_2.with_stop(segment_2.stop - 1)
        }
    }
    return node
}

function is_space_or_newline(c: byte) -> boolean {
    return (c == ' ') or (c == '\n')
}
