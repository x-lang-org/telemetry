// Package util provides utility functions for the goldmark.

module util

import bytes
import io
import net.url
import regexp
import sort
import strconv
import unicode
import unicode.utf8

// A CopyOnWriteBuffer is a byte buffer that copies buffer when
// it need to be changed.
export struct CopyOnWriteBuffer {
    buffer: [byte],
    copied: boolean,
}

// NewCopyOnWriteBuffer returns a new CopyOnWriteBuffer.
export function new_copy_on_write_buffer(buffer: [byte]) -> CopyOnWriteBuffer {
    return CopyOnWriteBuffer { buffer: buffer, copied: false }
}

// Write writes given bytes to the buffer.
// Write allocate new buffer and clears it at the first time.
export function (mutable b: &CopyOnWriteBuffer).write(value: [byte]) {
    if not b.copied {
        b.buffer = ([byte])::with_capacity(b.buffer.length() + 20)
        b.copied = true
    }
    b.buffer = b.buffer.extend(value)
}

// WriteString writes given string to the buffer.
// WriteString allocate new buffer and clears it at the first time.
export function (b: &CopyOnWriteBuffer).write_string(value: string) {
    b.write(string_to_read_only_bytes(value))
}

// Append appends given bytes to the buffer.
// Append copy buffer at the first time.
export function (mutable b: &CopyOnWriteBuffer).append(value: [byte]) {
    if not b.copied {
        let tmp = ([byte])::with_length_and_capacity(b.buffer.length(), b.buffer.length() + 20)
        tmp.copy_from(b.buffer)
        b.buffer = tmp
        b.copied = true
    }
    b.buffer = b.buffer.extend(value)
}

// AppendString appends given string to the buffer.
// AppendString copy buffer at the first time.
export function (b: &CopyOnWriteBuffer).append_string(value: string) {
    b.append(string_to_read_only_bytes(value))
}

// WriteByte writes the given byte to the buffer.
// WriteByte allocate new buffer and clears it at the first time.
export function (mutable b: &CopyOnWriteBuffer).write_byte(c: byte) {
    if not b.copied {
        b.buffer = ([byte])::with_capacity(b.buffer.length() + 20)
        b.copied = true
    }
    b.buffer = b.buffer.appending(c)
}

// AppendByte appends given bytes to the buffer.
// AppendByte copy buffer at the first time.
export function (mutable b: &CopyOnWriteBuffer).append_byte(c: byte) {
    if not b.copied {
        let tmp = ([byte])::with_length_and_capacity(b.buffer.length(), b.buffer.length() + 20)
        tmp.copy_from(b.buffer)
        b.buffer = tmp
        b.copied = true
    }
    b.buffer = b.buffer.appending(c)
}

// Bytes returns bytes of this buffer.
export function (b: &CopyOnWriteBuffer).bytes() -> [byte] {
    return b.buffer
}

// IsCopied returns true if buffer has been copied, otherwise false.
export function (b: &CopyOnWriteBuffer).is_copied() -> boolean {
    return b.copied
}

// IsEscapedPunctuation returns true if character at a given index i
// is an escaped punctuation, otherwise false.
export function is_escaped_punctuation(source: [byte], i: integer) -> boolean {
    return (source[i] == '\\') and (i < (source.length() - 1)) and is_punct(source[i + 1])
}

// ReadWhile read the given source while pred is true.
export function read_while(source: [byte], index: [integer; 2], pred: (byte) -> boolean) -> (integer, boolean) {
    let mutable j = index[0]
    let mutable ok = false
    while j < index[1] {
        let c1 = source[j]
        if pred(c1) {
            ok = true
            j += 1
            continue
        }
        break
        j += 1
    }
    return (j, ok)
}

// IsBlank returns true if the given string is all space characters.
export function is_blank(bs: [byte]) -> boolean {
    for b in bs {
        if not is_space(b) {
            return false
        }
    }
    return true
}

