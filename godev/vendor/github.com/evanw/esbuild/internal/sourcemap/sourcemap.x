module sourcemap

import bytes
import unicode.utf8
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/logger"

export struct Mapping {
    export generated_line: int32 `json:"GeneratedLine" xml:"GeneratedLine,xdefault"`,
    export generated_column: int32 `json:"GeneratedColumn" xml:"GeneratedColumn,xdefault"`,
    export source_index: int32 `json:"SourceIndex" xml:"SourceIndex,xdefault"`,
    export original_line: int32 `json:"OriginalLine" xml:"OriginalLine,xdefault"`,
    export original_column: int32 `json:"OriginalColumn" xml:"OriginalColumn,xdefault"`,
    export original_name: ast::Index32 `json:"OriginalName" xml:"OriginalName,xdefault"`,
}

export struct SourceMap {
    export sources: [string] `json:"Sources" xml:"Sources,xdefault"`,
    export sources_content: [SourceContent] `json:"SourcesContent" xml:"SourcesContent,xdefault"`,
    export mappings: [Mapping] `json:"Mappings" xml:"Mappings,xdefault"`,
    export names: [string] `json:"Names" xml:"Names,xdefault"`,
}

export struct SourceContent {
    export quoted: string `json:"Quoted" xml:"Quoted,xdefault"`,
    export value: [uint16] `json:"Value" xml:"Value,xdefault"`,
}

export function (sm: &SourceMap).find(line: int32, column: int32) -> &Mapping {
    let mappings = sm.mappings
    let mutable count = mappings.length()
    let mutable index = 0
    while count > 0 {
        let step = count / 2
        let i = index + step
        let mapping = mappings[i]
        if (mapping.generated_line < line) or ((mapping.generated_line == line) and (mapping.generated_column <= column)) {
            index = i + 1
            count -= step + 1
        } else {
            count = step
        }
    }
    if index > 0 {
        let mapping_1 = &mappings[index - 1]
        if mapping_1.generated_line == line {
            return mapping_1
        }
    }
    return nil
}

let base64 = ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" as [byte])

// A single base 64 digit can contain 6 bits of data. For the base 64 variable
// length quantities we use in the source map spec, the first bit is the sign,
// the next four bits are the actual value, and the 6th bit is the continuation
// bit. The continuation bit tells us whether there are more digits in this
// value following this digit.
//
//	Continuation
//	|    Sign
//	|    |
//	V    V
//	101011
function encode_vlq(mutable encoded: [byte], value: integer) -> [byte] {
    let mutable vlq: integer = 0
    if value < 0 {
        vlq = ((-value) << 1) | 1
    } else {
        vlq = value << 1
    }
    if (vlq >> 5) == 0 {
        let mutable digit = vlq & 31
        encoded = encoded.appending(base64[digit])
        return encoded
    }
    loop {
        let mutable digit_1 = vlq & 31
        vlq >>= 5
        if vlq != 0 {
            digit_1 |= 32
        }
        encoded = encoded.appending(base64[digit_1])
        if vlq == 0 {
            break
        }
    }
    return encoded
}

export function decode_vlq(encoded: [byte], mutable start: integer) -> (integer, integer) {
    let mutable shift = 0
    let mutable vlq = 0
    loop {
        let index = bytes::index_byte(base64, encoded[start])
        if index < 0 {
            break
        }
        vlq |= (index & 31) << shift
        start += 1
        shift += 5
        if (index & 32) == 0 {
            break
        }
    }
    let mutable value = vlq >> 1
    if (vlq & 1) != 0 {
        value = -value
    }
    return (value, start)
}

