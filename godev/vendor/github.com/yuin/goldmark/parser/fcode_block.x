module parser

import bytes
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct FencedCodeBlockParser {
}

let default_fenced_code_block_parser = &FencedCodeBlockParser {}

// NewFencedCodeBlockParser returns a new BlockParser that
// parses fenced code blocks.
export function new_fenced_code_block_parser() -> BlockParser {
    return default_fenced_code_block_parser
}

struct FenceData {
    char: byte,
    indent: integer,
    length: integer,
    node: ast::Node,
}

let fenced_code_block_info_key = new_context_key()

export function (b: &FencedCodeBlockParser).trigger() -> [byte] {
    return ([byte]) { '~', '`' }
}

export function (b: &FencedCodeBlockParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let (line, segment) = reader.peek_line()
    let pos = pc.block_offset()
    if (pos < 0) or ((line[pos] != '`') and (line[pos] != '~')) {
        return (nil, NO_CHILDREN)
    }
    let findent = pos
    let fence_char = line[pos]
    let mutable i = pos
    while (i < line.length()) and (line[i] == fence_char) {
        i += 1
    }
    let o_fence_length = i - pos
    if o_fence_length < 3 {
        return (nil, NO_CHILDREN)
    }
    let mutable info: &ast::Text = nil
    if i < (line.length() - 1) {
        let rest = line[i..]
        let left = util::trim_left_space_length(rest)
        let right = util::trim_right_space_length(rest)
        if left < (rest.length() - right) {
            let (info_start, info_stop) = ((segment.start - segment.padding) + i + left, segment.stop - right)
            let value = rest[left..<rest.length() - right]
            if (fence_char == '`') and (bytes::index_byte(value, '`') > -1) {
                return (nil, NO_CHILDREN)
            } else if info_start != info_stop {
                info = ast::new_text_segment(text::new_segment(info_start, info_stop))
            }
        }
    }
    let node = ast::new_fenced_code_block(info)
    pc.set(fenced_code_block_info_key, &FenceData { char: fence_char, indent: findent, length: o_fence_length, node: node })
    return (node, NO_CHILDREN)
}

export function (b: &FencedCodeBlockParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    let (line, segment) = reader.peek_line()
    let fdata = assert_as<&FenceData>(pc.get(fenced_code_block_info_key))
    let (w, mutable pos) = util::indent_width(line, reader.line_offset())
    if w < 4 {
        let mutable i = pos
        while (i < line.length()) and (line[i] == fdata.char) {
            i += 1
        }
        let length = i - pos
        if (length >= fdata.length) and util::is_blank(line[i..]) {
            let mutable newline = 1
            if line[line.length() - 1] != '\n' {
                newline = 0
            }
            reader.advance((segment.stop - segment.start - newline) + segment.padding)
            return CLOSE
        }
    }
    let (_tmp, mutable padding) = util::indent_position_padding(line, reader.line_offset(), segment.padding, fdata.indent)
    pos = _tmp
    if pos < 0 {
        pos = util::first_non_space_position(line)
        if pos < 0 {
            pos = 0
        }
        padding = 0
    }
    let seg = text::new_segment_padding(segment.start + pos, segment.stop, padding)
    if padding != 0 {
        preserve_leading_tab_in_code_block(&seg, reader, fdata.indent)
    }
    node.lines().append(seg)
    reader.advance_and_set_padding(segment.stop - segment.start - pos - 1, padding)
    return CONTINUE | NO_CHILDREN
}

export function (b: &FencedCodeBlockParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
    let fdata = assert_as<&FenceData>(pc.get(fenced_code_block_info_key))
    if fdata.node == node {
        pc.set(fenced_code_block_info_key, nil)
    }
}

export function (b: &FencedCodeBlockParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &FencedCodeBlockParser).can_accept_indented_line() -> boolean {
    return false
}
