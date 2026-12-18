module text

import io
import regexp
import unicode.utf8
import "github.com/yuin/goldmark/util"

const INVALID_VALUE = -1

// EOF indicates the end of file.
export const EOF = (0xff as byte)

// A Reader interface provides abstracted method for reading text.
export interface Reader extends io::RuneReader {
    function source() -> [byte]
    function reset_position()
    function peek() -> byte
    function peek_line() -> ([byte], Segment)
    function precending_character() -> character
    function value(Segment) -> [byte]
    function line_offset() -> integer
    function position() -> (integer, Segment)
    function set_position(integer, Segment)
    function set_padding(integer)
    function advance(integer)
    function advance_and_set_padding(integer, integer)
    function advance_line()
    function skip_spaces() -> (Segment, integer, boolean)
    function skip_blank_lines() -> (Segment, integer, boolean)
    function match(reg: &regexp::Regexp) -> boolean
    function find_sub_match(reg: &regexp::Regexp) -> [[byte]]
    function find_closure(opener: byte, closer: byte, options: FindClosureOptions) -> (&Segments, boolean)
}

// FindClosureOptions is options for Reader.FindClosure
export struct FindClosureOptions {
    export code_span: boolean `json:"CodeSpan" xml:"CodeSpan,xdefault"`,
    export nesting: boolean `json:"Nesting" xml:"Nesting,xdefault"`,
    export newline: boolean `json:"Newline" xml:"Newline,xdefault"`,
    export advance: boolean `json:"Advance" xml:"Advance,xdefault"`,
}

struct Reader_1 {
    source_field: [byte],
    source_length: integer,
    line: integer,
    peeked_line: [byte],
    pos: Segment,
    head: integer,
    line_offset_field: integer,
}

// NewReader return a new Reader that can read UTF-8 bytes .
export function new_reader(source: [byte]) -> Reader {
    let r = &Reader_1 { source_field: source, source_length: source.length() }
    r.reset_position()
    return r
}

export function (r: &Reader_1).find_closure(opener: byte, closer: byte, options: FindClosureOptions) -> (&Segments, boolean) {
    return find_closure_reader(r, opener, closer, options)
}

export function (mutable r: &Reader_1).reset_position() {
    r.line = -1
    r.head = 0
    r.line_offset_field = -1
    r.advance_line()
}

export function (r: &Reader_1).source() -> [byte] {
    return r.source_field
}

export function (r: &Reader_1).value(seg: Segment) -> [byte] {
    return seg.value(r.source_field)
}

export function (r: &Reader_1).peek() -> byte {
    if (r.pos.start >= 0) and (r.pos.start < r.source_length) {
        if r.pos.padding != 0 {
            return space[0]
        }
        return r.source_field[r.pos.start]
    }
    return EOF
}

export function (mutable r: &Reader_1).peek_line() -> ([byte], Segment) {
    if (r.pos.start >= 0) and (r.pos.start < r.source_length) {
        if r.peeked_line == nil {
            r.peeked_line = r.pos.value(r.source())
        }
        return (r.peeked_line, r.pos)
    }
    return (nil, r.pos)
}

// io.RuneReader interface
export function (r: &Reader_1).read_rune() -> (character, integer, Error) {
    return read_rune_reader(r)
}

export function (mutable r: &Reader_1).line_offset() -> integer {
    if r.line_offset_field < 0 {
        let mutable v = 0
        {
            let mutable i = r.head
            while i < r.pos.start {
                if r.source_field[i] == '\t' {
                    v += util::tab_width(v)
                } else {
                    v += 1
                }
                i += 1
            }
        }
        r.line_offset_field = v - r.pos.padding
    }
    return r.line_offset_field
}

export function (r: &Reader_1).precending_character() -> character {
    if r.pos.start <= 0 {
        if r.pos.padding != 0 {
            return (' ' as character)
        }
        return ('\n' as character)
    }
    let mutable i = r.pos.start - 1
    while i >= 0 {
        if utf8::rune_start(r.source_field[i]) {
            break
        }
        i -= 1
    }
    let (rn, _) = utf8::decode_rune(r.source_field[i..])
    return rn
}