export function decode_vlqutf16(encoded: [uint16]) -> (int32, integer, boolean) {
    let n = encoded.length()
    if n == 0 {
        return (0, 0, false)
    }
    let mutable current = 0
    let mutable shift = 0
    let mutable vlq: int32 = 0
    loop {
        if current >= n {
            return (0, 0, false)
        }
        let index = (bytes::index_byte(base64, (encoded[current] as byte)) as int32)
        if index < 0 {
            return (0, 0, false)
        }
        vlq |= (index & 31) << shift
        current += 1
        shift += 5
        if (index & 32) == 0 {
            break
        }
    }
    let mutable value = vlq >> 1
    if (vlq & 1) != 0 {
        value = -value
    }
    return (value, current, true)
}

export struct LineColumnOffset {
    export lines: integer `json:"Lines" xml:"Lines,xdefault"`,
    export columns: integer `json:"Columns" xml:"Columns,xdefault"`,
}

export function (a: LineColumnOffset).comes_before(b: LineColumnOffset) -> boolean {
    return (a.lines < b.lines) or ((a.lines == b.lines) and (a.columns < b.columns))
}

export function (mutable a: &LineColumnOffset).add(b: LineColumnOffset) {
    if b.lines == 0 {
        a.columns += b.columns
    } else {
        a.lines += b.lines
        a.columns = b.columns
    }
}

export function (mutable offset: &LineColumnOffset).advance_bytes(mutable bytes_1: [byte]) {
    let mutable columns = offset.columns
    while bytes_1.length() > 0 {
        let (c, width) = utf8::decode_rune(bytes_1)
        bytes_1 = bytes_1[width..]
        when c is {
            '\r' | '\n' | '\u2028' | '\u2029' => {
                if (c == '\r') and (bytes_1.length() > 0) and (bytes_1[0] == '\n') {
                    columns += 1
                    continue
                }
                offset.lines += 1
                columns = 0
            }
            _ => {
                if c <= 0xFFFF {
                    columns += 1
                } else {
                    columns += 2
                }
            }
        }
    }
    offset.columns = columns
}

export function (mutable offset: &LineColumnOffset).advance_string(text: string) {
    let mutable columns = offset.columns
    for (i, c) in text {
        when c is {
            '\r' | '\n' | '\u2028' | '\u2029' => {
                if (c == '\r') and ((i + 1) < text.length()) and (text[i + 1] == '\n') {
                    columns += 1
                    continue
                }
                offset.lines += 1
                columns = 0
            }
            _ => {
                if c <= 0xFFFF {
                    columns += 1
                } else {
                    columns += 2
                }
            }
        }
    }
    offset.columns = columns
}

export struct SourceMapPieces {
    export prefix: [byte] `json:"Prefix" xml:"Prefix,xdefault"`,
    export mappings: [byte] `json:"Mappings" xml:"Mappings,xdefault"`,
    export suffix: [byte] `json:"Suffix" xml:"Suffix,xdefault"`,
}

export function (pieces: SourceMapPieces).has_content() -> boolean {
    return (pieces.prefix.length() + pieces.mappings.length() + pieces.suffix.length()) > 0
}

export struct SourceMapShift {
    export before: LineColumnOffset `json:"Before" xml:"Before,xdefault"`,
    export after: LineColumnOffset `json:"After" xml:"After,xdefault"`,
}

