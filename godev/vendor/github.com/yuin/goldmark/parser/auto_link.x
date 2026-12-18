module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct AutoLinkParser {
}

let default_auto_link_parser = &AutoLinkParser {}

// NewAutoLinkParser returns a new InlineParser that parses autolinks
// surrounded by '<' and '>' .
export function new_auto_link_parser() -> InlineParser {
    return default_auto_link_parser
}

export function (s: &AutoLinkParser).trigger() -> [byte] {
    return ([byte]) { '<' }
}

export function (s: &AutoLinkParser).parse(parent: ast::Node, block: text::Reader, pc: Context) -> ast::Node {
    let (line, segment) = block.peek_line()
    let mutable stop = util::find_email_index(line[1..])
    let mutable typ = (ast::AUTO_LINK_EMAIL as ast::AutoLinkType)
    if stop < 0 {
        stop = util::find_url_index(line[1..])
        typ = ast::AUTO_LINK_URL
    }
    if stop < 0 {
        return nil
    }
    stop += 1
    if (stop >= line.length()) or (line[stop] != '>') {
        return nil
    }
    let value = ast::new_text_segment(text::new_segment(segment.start + 1, segment.start + stop))
    block.advance(stop + 1)
    return ast::new_auto_link(typ, value)
}