// VisualizeSpaces visualize invisible space characters.
export function visualize_spaces(mutable bs: [byte]) -> [byte] {
    bs = bytes::replace(bs, (" " as [byte]), ("[SPACE]" as [byte]), -1)
    bs = bytes::replace(bs, ("\t" as [byte]), ("[TAB]" as [byte]), -1)
    bs = bytes::replace(bs, ("\n" as [byte]), ("[NEWLINE]\n" as [byte]), -1)
    bs = bytes::replace(bs, ("\r" as [byte]), ("[CR]" as [byte]), -1)
    bs = bytes::replace(bs, ("\v" as [byte]), ("[VTAB]" as [byte]), -1)
    bs = bytes::replace(bs, ("\x00" as [byte]), ("[NUL]" as [byte]), -1)
    bs = bytes::replace(bs, ("\ufffd" as [byte]), ("[U+FFFD]" as [byte]), -1)
    return bs
}

// TabWidth calculates actual width of a tab at the given position.
export function tab_width(current_pos: integer) -> integer {
    return 4 - (current_pos % 4)
}

// IndentPosition searches an indent position with the given width for the given line.
// If the line contains tab characters, paddings may be not zero.
// currentPos==0 and width==2:
//
//     position: 0    1
//               [TAB]aaaa
//     width:    1234 5678
//
// width=2 is in the tab character. In this case, IndentPosition returns
// (pos=1, padding=2)
export function indent_position(bs: [byte], current_pos: integer, width: integer) -> (integer, integer) {
    return indent_position_padding(bs, current_pos, 0, width)
}

// IndentPositionPadding searches an indent position with the given width for the given line.
// This function is mostly same as IndentPosition except this function
// takes account into additional paddings.
export function indent_position_padding(bs: [byte], current_pos: integer, paddingv: integer, width: integer) -> (integer, integer) {
    if width == 0 {
        return (0, paddingv)
    }
    let mutable w = 0
    let mutable i = 0
    let l = bs.length()
    while i < l {
        if (bs[i] == '\t') and (w < width) {
            w += tab_width(current_pos + w)
        } else if (bs[i] == ' ') and (w < width) {
            w += 1
        } else {
            break
        }
        i += 1
    }
    if w >= width {
        return (i - paddingv, w - width)
    }
    return (-1, -1)
}

// DedentPosition dedents lines by the given width.
//
// Deprecated: This function has bugs. Use util.IndentPositionPadding and util.FirstNonSpacePosition.
export function dedent_position(bs: [byte], current_pos: integer, width: integer) -> (integer, integer) {
    if width == 0 {
        return (0, 0)
    }
    let mutable w = 0
    let l = bs.length()
    let mutable i = 0
    while i < l {
        if bs[i] == '\t' {
            w += tab_width(current_pos + w)
        } else if bs[i] == ' ' {
            w += 1
        } else {
            break
        }
        i += 1
    }
    if w >= width {
        return (i, w - width)
    }
    return (i, 0)
}

// DedentPositionPadding dedents lines by the given width.
// This function is mostly same as DedentPosition except this function
// takes account into additional paddings.
//
// Deprecated: This function has bugs. Use util.IndentPositionPadding and util.FirstNonSpacePosition.
export function dedent_position_padding(bs: [byte], current_pos: integer, paddingv: integer, width: integer) -> (integer, integer) {
    if width == 0 {
        return (0, paddingv)
    }
    let mutable w = 0
    let mutable i = 0
    let l = bs.length()
    while i < l {
        if bs[i] == '\t' {
            w += tab_width(current_pos + w)
        } else if bs[i] == ' ' {
            w += 1
        } else {
            break
        }
        i += 1
    }
    if w >= width {
        return (i - paddingv, w - width)
    }
    return (i - paddingv, 0)
}

// IndentWidth calculate an indent width for the given line.
export function indent_width(bs: [byte], current_pos: integer) -> (integer, integer) {
    let mutable width: integer = 0
    _ = width
    let mutable pos: integer = 0
    _ = pos
    let l = bs.length()
    {
        let mutable i = 0
        while i < l {
            let b = bs[i]
            if b == ' ' {
                width += 1
                pos += 1
            } else if b == '\t' {
                width += tab_width(current_pos + width)
                pos += 1
            } else {
                break
            }
            i += 1
        }
    }
    return (width, pos)
}

// FirstNonSpacePosition returns a position line that is a first nonspace
// character.
export function first_non_space_position(bs: [byte]) -> integer {
    let mutable i = 0
    while i < bs.length() {
        let c = bs[i]
        if (c == ' ') or (c == '\t') {
            i += 1
            continue
        }
        if c == '\n' {
            return -1
        }
        return i
        i += 1
    }
    return -1
}