export function (mutable r: &Reader_1).advance(mutable n: integer) {
    r.line_offset_field = -1
    if (n < r.peeked_line.length()) and (r.pos.padding == 0) {
        r.pos.start += n
        r.peeked_line = nil
        return
    }
    r.peeked_line = nil
    let l = r.source_length
    while (n > 0) and (r.pos.start < l) {
        if r.pos.padding != 0 {
            r.pos.padding -= 1
            n -= 1
            continue
        }
        if r.source_field[r.pos.start] == '\n' {
            r.advance_line()
            n -= 1
            continue
        }
        r.pos.start += 1
        n -= 1
    }
}

export function (r: &Reader_1).advance_and_set_padding(n: integer, padding: integer) {
    r.advance(n)
    if padding > r.pos.padding {
        r.set_padding(padding)
    }
}

export function (mutable r: &Reader_1).advance_line() {
    r.line_offset_field = -1
    r.peeked_line = nil
    r.pos.start = r.pos.stop
    r.head = r.pos.start
    if r.pos.start < 0 {
        return
    }
    r.pos.stop = r.source_length
    {
        let mutable i = r.pos.start
        while i < r.source_length {
            let c = r.source_field[i]
            if c == '\n' {
                r.pos.stop = i + 1
                break
            }
            i += 1
        }
    }
    r.line += 1
    r.pos.padding = 0
}

export function (r: &Reader_1).position() -> (integer, Segment) {
    return (r.line, r.pos)
}

export function (mutable r: &Reader_1).set_position(line: integer, pos: Segment) {
    r.line_offset_field = -1
    r.line = line
    r.pos = pos
}

export function (mutable r: &Reader_1).set_padding(v: integer) {
    r.pos.padding = v
}

export function (r: &Reader_1).skip_spaces() -> (Segment, integer, boolean) {
    return skip_spaces_reader(r)
}

export function (r: &Reader_1).skip_blank_lines() -> (Segment, integer, boolean) {
    return skip_blank_lines_reader(r)
}

export function (r: &Reader_1).match(reg: &regexp::Regexp) -> boolean {
    return match_reader(r, reg)
}

export function (r: &Reader_1).find_sub_match(reg: &regexp::Regexp) -> [[byte]] {
    return find_sub_match_reader(r, reg)
}

// A BlockReader interface is a reader that is optimized for Blocks.
export interface BlockReader extends Reader {
    function reset(segment: &Segments)
}

struct BlockReader_1 {
    source_field: [byte],
    segments: &Segments,
    segments_length: integer,
    line: integer,
    pos: Segment,
    head: integer,
    last: integer,
    line_offset_field: integer,
}

// NewBlockReader returns a new BlockReader.
export function new_block_reader(source: [byte], segments: &Segments) -> BlockReader {
    let r = &BlockReader_1 { source_field: source }
    if segments != nil {
        r.reset(segments)
    }
    return r
}

export function (r: &BlockReader_1).find_closure(opener: byte, closer: byte, options: FindClosureOptions) -> (&Segments, boolean) {
    return find_closure_reader(r, opener, closer, options)
}

export function (mutable r: &BlockReader_1).reset_position() {
    r.line = -1
    r.head = 0
    r.last = 0
    r.line_offset_field = -1
    r.pos.start = -1
    r.pos.stop = -1
    r.pos.padding = 0
    if r.segments_length > 0 {
        let last = r.segments.at(r.segments_length - 1)
        r.last = last.stop
    }
    r.advance_line()
}

export function (mutable r: &BlockReader_1).reset(segments: &Segments) {
    r.segments = segments
    r.segments_length = segments.len()
    r.reset_position()
}

export function (r: &BlockReader_1).source() -> [byte] {
    return r.source_field
}

export function (r: &BlockReader_1).value(seg: Segment) -> [byte] {
    let mutable line = r.segments_length - 1
    let mutable ret = ([byte])::with_capacity((seg.stop - seg.start) + 1)
    while line >= 0 {
        if seg.start >= r.segments.at(line).start {
            break
        }
        line -= 1
    }
    let mutable i = seg.start
    while line < r.segments_length {
        let s = r.segments.at(line)
        if i < 0 {
            i = s.start
        }
        ret = s.concat_padding(ret)
        while (i < seg.stop) and (i < s.stop) {
            ret = ret.appending(r.source_field[i])
            i += 1
        }
        i = -1
        if s.stop > seg.stop {
            break
        }
        line += 1
    }
    return ret
}