export function (pieces: SourceMapPieces).finalize(mutable shifts: [SourceMapShift]) -> [byte] {
    if shifts.length() == 1 {
        let mutable bytes_1 = pieces.prefix
        let min_cap = bytes_1.length() + pieces.mappings.length() + pieces.suffix.length()
        if bytes_1.capacity() < min_cap {
            bytes_1 = ([byte])::with_capacity(min_cap).extend(bytes_1)
        }
        bytes_1 = bytes_1.extend(pieces.mappings)
        bytes_1 = bytes_1.extend(pieces.suffix)
        return bytes_1
    }
    let mutable start_of_run = 0
    let mutable current = 0
    let mutable generated = LineColumnOffset {}
    let mutable prev_shift_column_delta = 0
    let j = helpers::Joiner {}
    j.add_bytes(pieces.prefix)
    while current < pieces.mappings.length() {
        if pieces.mappings[current] == ';' {
            generated.lines += 1
            generated.columns = 0
            prev_shift_column_delta = 0
            current += 1
            continue
        }
        let potential_end_of_run = current
        let (generated_column_delta, next) = decode_vlq(pieces.mappings, current)
        generated.columns += generated_column_delta
        current = next
        let potential_start_of_run = current
        (_, current) = decode_vlq(pieces.mappings, current)
        (_, current) = decode_vlq(pieces.mappings, current)
        (_, current) = decode_vlq(pieces.mappings, current)
        if current < pieces.mappings.length() {
            {
                let c = pieces.mappings[current]
                if (c != ',') and (c != ';') {
                    (_, current) = decode_vlq(pieces.mappings, current)
                }
            }
        }
        if (current < pieces.mappings.length()) and (pieces.mappings[current] == ',') {
            current += 1
        }
        let mutable did_cross_boundary = false
        while (shifts.length() > 1) and shifts[1].before.comes_before(generated) {
            shifts = shifts[1..]
            did_cross_boundary = true
        }
        if not did_cross_boundary {
            continue
        }
        let shift = shifts[0]
        if shift.after.lines != generated.lines {
            continue
        }
        j.add_bytes(pieces.mappings[start_of_run..<potential_end_of_run])
        if shift.before.lines != shift.after.lines {
            panic("Unexpected line change when shifting source maps")
        }
        let shift_column_delta = shift.after.columns - shift.before.columns
        j.add_bytes(encode_vlq(nil, (generated_column_delta + shift_column_delta) - prev_shift_column_delta))
        prev_shift_column_delta = shift_column_delta
        start_of_run = potential_start_of_run
    }
    j.add_bytes(pieces.mappings[start_of_run..])
    j.add_bytes(pieces.suffix)
    return j.done()
}

// Coordinates in source maps are stored using relative offsets for size
// reasons. When joining together chunks of a source map that were emitted
// in parallel for different parts of a file, we need to fix up the first
// segment of each chunk to be relative to the end of the previous chunk.
export struct SourceMapState {
    export generated_line: integer `json:"GeneratedLine" xml:"GeneratedLine,xdefault"`,
    export generated_column: integer `json:"GeneratedColumn" xml:"GeneratedColumn,xdefault"`,
    export source_index: integer `json:"SourceIndex" xml:"SourceIndex,xdefault"`,
    export original_line: integer `json:"OriginalLine" xml:"OriginalLine,xdefault"`,
    export original_column: integer `json:"OriginalColumn" xml:"OriginalColumn,xdefault"`,
    export original_name: integer `json:"OriginalName" xml:"OriginalName,xdefault"`,
    export has_original_name: boolean `json:"HasOriginalName" xml:"HasOriginalName,xdefault"`,
}

// Source map chunks are computed in parallel for speed. Each chunk is relative
// to the zero state instead of being relative to the end state of the previous
// chunk, since it's impossible to know the end state of the previous chunk in
// a parallel computation.
//
// After all chunks are computed, they are joined together in a second pass.
// This rewrites the first mapping in each chunk to be relative to the end
// state of the previous chunk.
export function append_source_map_chunk(j: &helpers::Joiner, mutable prev_end_state: SourceMapState, mutable start_state: SourceMapState, buffer: MappingsBuffer) {
    if start_state.generated_line != 0 {
        j.add_bytes(bytes::repeat(([byte]) { ';' }, start_state.generated_line))
        prev_end_state.generated_column = 0
    }
    let mutable semicolons = 0
    while buffer.data[semicolons] == ';' {
        semicolons += 1
    }
    if semicolons > 0 {
        j.add_bytes(buffer.data[..<semicolons])
        prev_end_state.generated_column = 0
        start_state.generated_column = 0
    }
    let (generated_column, mutable i) = decode_vlq(buffer.data, semicolons)
    let (source_index, _tmp) = decode_vlq(buffer.data, i)
    i = _tmp
    let (original_line, _tmp_1) = decode_vlq(buffer.data, i)
    i = _tmp_1
    let (original_column, _tmp_2) = decode_vlq(buffer.data, i)
    i = _tmp_2
    start_state.source_index += source_index
    start_state.generated_column += generated_column
    start_state.original_line += original_line
    start_state.original_column += original_column
    prev_end_state.has_original_name = false
    let (rewritten, _) = append_mapping_to_buffer(nil, j.last_byte(), prev_end_state, start_state)
    j.add_bytes(rewritten)
    if buffer.first_name_offset.is_valid() {
        let before = (buffer.first_name_offset.get_index() as integer)
        let (mutable original_name, after) = decode_vlq(buffer.data, before)
        original_name += start_state.original_name - prev_end_state.original_name
        j.add_bytes(buffer.data[i..<before])
        j.add_bytes(encode_vlq(nil, original_name))
        j.add_bytes(buffer.data[after..])
        return
    }
    j.add_bytes(buffer.data[i..])
}