// FindClosure returns a position that closes the given opener.
// If codeSpan is set true, it ignores characters in code spans.
// If allowNesting is set true, closures correspond to nested opener will be
// ignored.
//
// Deprecated: This function can not handle newlines. Many elements
// can be existed over multiple lines(e.g. link labels).
// Use text.Reader.FindClosure.
export function find_closure(bs: [byte], opener: byte, closure: byte, code_span: boolean, allow_nesting: boolean) -> integer {
    let mutable i = 0
    let mutable opened = 1
    let mutable code_span_opener = 0
    while i < bs.length() {
        let c = bs[i]
        if code_span and (code_span_opener != 0) and (c == '`') {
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
        } else if (code_span_opener == 0) and (c == '\\') and (i < (bs.length() - 1)) and is_punct(bs[i + 1]) {
            i += 2
            continue
        } else if code_span and (code_span_opener == 0) and (c == '`') {
            while i < bs.length() {
                if bs[i] == '`' {
                    code_span_opener += 1
                } else {
                    i -= 1
                    break
                }
                i += 1
            }
        } else if (code_span and (code_span_opener == 0)) or not code_span {
            if c == closure {
                opened -= 1
                if opened == 0 {
                    return i
                }
            } else if c == opener {
                if not allow_nesting {
                    return -1
                }
                opened += 1
            }
        }
        i += 1
    }
    return -1
}

// TrimLeft trims characters in the given s from head of the source.
// bytes.TrimLeft offers same functionalities, but bytes.TrimLeft
// allocates new buffer for the result.
export function trim_left(source: [byte], b: [byte]) -> [byte] {
    let mutable i = 0
    while i < source.length() {
        let c = source[i]
        let mutable found = false
        {
            let mutable j = 0
            while j < b.length() {
                if c == b[j] {
                    found = true
                    break
                }
                j += 1
            }
        }
        if not found {
            break
        }
        i += 1
    }
    return source[i..]
}

// TrimRight trims characters in the given s from tail of the source.
export function trim_right(source: [byte], b: [byte]) -> [byte] {
    let mutable i = source.length() - 1
    while i >= 0 {
        let c = source[i]
        let mutable found = false
        {
            let mutable j = 0
            while j < b.length() {
                if c == b[j] {
                    found = true
                    break
                }
                j += 1
            }
        }
        if not found {
            break
        }
        i -= 1
    }
    return source[..<i + 1]
}

// TrimLeftLength returns a length of leading specified characters.
export function trim_left_length(source: [byte], s: [byte]) -> integer {
    return source.length() - trim_left(source, s).length()
}

// TrimRightLength returns a length of trailing specified characters.
export function trim_right_length(source: [byte], s: [byte]) -> integer {
    return source.length() - trim_right(source, s).length()
}

// TrimLeftSpaceLength returns a length of leading space characters.
export function trim_left_space_length(source: [byte]) -> integer {
    let mutable i = 0
    while i < source.length() {
        if not is_space(source[i]) {
            break
        }
        i += 1
    }
    return i
}

// TrimRightSpaceLength returns a length of trailing space characters.
export function trim_right_space_length(source: [byte]) -> integer {
    let l = source.length()
    let mutable i = l - 1
    while i >= 0 {
        if not is_space(source[i]) {
            break
        }
        i -= 1
    }
    if i < 0 {
        return l
    }
    return l - 1 - i
}

// TrimLeftSpace returns a subslice of the given string by slicing off all leading
// space characters.
export function trim_left_space(source: [byte]) -> [byte] {
    return trim_left(source, spaces)
}

// TrimRightSpace returns a subslice of the given string by slicing off all trailing
// space characters.
export function trim_right_space(source: [byte]) -> [byte] {
    return trim_right(source, spaces)
}

