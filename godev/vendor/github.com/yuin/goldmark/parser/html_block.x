module parser

import bytes
import regexp
import strings
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let allowed_block_tags = ({string: boolean}) { "address": true, "article": true, "aside": true, "base": true, "basefont": true, "blockquote": true, "body": true, "caption": true, "center": true, "col": true, "colgroup": true, "dd": true, "details": true, "dialog": true, "dir": true, "div": true, "dl": true, "dt": true, "fieldset": true, "figcaption": true, "figure": true, "footer": true, "form": true, "frame": true, "frameset": true, "h1": true, "h2": true, "h3": true, "h4": true, "h5": true, "h6": true, "head": true, "header": true, "hr": true, "html": true, "iframe": true, "legend": true, "li": true, "link": true, "main": true, "menu": true, "menuitem": true, "meta": true, "nav": true, "noframes": true, "ol": true, "optgroup": true, "option": true, "p": true, "param": true, "section": true, "source": true, "summary": true, "table": true, "tbody": true, "td": true, "tfoot": true, "th": true, "thead": true, "title": true, "tr": true, "track": true, "ul": true }

let html_block_type1_open_regexp = regexp::must_compile("(?i)^[ ]{0,3}<(script|pre|style|textarea)(?:\\s.*|>.*|/>.*|)(?:\\r\\n|\\n)?$")

let html_block_type1_close_regexp = regexp::must_compile("(?i)^.*</(?:script|pre|style|textarea)>.*")

let html_block_type2_open_regexp = regexp::must_compile("^[ ]{0,3}<!\\-\\-")

let html_block_type2_close = ([byte]) { '-', '-', '>' }

let html_block_type3_open_regexp = regexp::must_compile("^[ ]{0,3}<\\?")

let html_block_type3_close = ([byte]) { '?', '>' }

let html_block_type4_open_regexp = regexp::must_compile("^[ ]{0,3}<![A-Z]+.*(?:\\r\\n|\\n)?$")

let html_block_type4_close = ([byte]) { '>' }

let html_block_type5_open_regexp = regexp::must_compile("^[ ]{0,3}<\\!\\[CDATA\\[")

let html_block_type5_close = ([byte]) { ']', ']', '>' }

let html_block_type6_regexp = regexp::must_compile("^[ ]{0,3}<(?:/[ ]*)?([a-zA-Z]+[a-zA-Z0-9\\-]*)(?:[ ].*|>.*|/>.*|)(?:\\r\\n|\\n)?$")

let html_block_type7_regexp = regexp::must_compile("^[ ]{0,3}<(/[ ]*)?([a-zA-Z]+[a-zA-Z0-9\\-]*)(" + attribute_pattern + "*)[ ]*(?:>|/>)[ ]*(?:\\r\\n|\\n)?$")

struct HtmlBlockParser {
}

let default_html_block_parser = &HtmlBlockParser {}

// NewHTMLBlockParser return a new BlockParser that can parse html
// blocks.
export function new_html_block_parser() -> BlockParser {
    return default_html_block_parser
}

export function (b: &HtmlBlockParser).trigger() -> [byte] {
    return ([byte]) { '<' }
}

export function (b: &HtmlBlockParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let mutable node: &ast::HTMLBlock = nil
    let (line, segment) = reader.peek_line()
    let last = pc.last_opened_block().node
    {
        let pos = pc.block_offset()
        if (pos < 0) or (line[pos] != '<') {
            return (nil, NO_CHILDREN)
        }
    }
    {
        let m = html_block_type1_open_regexp.find_submatch_index(line)
        if m != nil {
            node = ast::new_html_block(ast::HTML_BLOCK_TYPE1)
        } else if html_block_type2_open_regexp.match(line) {
            node = ast::new_html_block(ast::HTML_BLOCK_TYPE2)
        } else if html_block_type3_open_regexp.match(line) {
            node = ast::new_html_block(ast::HTML_BLOCK_TYPE3)
        } else if html_block_type4_open_regexp.match(line) {
            node = ast::new_html_block(ast::HTML_BLOCK_TYPE4)
        } else if html_block_type5_open_regexp.match(line) {
            node = ast::new_html_block(ast::HTML_BLOCK_TYPE5)
        } else {
            {
                let match = html_block_type7_regexp.find_submatch_index(line)
                if match != nil {
                    let is_close_tag = (match[2] > -1) and bytes::equal(line[match[2]..<match[3]], ("/" as [byte]))
                    let has_attr = match[6] != match[7]
                    let tag_name = strings::to_lower((line[match[4]..<match[5]] as string))
                    let (_, ok) = allowed_block_tags[tag_name]
                    if ok {
                        node = ast::new_html_block(ast::HTML_BLOCK_TYPE6)
                    } else if (tag_name != "script") and (tag_name != "style") and (tag_name != "pre") and not ast::is_paragraph(last) and not (is_close_tag and has_attr) {
                        node = ast::new_html_block(ast::HTML_BLOCK_TYPE7)
                    }
                }
            }
        }
    }
    if node == nil {
        {
            let match_1 = html_block_type6_regexp.find_submatch_index(line)
            if match_1 != nil {
                let tag_name_1 = (line[match_1[2]..<match_1[3]] as string)
                let (_, ok_1) = allowed_block_tags[strings::to_lower(tag_name_1)]
                if ok_1 {
                    node = ast::new_html_block(ast::HTML_BLOCK_TYPE6)
                }
            }
        }
    }
    if node != nil {
        reader.advance(segment.len() - util::trim_right_space_length(line))
        node.lines().append(segment)
        return (node, NO_CHILDREN)
    }
    return (nil, NO_CHILDREN)
}