function append_mapping_to_buffer(mutable buffer: [byte], last_byte: byte, prev_state: SourceMapState, current_state: SourceMapState) -> ([byte], ast::Index32) {
    if (last_byte != 0) and (last_byte != ';') and (last_byte != '"') {
        buffer = buffer.appending(',')
    }
    buffer = encode_vlq(buffer, current_state.generated_column - prev_state.generated_column)
    buffer = encode_vlq(buffer, current_state.source_index - prev_state.source_index)
    buffer = encode_vlq(buffer, current_state.original_line - prev_state.original_line)
    buffer = encode_vlq(buffer, current_state.original_column - prev_state.original_column)
    let mutable name_offset: ast::Index32 = ast::Index32 {}
    if current_state.has_original_name {
        name_offset = ast::make_index32((buffer.length() as uint32))
        buffer = encode_vlq(buffer, current_state.original_name - prev_state.original_name)
    }
    return (buffer, name_offset)
}

export struct LineOffsetTable {
    columns_for_non_ascii: [int32],
    byte_offset_to_first_non_ascii: int32,
    byte_offset_to_start_of_line: int32,
}

export function generate_line_offset_tables(contents: string, approximate_line_count: int32) -> [LineOffsetTable] {
    let mutable columns_for_non_ascii: [int32] = nil
    let mutable byte_offset_to_first_non_ascii = (0 as int32)
    let mutable line_byte_offset = 0
    let mutable column_byte_offset = 0
    let mutable column = (0 as int32)
    let mutable line_offset_tables = ([LineOffsetTable])::with_capacity(approximate_line_count)
    for (i, c) in contents {
        if column == 0 {
            line_byte_offset = i
        }
        if (c > 0x7F) and (columns_for_non_ascii == nil) {
            column_byte_offset = i - line_byte_offset
            byte_offset_to_first_non_ascii = (column_byte_offset as int32)
            columns_for_non_ascii = ([int32])::with_length(0)
        }
        if columns_for_non_ascii != nil {
            {
                let line_bytes_so_far = i - line_byte_offset
                while column_byte_offset <= line_bytes_so_far {
                    columns_for_non_ascii = columns_for_non_ascii.appending(column)
                    column_byte_offset += 1
                }
            }
        }
        when c is {
            '\r' | '\n' | '\u2028' | '\u2029' => {
                if (c == '\r') and ((i + 1) < contents.length()) and (contents[i + 1] == '\n') {
                    column += 1
                    continue
                }
                line_offset_tables = line_offset_tables.appending(LineOffsetTable { byte_offset_to_start_of_line: (line_byte_offset as int32), byte_offset_to_first_non_ascii: byte_offset_to_first_non_ascii, columns_for_non_ascii: columns_for_non_ascii })
                column_byte_offset = 0
                byte_offset_to_first_non_ascii = 0
                columns_for_non_ascii = nil
                column = 0
            }
            _ => {
                if c <= 0xFFFF {
                    column += 1
                } else {
                    column += 2
                }
            }
        }
    }
    if column == 0 {
        line_byte_offset = contents.length()
    }
    if columns_for_non_ascii != nil {
        {
            let line_bytes_so_far_1 = contents.length() - line_byte_offset
            while column_byte_offset <= line_bytes_so_far_1 {
                columns_for_non_ascii = columns_for_non_ascii.appending(column)
                column_byte_offset += 1
            }
        }
    }
    line_offset_tables = line_offset_tables.appending(LineOffsetTable { byte_offset_to_start_of_line: (line_byte_offset as int32), byte_offset_to_first_non_ascii: byte_offset_to_first_non_ascii, columns_for_non_ascii: columns_for_non_ascii })
    return line_offset_tables
}