// DoFullUnicodeCaseFolding performs full unicode case folding to given bytes.
export function do_full_unicode_case_folding(v: [byte]) -> [byte] {
    let mutable rbuf: [byte] = nil
    let cob = new_copy_on_write_buffer(v)
    let mutable n = 0
    {
        let mutable i = 0
        while i < v.length() {
            let c = v[i]
            if c < 0xb5 {
                if (c >= 0x41) and (c <= 0x5a) {
                    cob.write(v[n..<i])
                    cob.write_byte(c + 32)
                    n = i + 1
                }
                i += 1
                continue
            }
            if not utf8::rune_start(c) {
                i += 1
                continue
            }
            let (r, length) = utf8::decode_rune(v[i..])
            if r == utf8::RUNE_ERROR {
                i += 1
                continue
            }
            let (folded, ok) = unicode_case_foldings[r]
            if not ok {
                i += 1
                continue
            }
            cob.write(v[n..<i])
            if rbuf == nil {
                rbuf = ([byte])::with_length(4)
            }
            for f in folded {
                let l = utf8::encode_rune(rbuf, f)
                cob.write(rbuf[..<l])
            }
            i += length - 1
            n = i + 1
            i += 1
        }
    }
    if cob.is_copied() {
        cob.write(v[n..])
    }
    return cob.bytes()
}

// ReplaceSpaces replaces sequence of spaces with the given repl.
export function replace_spaces(source: [byte], repl: byte) -> [byte] {
    let mutable ret: [byte] = nil
    let mutable start = -1
    for (i, c) in source {
        let iss = is_space(c)
        if (start < 0) and iss {
            start = i
            continue
        } else if (start >= 0) and iss {
            continue
        } else if start >= 0 {
            if ret == nil {
                ret = ([byte])::with_capacity(source.length())
                ret = ret.extend(source[..<start])
            }
            ret = ret.appending(repl)
            start = -1
        }
        if ret != nil {
            ret = ret.appending(c)
        }
    }
    if (start >= 0) and (ret != nil) {
        ret = ret.appending(repl)
    }
    if ret == nil {
        return source
    }
    return ret
}

// ToRune decode given bytes start at pos and returns a rune.
export function to_rune(source: [byte], pos: integer) -> character {
    let mutable i = pos
    while i >= 0 {
        if utf8::rune_start(source[i]) {
            break
        }
        i -= 1
    }
    let (r, _) = utf8::decode_rune(source[i..])
    return r
}

// ToValidRune returns 0xFFFD if the given rune is invalid, otherwise v.
export function to_valid_rune(v: character) -> character {
    if (v == 0) or not utf8::valid_rune(v) {
        return (0xFFFD as character)
    }
    return v
}

// ToLinkReference converts given bytes into a valid link reference string.
// ToLinkReference performs unicode case folding, trims leading and trailing spaces,  converts into lower
// case and replace spaces with a single space character.
export function to_link_reference(mutable v: [byte]) -> string {
    v = trim_left_space(v)
    v = trim_right_space(v)
    v = do_full_unicode_case_folding(v)
    return (replace_spaces(v, ' ') as string)
}

let html_escape_table = ([[byte]; 256]) { nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, ("&quot;" as [byte]), nil, nil, nil, ("&amp;" as [byte]), nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, ("&lt;" as [byte]), nil, ("&gt;" as [byte]), nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil }

// EscapeHTMLByte returns HTML escaped bytes if the given byte should be escaped,
// otherwise nil.
export function escape_html_byte(b: byte) -> [byte] {
    return html_escape_table[b]
}

// EscapeHTML escapes characters that should be escaped in HTML text.
export function escape_html(v: [byte]) -> [byte] {
    let cob = new_copy_on_write_buffer(v)
    let mutable n = 0
    {
        let mutable i = 0
        while i < v.length() {
            let c = v[i]
            let escaped = html_escape_table[c]
            if escaped != nil {
                cob.write(v[n..<i])
                cob.write(escaped)
                n = i + 1
            }
            i += 1
        }
    }
    if cob.is_copied() {
        cob.write(v[n..])
    }
    return cob.bytes()
}

// UnescapePunctuations unescapes blackslash escaped punctuations.
export function unescape_punctuations(source: [byte]) -> [byte] {
    let cob = new_copy_on_write_buffer(source)
    let limit = source.length()
    let mutable n = 0
    {
        let mutable i = 0
        while i < limit {
            let c = source[i]
            if (i < (limit - 1)) and (c == '\\') and is_punct(source[i + 1]) {
                cob.write(source[n..<i])
                cob.write_byte(source[i + 1])
                i += 2
                n = i
                continue
            }
            i += 1
        }
    }
    if cob.is_copied() {
        cob.write(source[n..])
    }
    return cob.bytes()
}