export function (b: &HtmlBlockParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    let mutable html_block = assert_as<&ast::HTMLBlock>(node)
    let lines = html_block.lines()
    let (line, segment) = reader.peek_line()
    let mutable closure_pattern: [byte] = nil
    when html_block.html_block_type is {
        ast::HTML_BLOCK_TYPE1 => {
            if lines.len() == 1 {
                let first_line = lines.at(0)
                if html_block_type1_close_regexp.match(first_line.value(reader.source())) {
                    return CLOSE
                }
            }
            if html_block_type1_close_regexp.match(line) {
                html_block.closure_line = segment
                reader.advance(segment.len() - util::trim_right_space_length(line))
                return CLOSE
            }
        }
        ast::HTML_BLOCK_TYPE2 => {
            closure_pattern = html_block_type2_close
            {
                if closure_pattern == nil {
                    closure_pattern = html_block_type3_close
                }
                {
                    if closure_pattern == nil {
                        closure_pattern = html_block_type4_close
                    }
                    {
                        if closure_pattern == nil {
                            closure_pattern = html_block_type5_close
                        }
                        if lines.len() == 1 {
                            let first_line_1 = lines.at(0)
                            if bytes::contains(first_line_1.value(reader.source()), closure_pattern) {
                                return CLOSE
                            }
                        }
                        if bytes::contains(line, closure_pattern) {
                            html_block.closure_line = segment
                            reader.advance(segment.len())
                            return CLOSE
                        }
                    }
                }
            }
        }
        ast::HTML_BLOCK_TYPE3 => {
            if closure_pattern == nil {
                closure_pattern = html_block_type3_close
            }
            {
                if closure_pattern == nil {
                    closure_pattern = html_block_type4_close
                }
                {
                    if closure_pattern == nil {
                        closure_pattern = html_block_type5_close
                    }
                    if lines.len() == 1 {
                        let first_line_2 = lines.at(0)
                        if bytes::contains(first_line_2.value(reader.source()), closure_pattern) {
                            return CLOSE
                        }
                    }
                    if bytes::contains(line, closure_pattern) {
                        html_block.closure_line = segment
                        reader.advance(segment.len())
                        return CLOSE
                    }
                }
            }
        }
        ast::HTML_BLOCK_TYPE4 => {
            if closure_pattern == nil {
                closure_pattern = html_block_type4_close
            }
            {
                if closure_pattern == nil {
                    closure_pattern = html_block_type5_close
                }
                if lines.len() == 1 {
                    let first_line_3 = lines.at(0)
                    if bytes::contains(first_line_3.value(reader.source()), closure_pattern) {
                        return CLOSE
                    }
                }
                if bytes::contains(line, closure_pattern) {
                    html_block.closure_line = segment
                    reader.advance(segment.len())
                    return CLOSE
                }
            }
        }
        ast::HTML_BLOCK_TYPE5 => {
            if closure_pattern == nil {
                closure_pattern = html_block_type5_close
            }
            if lines.len() == 1 {
                let first_line_4 = lines.at(0)
                if bytes::contains(first_line_4.value(reader.source()), closure_pattern) {
                    return CLOSE
                }
            }
            if bytes::contains(line, closure_pattern) {
                html_block.closure_line = segment
                reader.advance(segment.len())
                return CLOSE
            }
        }
        ast::HTML_BLOCK_TYPE6 | ast::HTML_BLOCK_TYPE7 => {
            if util::is_blank(line) {
                return CLOSE
            }
        }
    }
    node.lines().append(segment)
    reader.advance(segment.len() - util::trim_right_space_length(line))
    return CONTINUE | NO_CHILDREN
}

export function (b: &HtmlBlockParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
}

export function (b: &HtmlBlockParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &HtmlBlockParser).can_accept_indented_line() -> boolean {
    return false
}