export struct MappingsBuffer {
    export data: [byte] `json:"Data" xml:"Data,xdefault"`,
    export first_name_offset: ast::Index32 `json:"FirstNameOffset" xml:"FirstNameOffset,xdefault"`,
}

export struct Chunk {
    export buffer: MappingsBuffer `json:"Buffer" xml:"Buffer,xdefault"`,
    export quoted_names: [[byte]] `json:"QuotedNames" xml:"QuotedNames,xdefault"`,
    export end_state: SourceMapState `json:"EndState" xml:"EndState,xdefault"`,
    export final_generated_column: integer `json:"FinalGeneratedColumn" xml:"FinalGeneratedColumn,xdefault"`,
    export should_ignore: boolean `json:"ShouldIgnore" xml:"ShouldIgnore,xdefault"`,
}

export struct ChunkBuilder {
    input_source_map: &SourceMap,
    source_map: [byte],
    quoted_names: [[byte]],
    names_map: {string: uint32},
    line_offset_tables: [LineOffsetTable],
    prev_original_name: string,
    prev_state: SourceMapState,
    last_generated_update: integer,
    generated_column: integer,
    prev_generated_len: integer,
    prev_original_loc: logger::Loc,
    first_name_offset: ast::Index32,
    has_prev_state: boolean,
    ascii_only: boolean,
    line_starts_with_mapping: boolean,
    cover_lines_without_mappings: boolean,
}

export function make_chunk_builder(input_source_map: &SourceMap, line_offset_tables: [LineOffsetTable], ascii_only: boolean) -> ChunkBuilder {
    return ChunkBuilder { input_source_map: input_source_map, prev_original_loc: logger::Loc { start: -1 }, line_offset_tables: line_offset_tables, ascii_only: ascii_only, names_map: ({string: uint32})::new(), cover_lines_without_mappings: input_source_map == nil }
}

export function (mutable b: &ChunkBuilder).add_source_mapping(original_loc: logger::Loc, original_name: string, output: [byte]) {
    if (original_loc == b.prev_original_loc) and ((b.prev_generated_len == output.length()) or (b.prev_original_name == original_name)) {
        return
    }
    b.prev_original_loc = original_loc
    b.prev_generated_len = output.length()
    b.prev_original_name = original_name
    let line_offset_tables = b.line_offset_tables
    let mutable count = line_offset_tables.length()
    let mutable original_line = 0
    while count > 0 {
        let step = count / 2
        let i = original_line + step
        if line_offset_tables[i].byte_offset_to_start_of_line <= original_loc.start {
            original_line = i + 1
            count = count - step - 1
        } else {
            count = step
        }
    }
    original_line -= 1
    let line = &line_offset_tables[original_line]
    let mutable original_column = ((original_loc.start - line.byte_offset_to_start_of_line) as integer)
    if (line.columns_for_non_ascii != nil) and (original_column >= (line.byte_offset_to_first_non_ascii as integer)) {
        original_column = (line.columns_for_non_ascii[original_column - (line.byte_offset_to_first_non_ascii as integer)] as integer)
    }
    b.update_generated_line_and_column(output)
    if b.cover_lines_without_mappings and not b.line_starts_with_mapping and (b.generated_column > 0) and b.has_prev_state {
        b.append_mapping_without_remapping(SourceMapState { generated_line: b.prev_state.generated_line, generated_column: 0, source_index: b.prev_state.source_index, original_line: b.prev_state.original_line, original_column: b.prev_state.original_column })
    }
    b.append_mapping(original_name, SourceMapState { generated_line: b.prev_state.generated_line, generated_column: b.generated_column, original_line: original_line, original_column: original_column })
    b.line_starts_with_mapping = true
}