// ResolveNumericReferences resolve numeric references like '&#1234;" .
export function resolve_numeric_references(source: [byte]) -> [byte] {
    let cob = new_copy_on_write_buffer(source)
    let buf = ([byte])::with_length_and_capacity(6, 6)
    let limit = source.length()
    let mutable ok = false
    let mutable n = 0
    {
        let mutable i = 0
        while i < limit {
            if source[i] == '&' {
                let pos = i
                let next = i + 1
                if (next < limit) and (source[next] == '#') {
                    let nnext = next + 1
                    if nnext < limit {
                        let nc = source[nnext]
                        if ((nnext < limit) and (nc == 'x')) or (nc == 'X') {
                            let start = nnext + 1
                            (i, ok) = read_while(source, ([integer; 2]) { start, limit }, is_hex_decimal)
                            if ok and (i < limit) and (source[i] == ';') {
                                let (v, _) = strconv::parse_uint(bytes_to_read_only_string(source[start..<i]), 16, 32)
                                cob.write(source[n..<pos])
                                n = i + 1
                                let rune_size = utf8::encode_rune(buf, to_valid_rune((v as character)))
                                cob.write(buf[..<rune_size])
                                i += 1
                                continue
                            }
                        } else if (nc >= '0') and (nc <= '9') {
                            let start_1 = nnext
                            (i, ok) = read_while(source, ([integer; 2]) { start_1, limit }, is_numeric)
                            if ok and (i < limit) and ((i - start_1) < 8) and (source[i] == ';') {
                                let (v_1, _) = strconv::parse_uint(bytes_to_read_only_string(source[start_1..<i]), 0, 32)
                                cob.write(source[n..<pos])
                                n = i + 1
                                let rune_size_1 = utf8::encode_rune(buf, to_valid_rune((v_1 as character)))
                                cob.write(buf[..<rune_size_1])
                                i += 1
                                continue
                            }
                        }
                    }
                }
                i = next - 1
            }
            i += 1
        }
    }
    if cob.is_copied() {
        cob.write(source[n..])
    }
    return cob.bytes()
}

// ResolveEntityNames resolve entity references like '&ouml;" .
export function resolve_entity_names(source: [byte]) -> [byte] {
    let cob = new_copy_on_write_buffer(source)
    let limit = source.length()
    let mutable ok = false
    let mutable n = 0
    {
        let mutable i = 0
        while i < limit {
            if source[i] == '&' {
                let pos = i
                let next = i + 1
                if not ((next < limit) and (source[next] == '#')) {
                    let start = next
                    (i, ok) = read_while(source, ([integer; 2]) { start, limit }, is_alpha_numeric)
                    if ok and (i < limit) and (source[i] == ';') {
                        let name = bytes_to_read_only_string(source[start..<i])
                        let (entity, mutable ok_1) = look_up_html5_entity_by_name(name)
                        if ok_1 {
                            cob.write(source[n..<pos])
                            n = i + 1
                            cob.write(entity.characters)
                            i += 1
                            continue
                        }
                    }
                }
                i = next - 1
            }
            i += 1
        }
    }
    if cob.is_copied() {
        cob.write(source[n..])
    }
    return cob.bytes()
}

let html_space = ("%20" as [byte])

// URLEscape escape the given URL.
// If resolveReference is set true:
//   1. unescape punctuations
//   2. resolve numeric references
//   3. resolve entity references
//
// URL encoded values (%xx) are kept as is.
export function url_escape(mutable v: [byte], resolve_reference: boolean) -> [byte] {
    if resolve_reference {
        v = unescape_punctuations(v)
        v = resolve_numeric_references(v)
        v = resolve_entity_names(v)
    }
    let cob = new_copy_on_write_buffer(v)
    let limit = v.length()
    let mutable n = 0
    {
        let mutable i = 0
        while i < limit {
            let c = v[i]
            if url_escape_table[c] == 1 {
                i += 1
                continue
            }
            if (c == '%') and ((i + 2) < limit) and is_hex_decimal(v[i + 1]) and is_hex_decimal(v[i + 1]) {
                i += 3
                continue
            }
            let mutable u8len = utf8len_table[c]
            if u8len == 99 {
                i += 1
                continue
            }
            if c == ' ' {
                cob.write(v[n..<i])
                cob.write(html_space)
                i += 1
                n = i
                continue
            }
            if (u8len as integer) > v.length() {
                u8len = ((v.length() - 1) as int8)
            }
            if u8len == 0 {
                i += 1
                n = i
                continue
            }
            cob.write(v[n..<i])
            let stop = i + (u8len as integer)
            if stop > v.length() {
                i += 1
                n = i
                continue
            }
            cob.write(string_to_read_only_bytes(url::query_escape((v[i..<stop] as string))))
            i += (u8len as integer)
            n = i
        }
    }
    if cob.is_copied() and (n < limit) {
        cob.write(v[n..])
    }
    return cob.bytes()
}