// io.RuneReader interface
export function (r: &BlockReader_1).read_rune() -> (character, integer, Error) {
    return read_rune_reader(r)
}

export function (r: &BlockReader_1).precending_character() -> character {
    if r.pos.padding != 0 {
        return (' ' as character)
    }
    if r.segments.len() < 1 {
        return ('\n' as character)
    }
    let first_segment = r.segments.at(0)
    if (r.line == 0) and (r.pos.start <= first_segment.start) {
        return ('\n' as character)
    }
    let l = r.source_field.length()
    let mutable i = r.pos.start - 1
    while (i < l) and (i >= 0) {
        if utf8::rune_start(r.source_field[i]) {
            break
        }
        i -= 1
    }
    if (i < 0) or (i >= l) {
        return ('\n' as character)
    }
    let (rn, _) = utf8::decode_rune(r.source_field[i..])
    return rn
}

export function (mutable r: &BlockReader_1).line_offset() -> integer {
    if r.line_offset_field < 0 {
        let mutable v = 0
        {
            let mutable i = r.head
            while i < r.pos.start {
                if r.source_field[i] == '\t' {
                    v += util::tab_width(v)
                } else {
                    v += 1
                }
                i += 1
            }
        }
        r.line_offset_field = v - r.pos.padding
    }
    return r.line_offset_field
}

export function (r: &BlockReader_1).peek() -> byte {
    if (r.line < r.segments_length) and (r.pos.start >= 0) and (r.pos.start < r.last) {
        if r.pos.padding != 0 {
            return space[0]
        }
        return r.source_field[r.pos.start]
    }
    return EOF
}

export function (r: &BlockReader_1).peek_line() -> ([byte], Segment) {
    if (r.line < r.segments_length) and (r.pos.start >= 0) and (r.pos.start < r.last) {
        return (r.pos.value(r.source_field), r.pos)
    }
    return (nil, r.pos)
}

export function (mutable r: &BlockReader_1).advance(mutable n: integer) {
    r.line_offset_field = -1
    if (n < (r.pos.stop - r.pos.start)) and (r.pos.padding == 0) {
        r.pos.start += n
        return
    }
    while n > 0 {
        if r.pos.padding != 0 {
            r.pos.padding -= 1
            n -= 1
            continue
        }
        if (r.pos.start >= (r.pos.stop - 1)) and (r.pos.stop < r.last) {
            r.advance_line()
            n -= 1
            continue
        }
        r.pos.start += 1
        n -= 1
    }
}

export function (r: &BlockReader_1).advance_and_set_padding(n: integer, padding: integer) {
    r.advance(n)
    if padding > r.pos.padding {
        r.set_padding(padding)
    }
}

export function (mutable r: &BlockReader_1).advance_line() {
    r.set_position(r.line + 1, new_segment(INVALID_VALUE, INVALID_VALUE))
    r.head = r.pos.start
}

export function (r: &BlockReader_1).position() -> (integer, Segment) {
    return (r.line, r.pos)
}

export function (mutable r: &BlockReader_1).set_position(line: integer, pos: Segment) {
    r.line_offset_field = -1
    r.line = line
    if pos.start == INVALID_VALUE {
        if r.line < r.segments_length {
            let s = r.segments.at(line)
            r.head = s.start
            r.pos = s
        }
    } else {
        r.pos = pos
        if r.line < r.segments_length {
            let s_1 = r.segments.at(line)
            r.head = s_1.start
        }
    }
}

export function (mutable r: &BlockReader_1).set_padding(v: integer) {
    r.line_offset_field = -1
    r.pos.padding = v
}

export function (r: &BlockReader_1).skip_spaces() -> (Segment, integer, boolean) {
    return skip_spaces_reader(r)
}

export function (r: &BlockReader_1).skip_blank_lines() -> (Segment, integer, boolean) {
    return skip_blank_lines_reader(r)
}

export function (r: &BlockReader_1).match(reg: &regexp::Regexp) -> boolean {
    return match_reader(r, reg)
}

export function (r: &BlockReader_1).find_sub_match(reg: &regexp::Regexp) -> [[byte]] {
    return find_sub_match_reader(r, reg)
}