export function (b: &ChunkBuilder).generate_chunk(output: [byte]) -> Chunk {
    b.update_generated_line_and_column(output)
    let mutable should_ignore = true
    for c in b.source_map {
        if c != ';' {
            should_ignore = false
            break
        }
    }
    return Chunk { buffer: MappingsBuffer { data: b.source_map, first_name_offset: b.first_name_offset }, quoted_names: b.quoted_names, end_state: b.prev_state, final_generated_column: b.generated_column, should_ignore: should_ignore }
}

// Scan over the printed text since the last source mapping and update the
// generated line and column numbers
function (mutable b: &ChunkBuilder).update_generated_line_and_column(output: [byte]) {
    for (i, c) in (output[b.last_generated_update..] as string) {
        when c is {
            '\r' | '\n' | '\u2028' | '\u2029' => {
                if c == '\r' {
                    let newline_check = b.last_generated_update + i + 1
                    if (newline_check < output.length()) and (output[newline_check] == '\n') {
                        continue
                    }
                }
                if b.cover_lines_without_mappings and not b.line_starts_with_mapping and b.has_prev_state {
                    b.append_mapping_without_remapping(SourceMapState { generated_line: b.prev_state.generated_line, generated_column: 0, source_index: b.prev_state.source_index, original_line: b.prev_state.original_line, original_column: b.prev_state.original_column })
                }
                b.prev_state.generated_line += 1
                b.prev_state.generated_column = 0
                b.generated_column = 0
                b.source_map = b.source_map.appending(';')
                b.line_starts_with_mapping = false
            }
            _ => {
                if c <= 0xFFFF {
                    b.generated_column += 1
                } else {
                    b.generated_column += 2
                }
            }
        }
    }
    b.last_generated_update = output.length()
}

function (mutable b: &ChunkBuilder).append_mapping(mutable original_name: string, mutable current_state: SourceMapState) {
    if b.input_source_map != nil {
        let mapping = b.input_source_map.find((current_state.original_line as int32), (current_state.original_column as int32))
        if mapping == nil {
            return
        }
        current_state.source_index = (mapping.source_index as integer)
        current_state.original_line = (mapping.original_line as integer)
        current_state.original_column = (mapping.original_column as integer)
        if mapping.original_name.is_valid() {
            original_name = b.input_source_map.names[mapping.original_name.get_index()]
        }
    }
    if original_name != "" {
        let (mutable i, ok) = b.names_map[original_name]
        if not ok {
            i = (b.quoted_names.length() as uint32)
            b.quoted_names = b.quoted_names.appending(helpers::quote_for_json(original_name, b.ascii_only))
            b.names_map[original_name] = i
        }
        current_state.original_name = (i as integer)
        current_state.has_original_name = true
    }
    b.append_mapping_without_remapping(current_state)
}

function (mutable b: &ChunkBuilder).append_mapping_without_remapping(current_state: SourceMapState) {
    let mutable last_byte: byte = 0
    if b.source_map.length() != 0 {
        last_byte = b.source_map[b.source_map.length() - 1]
    }
    let mutable name_offset: ast::Index32 = ast::Index32 {}
    (b.source_map, name_offset) = append_mapping_to_buffer(b.source_map, last_byte, b.prev_state, current_state)
    let prev_original_name = b.prev_state.original_name
    b.prev_state = current_state
    if not current_state.has_original_name {
        b.prev_state.original_name = prev_original_name
    } else if not b.first_name_offset.is_valid() {
        b.first_name_offset = name_offset
    }
    b.has_prev_state = true
}
