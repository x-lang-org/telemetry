module parser

import bytes
import regexp
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct RawHTMLParser {
}

let default_raw_html_parser = &RawHTMLParser {}

// NewRawHTMLParser return a new InlineParser that can parse
// inline htmls
export function new_raw_html_parser() -> InlineParser {
    return default_raw_html_parser
}

export function (s: &RawHTMLParser).trigger() -> [byte] {
    return ([byte]) { '<' }
}

export function (s: &RawHTMLParser).parse(parent: ast::Node, block: text::Reader, pc: Context) -> ast::Node {
    let (line, _) = block.peek_line()
    if (line.length() > 1) and util::is_alpha_numeric(line[1]) {
        return s.parse_multi_line_regexp(open_tag_regexp, block, pc)
    }
    if (line.length() > 2) and (line[1] == '/') and util::is_alpha_numeric(line[2]) {
        return s.parse_multi_line_regexp(close_tag_regexp, block, pc)
    }
    if bytes::has_prefix(line, open_comment) {
        return s.parse_comment(block, pc)
    }
    if bytes::has_prefix(line, open_processing_instruction) {
        return s.parse_until(block, close_processing_instruction, pc)
    }
    if (line.length() > 2) and (line[1] == '!') and (line[2] >= 'A') and (line[2] <= 'Z') {
        return s.parse_until(block, close_decl, pc)
    }
    if bytes::has_prefix(line, open_cdata) {
        return s.parse_until(block, close_cdata, pc)
    }
    return nil
}

let tagname_pattern = "([A-Za-z][A-Za-z0-9-]*)"

let attribute_pattern = "(?:[\\r\\n \\t]+[a-zA-Z_:][a-zA-Z0-9:._-]*(?:[\\r\\n \\t]*=[\\r\\n \\t]*(?:[^\\\"'=<>" + "`" + "\\x00-\\x20]+|'[^']*'|\"[^\"]*\"))?)"

let open_tag_regexp = regexp::must_compile("^<" + tagname_pattern + attribute_pattern + "*[ \\t]*/?>")

let close_tag_regexp = regexp::must_compile("^</" + tagname_pattern + "\\s*>")

let open_processing_instruction = ("<?" as [byte])

let close_processing_instruction = ("?>" as [byte])

let open_cdata = ("<![CDATA[" as [byte])

let close_cdata = ("]]>" as [byte])

let close_decl = (">" as [byte])

let empty_comment = ("<!---->" as [byte])

let invalid_comment1 = ("<!-->" as [byte])

let invalid_comment2 = ("<!--->" as [byte])

let open_comment = ("<!--" as [byte])

let close_comment = ("-->" as [byte])

let double_hyphen = ("--" as [byte])

function (s: &RawHTMLParser).parse_comment(block: text::Reader, pc: Context) -> ast::Node {
    let (saved_line, saved_segment) = block.position()
    let node = ast::new_raw_html()
    let (mutable line, mutable segment) = block.peek_line()
    if bytes::has_prefix(line, empty_comment) {
        node.segments.append(segment.with_stop(segment.start + empty_comment.length()))
        block.advance(empty_comment.length())
        return node
    }
    if bytes::has_prefix(line, invalid_comment1) or bytes::has_prefix(line, invalid_comment2) {
        return nil
    }
    let mutable offset = open_comment.length()
    line = line[offset..]
    loop {
        let mutable hindex = bytes::index(line, double_hyphen)
        if hindex > -1 {
            hindex += offset
        }
        let index = bytes::index(line, close_comment) + offset
        if (index > -1) and (hindex == index) {
            if (index == 0) or (line.length() < 2) or (line[index - offset - 1] != '-') {
                node.segments.append(segment.with_stop(segment.start + index + close_comment.length()))
                block.advance(index + close_comment.length())
                return node
            }
        }
        if hindex > 0 {
            break
        }
        node.segments.append(segment)
        block.advance_line()
        (line, segment) = block.peek_line()
        offset = 0
        if line == nil {
            break
        }
    }
    block.set_position(saved_line, saved_segment)
    return nil
}

function (s: &RawHTMLParser).parse_until(block: text::Reader, closer: [byte], pc: Context) -> ast::Node {
    let (saved_line, saved_segment) = block.position()
    let node = ast::new_raw_html()
    loop {
        let (line, segment) = block.peek_line()
        if line == nil {
            break
        }
        let index = bytes::index(line, closer)
        if index > -1 {
            node.segments.append(segment.with_stop(segment.start + index + closer.length()))
            block.advance(index + closer.length())
            return node
        }
        node.segments.append(segment)
        block.advance_line()
    }
    block.set_position(saved_line, saved_segment)
    return nil
}

function (s: &RawHTMLParser).parse_multi_line_regexp(reg: &regexp::Regexp, block: text::Reader, pc: Context) -> ast::Node {
    let (sline, ssegment) = block.position()
    if block.match(reg) {
        let node = ast::new_raw_html()
        let (eline, esegment) = block.position()
        block.set_position(sline, ssegment)
        loop {
            let (line, segment) = block.peek_line()
            if line == nil {
                break
            }
            let (l, _) = block.position()
            let mutable start = segment.start
            if l == sline {
                start = ssegment.start
            }
            let mutable end = segment.stop
            if l == eline {
                end = esegment.start
            }
            node.segments.append(text::new_segment(start, end))
            if l == eline {
                block.advance(end - start)
                break
            } else {
                block.advance_line()
            }
        }
        return node
    }
    return nil
}