function skip_blank_lines_reader(r: Reader) -> (Segment, integer, boolean) {
    let mutable lines = 0
    loop {
        let (line, seg) = r.peek_line()
        if line == nil {
            return (seg, lines, false)
        }
        if util::is_blank(line) {
            lines += 1
            r.advance_line()
        } else {
            return (seg, lines, true)
        }
    }
}

function skip_spaces_reader(r: Reader) -> (Segment, integer, boolean) {
    let mutable chars = 0
    loop {
        let (line, segment) = r.peek_line()
        if line == nil {
            return (segment, chars, false)
        }
        for (i, c) in line {
            if util::is_space(c) {
                chars += 1
                r.advance(1)
                continue
            }
            return (segment.with_start(segment.start + i + 1), chars, true)
        }
    }
}

function match_reader(r: Reader, reg: &regexp::Regexp) -> boolean {
    let (oldline, oldseg) = r.position()
    let match = reg.find_reader_submatch_index(r)
    r.set_position(oldline, oldseg)
    if match == nil {
        return false
    }
    r.advance(match[1] - match[0])
    return true
}

function find_sub_match_reader(r: Reader, reg: &regexp::Regexp) -> [[byte]] {
    let (oldline, oldseg) = r.position()
    let match = reg.find_reader_submatch_index(r)
    r.set_position(oldline, oldseg)
    if match == nil {
        return nil
    }
    let mutable runes = ([character])::with_capacity(match[1] - match[0])
    {
        let mutable i = 0
        while i < match[1] {
            let (r_1, size, _) = read_rune_reader(r)
            i += size
            runes = runes.appending(r_1)
        }
    }
    let mutable result = ([[byte]])::with_length(0)
    {
        let mutable i_1 = 0
        while i_1 < match.length() {
            result = result.appending(((runes[match[i_1]..<match[i_1 + 1]] as string) as [byte]))
            i_1 += 2
        }
    }
    r.set_position(oldline, oldseg)
    r.advance(match[1] - match[0])
    return result
}

function read_rune_reader(r: Reader) -> (character, integer, Error) {
    let (line, _) = r.peek_line()
    if line == nil {
        return (0, 0, io::eof)
    }
    let (rn, size) = utf8::decode_rune(line)
    if rn == utf8::RUNE_ERROR {
        return (0, 0, io::eof)
    }
    r.advance(size)
    return (rn, size, nil)
}

function find_closure_reader(r: Reader, opener: byte, closer: byte, opts: FindClosureOptions) -> (&Segments, boolean) {
    let mutable opened = 1
    let mutable code_span_opener = 0
    let mutable closed = false
    let (orgline, orgpos) = r.position()
    let mutable ret: &Segments = nil
    loop {
        let (bs, seg) = r.peek_line()
        if bs == nil {
            jump 'end
        }
        let mutable i = 0
        while i < bs.length() {
            let c = bs[i]
            if opts.code_span and (code_span_opener != 0) and (c == '`') {
                let mutable code_span_closer = 0
                while i < bs.length() {
                    if bs[i] == '`' {
                        code_span_closer += 1
                    } else {
                        i -= 1
                        break
                    }
                    i += 1
                }
                if code_span_closer == code_span_opener {
                    code_span_opener = 0
                }
            } else if (code_span_opener == 0) and (c == '\\') and (i < (bs.length() - 1)) and util::is_punct(bs[i + 1]) {
                i += 2
                continue
            } else if opts.code_span and (code_span_opener == 0) and (c == '`') {
                while i < bs.length() {
                    if bs[i] == '`' {
                        code_span_opener += 1
                    } else {
                        i -= 1
                        break
                    }
                    i += 1
                }
            } else if (opts.code_span and (code_span_opener == 0)) or not opts.code_span {
                if c == closer {
                    opened -= 1
                    if opened == 0 {
                        if ret == nil {
                            ret = new_segments()
                        }
                        ret.append(seg.with_stop(seg.start + i))
                        r.advance(i + 1)
                        closed = true
                        jump 'end
                    }
                } else if c == opener {
                    if not opts.nesting {
                        jump 'end
                    }
                    opened += 1
                }
            }
            i += 1
        }
        if not opts.newline {
            jump 'end
        }
        r.advance_line()
        if ret == nil {
            ret = new_segments()
        }
        ret.append(seg)
    }
    label 'end:
    if not opts.advance {
        r.set_position(orgline, orgpos)
    }
    if closed {
        return (ret, true)
    }
    return (nil, false)
}
