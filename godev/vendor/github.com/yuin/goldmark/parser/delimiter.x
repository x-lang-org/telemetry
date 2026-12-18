module parser

import fmt
import strings
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

// A DelimiterProcessor interface provides a set of functions about
// Delimiter nodes.
export interface DelimiterProcessor {
    function is_delimiter(byte) -> boolean
    function can_open_closer(opener: &Delimiter, closer: &Delimiter) -> boolean
    function on_match(consumes: integer) -> ast::Node
}

// A Delimiter struct represents a delimiter like '*' of the Markdown text.
export struct Delimiter {
    export ast::BaseInline,
    export segment: text::Segment `json:"Segment" xml:"Segment,xdefault"`,
    export can_open: boolean `json:"CanOpen" xml:"CanOpen,xdefault"`,
    export can_close: boolean `json:"CanClose" xml:"CanClose,xdefault"`,
    export length: integer `json:"Length" xml:"Length,xdefault"`,
    export original_length: integer `json:"OriginalLength" xml:"OriginalLength,xdefault"`,
    export char: byte `json:"Char" xml:"Char,xdefault"`,
    export previous_delimiter: &Delimiter `json:"PreviousDelimiter" xml:"PreviousDelimiter,xdefault"`,
    export next_delimiter: &Delimiter `json:"NextDelimiter" xml:"NextDelimiter,xdefault"`,
    export processor: DelimiterProcessor `json:"Processor" xml:"Processor,xdefault"`,
}

// Inline implements Inline.Inline.
export function (d: &Delimiter).inline() {
}

// Dump implements Node.Dump.
export function (d: &Delimiter).dump(source: [byte], level: integer) {
    fmt::printf("%sDelimiter: \"%s\"\n", strings::repeat("    ", level), (d.text(source) as string))
}

let kind_delimiter = ast::new_node_kind("Delimiter")

// Kind implements Node.Kind
export function (d: &Delimiter).kind() -> ast::NodeKind {
    return kind_delimiter
}

// Text implements Node.Text
export function (d: &Delimiter).text(source: [byte]) -> [byte] {
    return d.segment.value(source)
}

// ConsumeCharacters consumes delimiters.
export function (mutable d: &Delimiter).consume_characters(n: integer) {
    d.length -= n
    d.segment = d.segment.with_stop(d.segment.start + d.length)
}

// CalcComsumption calculates how many characters should be used for opening
// a new span correspond to given closer.
export function (d: &Delimiter).calc_comsumption(closer: &Delimiter) -> integer {
    if (d.can_close or closer.can_open) and (((d.original_length + closer.original_length) % 3) == 0) and ((closer.original_length % 3) != 0) {
        return 0
    }
    if (d.length >= 2) and (closer.length >= 2) {
        return 2
    }
    return 1
}

// NewDelimiter returns a new Delimiter node.
export function new_delimiter(can_open: boolean, can_close: boolean, length: integer, char: byte, processor: DelimiterProcessor) -> &Delimiter {
    let c = &Delimiter { BaseInline: ast::BaseInline {}, can_open: can_open, can_close: can_close, length: length, original_length: length, char: char, previous_delimiter: nil, next_delimiter: nil, processor: processor }
    return c
}

// ScanDelimiter scans a delimiter by given DelimiterProcessor.
export function scan_delimiter(line: [byte], before: character, min_1: integer, processor: DelimiterProcessor) -> &Delimiter {
    let i = 0
    let c = line[i]
    let mutable j = i
    if not processor.is_delimiter(c) {
        return nil
    }
    while (j < line.length()) and (c == line[j]) {
        j += 1
    }
    if (j - i) >= min_1 {
        let mutable after = (' ' as character)
        if j != line.length() {
            after = util::to_rune(line, j)
        }
        let (mutable can_open, mutable can_close) = (false, false)
        let before_is_punctuation = util::is_punct_rune(before)
        let before_is_whitespace = util::is_space_rune(before)
        let after_is_punctuation = util::is_punct_rune(after)
        let after_is_whitespace = util::is_space_rune(after)
        let is_left = not after_is_whitespace and (not after_is_punctuation or before_is_whitespace or before_is_punctuation)
        let is_right = not before_is_whitespace and (not before_is_punctuation or after_is_whitespace or after_is_punctuation)
        if line[i] == '_' {
            can_open = is_left and (not is_right or before_is_punctuation)
            can_close = is_right and (not is_left or after_is_punctuation)
        } else {
            can_open = is_left
            can_close = is_right
        }
        return new_delimiter(can_open, can_close, j - i, c, processor)
    }
    return nil
}

// ProcessDelimiters processes the delimiter list in the context.
// Processing will be stop when reaching the bottom.
//
// If you implement an inline parser that can have other inline nodes as
// children, you should call this function when nesting span has closed.
export function process_delimiters(bottom: ast::Node, pc: Context) {
    let last_delimiter = pc.last_delimiter()
    if last_delimiter == nil {
        return
    }
    let mutable closer: &Delimiter = nil
    if bottom != nil {
        if bottom != last_delimiter {
            {
                let mutable c = last_delimiter.previous_sibling()
                while (c != nil) and (c != bottom) {
                    {
                        let (d, ok) = try_as<&Delimiter>(c)
                        if ok {
                            closer = d
                        }
                    }
                    c = c.previous_sibling()
                }
            }
        }
    } else {
        closer = pc.first_delimiter()
    }
    if closer == nil {
        pc.clear_delimiters(bottom)
        return
    }
    while closer != nil {
        if not closer.can_close {
            closer = closer.next_delimiter
            continue
        }
        let mutable consume = 0
        let mutable found = false
        let mutable maybe_opener = false
        let mutable opener: &Delimiter = nil
        {
            opener = closer.previous_delimiter
            while (opener != nil) and (opener != bottom) {
                if opener.can_open and opener.processor.can_open_closer(opener, closer) {
                    maybe_opener = true
                    consume = opener.calc_comsumption(closer)
                    if consume > 0 {
                        found = true
                        break
                    }
                }
                opener = opener.previous_delimiter
            }
        }
        if not found {
            let next = closer.next_delimiter
            if not maybe_opener and not closer.can_open {
                pc.remove_delimiter(closer)
            }
            closer = next
            continue
        }
        opener.consume_characters(consume)
        closer.consume_characters(consume)
        let node = opener.processor.on_match(consume)
        let parent = opener.parent()
        let mutable child = opener.next_sibling()
        while (child != nil) and (child != closer) {
            let next_1 = child.next_sibling()
            node.append_child(node, child)
            child = next_1
        }
        parent.insert_after(parent, opener, node)
        {
            let mutable c_1 = opener.next_delimiter
            while (c_1 != nil) and (c_1 != closer) {
                let next_2 = c_1.next_delimiter
                pc.remove_delimiter(c_1)
                c_1 = next_2
            }
        }
        if opener.length == 0 {
            pc.remove_delimiter(opener)
        }
        if closer.length == 0 {
            let next_3 = closer.next_delimiter
            pc.remove_delimiter(closer)
            closer = next_3
        }
    }
    pc.clear_delimiters(bottom)
}