// FindURLIndex returns a stop index value if the given bytes seem an URL.
// This function is equivalent to [A-Za-z][A-Za-z0-9.+-]{1,31}:[^<>\x00-\x20]* .
export function find_url_index(b: [byte]) -> integer {
    let mutable i = 0
    if not ((b.length() > 0) and ((url_table[b[i]] & 7) == 7)) {
        return -1
    }
    i += 1
    while i < b.length() {
        let c = b[i]
        if (url_table[c] & 4) != 4 {
            break
        }
        i += 1
    }
    if (i == 1) or (i > 33) or (i >= b.length()) {
        return -1
    }
    if b[i] != ':' {
        return -1
    }
    i += 1
    while i < b.length() {
        let c_1 = b[i]
        if (url_table[c_1] & 1) != 1 {
            break
        }
        i += 1
    }
    return i
}

let email_domain_regexp = regexp::must_compile("^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*")

// FindEmailIndex returns a stop index value if the given bytes seem an email address.
export function find_email_index(b: [byte]) -> integer {
    let mutable i = 0
    while i < b.length() {
        let c = b[i]
        if (email_table[c] & 1) != 1 {
            break
        }
        i += 1
    }
    if i == 0 {
        return -1
    }
    if (i >= b.length()) or (b[i] != '@') {
        return -1
    }
    i += 1
    if i >= b.length() {
        return -1
    }
    let match = email_domain_regexp.find_submatch_index(b[i..])
    if match == nil {
        return -1
    }
    return i + match[1]
}

let spaces = (" \t\n\x0b\x0c\x0d" as [byte])

