module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct LinkReferenceParagraphTransformer {
}

// LinkReferenceParagraphTransformer is a ParagraphTransformer implementation
// that parses and extracts link reference from paragraphs.
export let link_reference_paragraph_transformer = &LinkReferenceParagraphTransformer {}

export function (p: &LinkReferenceParagraphTransformer).transform(node: &ast::Paragraph, reader: text::Reader, pc: Context) {
    let lines = node.lines()
    let block = text::new_block_reader(reader.source(), lines)
    let mutable removes = ([[integer; 2]])::with_length(0)
    loop {
        let (start, mutable end) = parse_link_reference_definition(block, pc)
        if start > -1 {
            if start == end {
                end += 1
            }
            removes = removes.appending(([integer; 2]) { start, end })
            continue
        }
        break
    }
    let mutable offset = 0
    for remove in removes {
        if lines.len() == 0 {
            break
        }
        let s = lines.sliced(remove[1] - offset, lines.len())
        lines.set_sliced(0, remove[0] - offset)
        lines.append_all(s)
        offset = remove[1]
    }
    if lines.len() == 0 {
        let t = ast::new_text_block()
        t.set_blank_previous_lines(node.has_blank_previous_lines())
        node.parent().replace_child(node.parent(), node, t)
        return
    }
    node.set_lines(lines)
}

function parse_link_reference_definition(block: text::Reader, pc: Context) -> (integer, integer) {
    block.skip_spaces()
    let (mutable line, _) = block.peek_line()
    if line == nil {
        return (-1, -1)
    }
    let (start_line, _) = block.position()
    let (width, mutable pos) = util::indent_width(line, 0)
    if width > 3 {
        return (-1, -1)
    }
    if width != 0 {
        pos += 1
    }
    if line[pos] != '[' {
        return (-1, -1)
    }
    block.advance(pos + 1)
    let (mutable segments, mutable found) = block.find_closure('[', ']', link_find_closure_options)
    if not found {
        return (-1, -1)
    }
    let mutable label_: [byte] = nil
    if segments.len() == 1 {
        label_ = block.value(segments.at(0))
    } else {
        {
            let mutable i = 0
            while i < segments.len() {
                let s = segments.at(i)
                label_ = label_.extend(block.value(s))
                i += 1
            }
        }
    }
    if util::is_blank(label_) {
        return (-1, -1)
    }
    if block.peek() != ':' {
        return (-1, -1)
    }
    block.advance(1)
    block.skip_spaces()
    let (destination, ok) = parse_link_destination(block)
    if not ok {
        return (-1, -1)
    }
    (line, _) = block.peek_line()
    let is_new_line = (line == nil) or util::is_blank(line)
    let (mutable end_line, _) = block.position()
    let (_, spaces, _) = block.skip_spaces()
    let opener = block.peek()
    if (opener != '"') and (opener != '\'') and (opener != '(') {
        if not is_new_line {
            return (-1, -1)
        }
        let ref = new_reference(label_, destination, nil)
        pc.add_reference(ref)
        return (start_line, end_line + 1)
    }
    if spaces == 0 {
        return (-1, -1)
    }
    block.advance(1)
    let mutable closer = opener
    if opener == '(' {
        closer = ')'
    }
    (segments, found) = block.find_closure(opener, closer, link_find_closure_options)
    if not found {
        if not is_new_line {
            return (-1, -1)
        }
        let ref_1 = new_reference(label_, destination, nil)
        pc.add_reference(ref_1)
        block.advance_line()
        return (start_line, end_line + 1)
    }
    let mutable title: [byte] = nil
    if segments.len() == 1 {
        title = block.value(segments.at(0))
    } else {
        {
            let mutable i_1 = 0
            while i_1 < segments.len() {
                let s_1 = segments.at(i_1)
                title = title.extend(block.value(s_1))
                i_1 += 1
            }
        }
    }
    (line, _) = block.peek_line()
    if (line != nil) and not util::is_blank(line) {
        if not is_new_line {
            return (-1, -1)
        }
        let ref_2 = new_reference(label_, destination, title)
        pc.add_reference(ref_2)
        return (start_line, end_line)
    }
    (end_line, _) = block.position()
    let ref_3 = new_reference(label_, destination, title)
    pc.add_reference(ref_3)
    return (start_line, end_line + 1)
}