let space_table = ([int8; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

let punct_table = ([int8; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

// a-zA-Z0-9, ;/?:@&=+$,-_.!~*'()#
let url_escape_table = ([int8; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

let utf8len_table = ([int8; 256]) { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 99, 99, 99, 99, 99, 99, 99, 99 }

let url_table = ([uint8; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 5, 1, 5, 5, 1, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 1, 1, 0, 1, 0, 1, 1, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 1, 1, 1, 1, 1, 1, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }

let email_table = ([uint8; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1, 1, 1, 1, 0, 0, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 0, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

// UTF8Len returns a byte length of the utf-8 character.
export function utf8_len(b: byte) -> int8 {
    return utf8len_table[b]
}

// IsPunct returns true if the given character is a punctuation, otherwise false.
export function is_punct(c: byte) -> boolean {
    return punct_table[c] == 1
}

// IsPunctRune returns true if the given rune is a punctuation, otherwise false.
export function is_punct_rune(r: character) -> boolean {
    return (((r as int32) <= 256) and is_punct((r as byte))) or unicode::is_punct(r)
}

// IsSpace returns true if the given character is a space, otherwise false.
export function is_space(c: byte) -> boolean {
    return space_table[c] == 1
}

// IsSpaceRune returns true if the given rune is a space, otherwise false.
export function is_space_rune(r: character) -> boolean {
    return (((r as int32) <= 256) and is_space((r as byte))) or unicode::is_space(r)
}

// IsNumeric returns true if the given character is a numeric, otherwise false.
export function is_numeric(c: byte) -> boolean {
    return (c >= '0') and (c <= '9')
}

// IsHexDecimal returns true if the given character is a hexdecimal, otherwise false.
export function is_hex_decimal(c: byte) -> boolean {
    return ((c >= '0') and (c <= '9')) or ((c >= 'a') and (c <= 'f')) or ((c >= 'A') and (c <= 'F'))
}

// IsAlphaNumeric returns true if the given character is a alphabet or a numeric, otherwise false.
export function is_alpha_numeric(c: byte) -> boolean {
    return ((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z')) or ((c >= '0') and (c <= '9'))
}

// IsEastAsianWideRune returns trhe if the given rune is an east asian wide character, otherwise false.
export function is_east_asian_wide_rune(r: character) -> boolean {
    return unicode::is(unicode::hiragana, r) or unicode::is(unicode::katakana, r) or unicode::is(unicode::han, r) or unicode::is(unicode::lm, r) or unicode::is(unicode::hangul, r)
}

// A BufWriter is a subset of the bufio.Writer .
export interface BufWriter extends io::Writer {
    function available() -> integer
    function buffered() -> integer
    function flush() -> Error
    function write_byte(c: byte) -> Error
    function write_rune(r: character) -> (integer, Error)
    function write_string(s: string) -> (integer, Error)
}

// A PrioritizedValue struct holds pair of an arbitrary value and a priority.
export struct PrioritizedValue {
    export value: any `json:"Value" xml:"Value,xdefault"`,
    export priority: integer `json:"Priority" xml:"Priority,xdefault"`,
}

// PrioritizedSlice is a slice of the PrioritizedValues
export type PrioritizedSlice = [PrioritizedValue]

// Sort sorts the PrioritizedSlice in ascending order.
export function (s: PrioritizedSlice).sort() {
    sort::slice(s, function(i: integer, j: integer) -> boolean {
        return s[i].priority < s[j].priority
    })
}

// Remove removes the given value from this slice.
export function (s: PrioritizedSlice).remove(v: any) -> PrioritizedSlice {
    let mutable i = 0
    let mutable found = false
    while i < s.length() {
        if s[i].value == v {
            found = true
            break
        }
        i += 1
    }
    if not found {
        return s
    }
    return s[..<i].extend(s[i + 1..])
}

// Prioritized returns a new PrioritizedValue.
export function prioritized(v: any, priority: integer) -> PrioritizedValue {
    return PrioritizedValue { value: v, priority: priority }
}

function bytes_hash(b: [byte]) -> uint64 {
    let mutable hash: uint64 = 5381
    for c in b {
        hash = ((hash << 5) + hash) + (c as uint64)
    }
    return hash
}

// BytesFilter is a efficient data structure for checking whether bytes exist or not.
// BytesFilter is thread-safe.
export interface BytesFilter {
    function add([byte])
    function contains([byte]) -> boolean
    function extend([[byte]]...) -> BytesFilter
}

struct BytesFilter_1 {
    chars: [uint8; 256],
    threshold: integer,
    slots: [[[byte]]],
}

// NewBytesFilter returns a new BytesFilter.
export function new_bytes_filter(elements: [[byte]]...) -> BytesFilter {
    let s = &BytesFilter_1 { threshold: 3, slots: ([[[byte]]])::with_length(64) }
    for element in elements {
        s.add(element)
    }
    return s
}

export function (mutable s: &BytesFilter_1).add(b: [byte]) {
    let l = b.length()
    let mutable m = s.threshold
    if l < s.threshold {
        m = l
    }
    {
        let mutable i = 0
        while i < m {
            s.chars[b[i]] |= 1 << (i as uint8)
            i += 1
        }
    }
    let h = bytes_hash(b) % (s.slots.length() as uint64)
    let mutable slot = s.slots[h]
    if slot == nil {
        slot = ([[byte]])::with_length(0)
    }
    s.slots[h] = slot.appending(b)
}

export function (s: &BytesFilter_1).extend(bs: [[byte]]...) -> BytesFilter {
    let mutable new_filter = assert_as<&BytesFilter_1>(new_bytes_filter())
    new_filter.chars = s.chars
    new_filter.threshold = s.threshold
    for (k, v) in s.slots {
        let new_slot = ([[byte]])::with_length(v.length())
        new_slot.copy_from(v)
        new_filter.slots[k] = v
    }
    for b in bs {
        new_filter.add(b)
    }
    return new_filter
}

export function (s: &BytesFilter_1).contains(b: [byte]) -> boolean {
    let l = b.length()
    let mutable m = s.threshold
    if l < s.threshold {
        m = l
    }
    {
        let mutable i = 0
        while i < m {
            if (s.chars[b[i]] & (1 << (i as uint8))) == 0 {
                return false
            }
            i += 1
        }
    }
    let h = bytes_hash(b) % (s.slots.length() as uint64)
    let slot = s.slots[h]
    if (slot == nil) or (slot.length() == 0) {
        return false
    }
    for element in slot {
        if bytes::equal(element, b) {
            return true
        }
    }
    return false
}
