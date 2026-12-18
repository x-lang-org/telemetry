module yaml

import bytes
import fmt

// Ensure that the buffer contains the required number of characters.
// Return true on success, false on failure (reader error or memory error).
function cache(parser: &Yaml_parser_t, length: integer) -> boolean {
    return (parser.unread >= length) or yaml_parser_update_buffer(parser, length)
}

// Advance the buffer pointer.
function skip(mutable parser: &Yaml_parser_t) {
    parser.mark.index += 1
    parser.mark.column += 1
    parser.unread -= 1
    parser.buffer_pos += width(parser.buffer[parser.buffer_pos])
}

function skip_line(mutable parser: &Yaml_parser_t) {
    if is_crlf(parser.buffer, parser.buffer_pos) {
        parser.mark.index += 2
        parser.mark.column = 0
        parser.mark.line += 1
        parser.unread -= 2
        parser.buffer_pos += 2
    } else if is_break(parser.buffer, parser.buffer_pos) {
        parser.mark.index += 1
        parser.mark.column = 0
        parser.mark.line += 1
        parser.unread -= 1
        parser.buffer_pos += width(parser.buffer[parser.buffer_pos])
    }
}

// Copy a character to a string buffer and advance pointers.
function read(mutable parser: &Yaml_parser_t, mutable s: [byte]) -> [byte] {
    let w = width(parser.buffer[parser.buffer_pos])
    if w == 0 {
        panic("invalid character sequence")
    }
    if s.length() == 0 {
        s = ([byte])::with_capacity(32)
    }
    if (w == 1) and ((s.length() + w) <= s.capacity()) {
        s = s[..<s.length() + 1]
        s[s.length() - 1] = parser.buffer[parser.buffer_pos]
        parser.buffer_pos += 1
    } else {
        s = s.extend(parser.buffer[parser.buffer_pos..<parser.buffer_pos + w])
        parser.buffer_pos += w
    }
    parser.mark.index += 1
    parser.mark.column += 1
    parser.unread -= 1
    return s
}

// Copy a line break character to a string buffer and advance pointers.
function read_line(mutable parser: &Yaml_parser_t, mutable s: [byte]) -> [byte] {
    let buf = parser.buffer
    let pos = parser.buffer_pos
    when {
        ((buf[pos] == '\r') and (buf[pos + 1] == '\n')) => {
            s = s.appending('\n')
            parser.buffer_pos += 2
            parser.mark.index += 1
            parser.unread -= 1
        }
        ((buf[pos] == '\r') or (buf[pos] == '\n')) => {
            s = s.appending('\n')
            parser.buffer_pos += 1
        }
        ((buf[pos] == '\xC2') and (buf[pos + 1] == '\x85')) => {
            s = s.appending('\n')
            parser.buffer_pos += 2
        }
        ((buf[pos] == '\xE2') and (buf[pos + 1] == '\x80') and ((buf[pos + 2] == '\xA8') or (buf[pos + 2] == '\xA9'))) => {
            s = s.extend(buf[parser.buffer_pos..<pos + 3])
            parser.buffer_pos += 3
        }
        _ => {
            return s
        }
    }
    parser.mark.index += 1
    parser.mark.column = 0
    parser.mark.line += 1
    parser.unread -= 1
    return s
}

// Get the next token.
function yaml_parser_scan(mutable parser: &Yaml_parser_t, token: &Yaml_token_t) -> boolean {
    *token = Yaml_token_t {}
    if parser.stream_end_produced or (parser.error != YAML_NO_ERROR) {
        return true
    }
    if not parser.token_available {
        if not yaml_parser_fetch_more_tokens(parser) {
            return false
        }
    }
    *token = parser.tokens[parser.tokens_head]
    parser.tokens_head += 1
    parser.tokens_parsed += 1
    parser.token_available = false
    if token.typ == YAML_STREAM_END_TOKEN {
        parser.stream_end_produced = true
    }
    return true
}

// Set the scanner error and return false.
function yaml_parser_set_scanner_error(mutable parser: &Yaml_parser_t, context: string, context_mark: Yaml_mark_t, problem: string) -> boolean {
    parser.error = YAML_SCANNER_ERROR
    parser.context = context
    parser.context_mark = context_mark
    parser.problem = problem
    parser.problem_mark = parser.mark
    return false
}

function yaml_parser_set_scanner_tag_error(parser: &Yaml_parser_t, directive: boolean, context_mark: Yaml_mark_t, problem: string) -> boolean {
    let mutable context = "while parsing a tag"
    if directive {
        context = "while parsing a %TAG directive"
    }
    return yaml_parser_set_scanner_error(parser, context, context_mark, problem)
}

function trace(args: [any]...) -> () -> unit {
    let mutable pargs = ([any]) { "+++" }.extend(args)
    fmt::println(pargs...)
    pargs = ([any]) { "---" }.extend(args)
    return function() {
        fmt::println(pargs...)
    }
}

// Ensure that the tokens queue contains at least one token which can be
// returned to the Parser.
function yaml_parser_fetch_more_tokens(mutable parser: &Yaml_parser_t) -> boolean {
    loop {
        if parser.tokens_head != parser.tokens.length() {
            let (head_tok_idx, ok) = parser.simple_keys_by_tok[parser.tokens_parsed]
            if not ok {
                break
            } else {
                {
                    let (valid, ok_1) = yaml_simple_key_is_valid(parser, &parser.simple_keys[head_tok_idx])
                    if not ok_1 {
                        return false
                    } else if not valid {
                        break
                    }
                }
            }
        }
        if not yaml_parser_fetch_next_token(parser) {
            return false
        }
    }
    parser.token_available = true
    return true
}

// The dispatcher for token fetchers.
function yaml_parser_fetch_next_token(parser: &Yaml_parser_t) -> boolean {
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    if not parser.stream_start_produced {
        return yaml_parser_fetch_stream_start(parser)
    }
    if not yaml_parser_scan_to_next_token(parser) {
        return false
    }
    if not yaml_parser_unroll_indent(parser, parser.mark.column) {
        return false
    }
    if (parser.unread < 4) and not yaml_parser_update_buffer(parser, 4) {
        return false
    }
    if is_z(parser.buffer, parser.buffer_pos) {
        return yaml_parser_fetch_stream_end(parser)
    }
    if (parser.mark.column == 0) and (parser.buffer[parser.buffer_pos] == '%') {
        return yaml_parser_fetch_directive(parser)
    }
    let buf = parser.buffer
    let pos = parser.buffer_pos
    if (parser.mark.column == 0) and (buf[pos] == '-') and (buf[pos + 1] == '-') and (buf[pos + 2] == '-') and is_blankz(buf, pos + 3) {
        return yaml_parser_fetch_document_indicator(parser, YAML_DOCUMENT_START_TOKEN)
    }
    if (parser.mark.column == 0) and (buf[pos] == '.') and (buf[pos + 1] == '.') and (buf[pos + 2] == '.') and is_blankz(buf, pos + 3) {
        return yaml_parser_fetch_document_indicator(parser, YAML_DOCUMENT_END_TOKEN)
    }
    if buf[pos] == '[' {
        return yaml_parser_fetch_flow_collection_start(parser, YAML_FLOW_SEQUENCE_START_TOKEN)
    }
    if parser.buffer[parser.buffer_pos] == '{' {
        return yaml_parser_fetch_flow_collection_start(parser, YAML_FLOW_MAPPING_START_TOKEN)
    }
    if parser.buffer[parser.buffer_pos] == ']' {
        return yaml_parser_fetch_flow_collection_end(parser, YAML_FLOW_SEQUENCE_END_TOKEN)
    }
    if parser.buffer[parser.buffer_pos] == '}' {
        return yaml_parser_fetch_flow_collection_end(parser, YAML_FLOW_MAPPING_END_TOKEN)
    }
    if parser.buffer[parser.buffer_pos] == ',' {
        return yaml_parser_fetch_flow_entry(parser)
    }
    if (parser.buffer[parser.buffer_pos] == '-') and is_blankz(parser.buffer, parser.buffer_pos + 1) {
        return yaml_parser_fetch_block_entry(parser)
    }
    if (parser.buffer[parser.buffer_pos] == '?') and ((parser.flow_level > 0) or is_blankz(parser.buffer, parser.buffer_pos + 1)) {
        return yaml_parser_fetch_key(parser)
    }
    if (parser.buffer[parser.buffer_pos] == ':') and ((parser.flow_level > 0) or is_blankz(parser.buffer, parser.buffer_pos + 1)) {
        return yaml_parser_fetch_value(parser)
    }
    if parser.buffer[parser.buffer_pos] == '*' {
        return yaml_parser_fetch_anchor(parser, YAML_ALIAS_TOKEN)
    }
    if parser.buffer[parser.buffer_pos] == '&' {
        return yaml_parser_fetch_anchor(parser, YAML_ANCHOR_TOKEN)
    }
    if parser.buffer[parser.buffer_pos] == '!' {
        return yaml_parser_fetch_tag(parser)
    }
    if (parser.buffer[parser.buffer_pos] == '|') and (parser.flow_level == 0) {
        return yaml_parser_fetch_block_scalar(parser, true)
    }
    if (parser.buffer[parser.buffer_pos] == '>') and (parser.flow_level == 0) {
        return yaml_parser_fetch_block_scalar(parser, false)
    }
    if parser.buffer[parser.buffer_pos] == '\'' {
        return yaml_parser_fetch_flow_scalar(parser, true)
    }
    if parser.buffer[parser.buffer_pos] == '"' {
        return yaml_parser_fetch_flow_scalar(parser, false)
    }
    if not (is_blankz(parser.buffer, parser.buffer_pos) or (parser.buffer[parser.buffer_pos] == '-') or (parser.buffer[parser.buffer_pos] == '?') or (parser.buffer[parser.buffer_pos] == ':') or (parser.buffer[parser.buffer_pos] == ',') or (parser.buffer[parser.buffer_pos] == '[') or (parser.buffer[parser.buffer_pos] == ']') or (parser.buffer[parser.buffer_pos] == '{') or (parser.buffer[parser.buffer_pos] == '}') or (parser.buffer[parser.buffer_pos] == '#') or (parser.buffer[parser.buffer_pos] == '&') or (parser.buffer[parser.buffer_pos] == '*') or (parser.buffer[parser.buffer_pos] == '!') or (parser.buffer[parser.buffer_pos] == '|') or (parser.buffer[parser.buffer_pos] == '>') or (parser.buffer[parser.buffer_pos] == '\'') or (parser.buffer[parser.buffer_pos] == '"') or (parser.buffer[parser.buffer_pos] == '%') or (parser.buffer[parser.buffer_pos] == '@') or (parser.buffer[parser.buffer_pos] == '`')) or ((parser.buffer[parser.buffer_pos] == '-') and not is_blank(parser.buffer, parser.buffer_pos + 1)) or ((parser.flow_level == 0) and ((parser.buffer[parser.buffer_pos] == '?') or (parser.buffer[parser.buffer_pos] == ':')) and not is_blankz(parser.buffer, parser.buffer_pos + 1)) {
        return yaml_parser_fetch_plain_scalar(parser)
    }
    return yaml_parser_set_scanner_error(parser, "while scanning for the next token", parser.mark, "found character that cannot start any token")
}

function yaml_simple_key_is_valid(parser: &Yaml_parser_t, mutable simple_key: &Yaml_simple_key_t) -> (boolean, boolean) {
    if not simple_key.possible {
        return (false, true)
    }
    if (simple_key.mark.line < parser.mark.line) or ((simple_key.mark.index + 1024) < parser.mark.index) {
        if simple_key.required {
            return (false, yaml_parser_set_scanner_error(parser, "while scanning a simple key", simple_key.mark, "could not find expected ':'"))
        }
        simple_key.possible = false
        return (false, true)
    }
    return (true, true)
}

// Check if a simple key may start at the current position and add it if
// needed.
function yaml_parser_save_simple_key(mutable parser: &Yaml_parser_t) -> boolean {
    let required = (parser.flow_level == 0) and (parser.indent == parser.mark.column)
    if parser.simple_key_allowed {
        let simple_key = Yaml_simple_key_t { possible: true, required: required, token_number: parser.tokens_parsed + (parser.tokens.length() - parser.tokens_head), mark: parser.mark }
        if not yaml_parser_remove_simple_key(parser) {
            return false
        }
        parser.simple_keys[parser.simple_keys.length() - 1] = simple_key
        parser.simple_keys_by_tok[simple_key.token_number] = parser.simple_keys.length() - 1
    }
    return true
}

// Remove a potential simple key at the current flow level.
function yaml_parser_remove_simple_key(mutable parser: &Yaml_parser_t) -> boolean {
    let i = parser.simple_keys.length() - 1
    if parser.simple_keys[i].possible {
        if parser.simple_keys[i].required {
            return yaml_parser_set_scanner_error(parser, "while scanning a simple key", parser.simple_keys[i].mark, "could not find expected ':'")
        }
        parser.simple_keys[i].possible = false
        parser.simple_keys_by_tok.remove(parser.simple_keys[i].token_number)
    }
    return true
}

// max_flow_level limits the flow_level
const MAX_FLOW_LEVEL = 10000

// Increase the flow level and resize the simple key list if needed.
function yaml_parser_increase_flow_level(mutable parser: &Yaml_parser_t) -> boolean {
    parser.simple_keys = parser.simple_keys.appending(Yaml_simple_key_t { possible: false, required: false, token_number: parser.tokens_parsed + (parser.tokens.length() - parser.tokens_head), mark: parser.mark })
    parser.flow_level += 1
    if parser.flow_level > MAX_FLOW_LEVEL {
        return yaml_parser_set_scanner_error(parser, "while increasing flow level", parser.simple_keys[parser.simple_keys.length() - 1].mark, fmt::sprintf("exceeded max depth of %d", MAX_FLOW_LEVEL))
    }
    return true
}

// Decrease the flow level.
function yaml_parser_decrease_flow_level(mutable parser: &Yaml_parser_t) -> boolean {
    if parser.flow_level > 0 {
        parser.flow_level -= 1
        let last = parser.simple_keys.length() - 1
        parser.simple_keys_by_tok.remove(parser.simple_keys[last].token_number)
        parser.simple_keys = parser.simple_keys[..<last]
    }
    return true
}

// max_indents limits the indents stack size
const MAX_INDENTS = 10000

// Push the current indentation level to the stack and set the new level
// the current column is greater than the indentation level.  In this case,
// append or insert the specified token into the token queue.
function yaml_parser_roll_indent(mutable parser: &Yaml_parser_t, column: integer, mutable number: integer, typ: Yaml_token_type_t, mark: Yaml_mark_t) -> boolean {
    if parser.flow_level > 0 {
        return true
    }
    if parser.indent < column {
        parser.indents = parser.indents.appending(parser.indent)
        parser.indent = column
        if parser.indents.length() > MAX_INDENTS {
            return yaml_parser_set_scanner_error(parser, "while increasing indent level", parser.simple_keys[parser.simple_keys.length() - 1].mark, fmt::sprintf("exceeded max depth of %d", MAX_INDENTS))
        }
        let token = Yaml_token_t { typ: typ, start_mark: mark, end_mark: mark }
        if number > -1 {
            number -= parser.tokens_parsed
        }
        yaml_insert_token(parser, number, &token)
    }
    return true
}

// Pop indentation levels from the indents stack until the current level
// becomes less or equal to the column.  For each indentation level, append
// the BLOCK-END token.
function yaml_parser_unroll_indent(mutable parser: &Yaml_parser_t, column: integer) -> boolean {
    if parser.flow_level > 0 {
        return true
    }
    while parser.indent > column {
        let token = Yaml_token_t { typ: YAML_BLOCK_END_TOKEN, start_mark: parser.mark, end_mark: parser.mark }
        yaml_insert_token(parser, -1, &token)
        parser.indent = parser.indents[parser.indents.length() - 1]
        parser.indents = parser.indents[..<parser.indents.length() - 1]
    }
    return true
}

// Initialize the scanner and produce the STREAM-START token.
function yaml_parser_fetch_stream_start(mutable parser: &Yaml_parser_t) -> boolean {
    parser.indent = -1
    parser.simple_keys = parser.simple_keys.appending(Yaml_simple_key_t {})
    parser.simple_keys_by_tok = ({integer: integer})::new()
    parser.simple_key_allowed = true
    parser.stream_start_produced = true
    let token = Yaml_token_t { typ: YAML_STREAM_START_TOKEN, start_mark: parser.mark, end_mark: parser.mark, encoding: parser.encoding }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the STREAM-END token and shut down the scanner.
function yaml_parser_fetch_stream_end(mutable parser: &Yaml_parser_t) -> boolean {
    if parser.mark.column != 0 {
        parser.mark.column = 0
        parser.mark.line += 1
    }
    if not yaml_parser_unroll_indent(parser, -1) {
        return false
    }
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let token = Yaml_token_t { typ: YAML_STREAM_END_TOKEN, start_mark: parser.mark, end_mark: parser.mark }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce a VERSION-DIRECTIVE or TAG-DIRECTIVE token.
function yaml_parser_fetch_directive(mutable parser: &Yaml_parser_t) -> boolean {
    if not yaml_parser_unroll_indent(parser, -1) {
        return false
    }
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let token = Yaml_token_t {}
    if not yaml_parser_scan_directive(parser, &token) {
        return false
    }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the DOCUMENT-START or DOCUMENT-END token.
function yaml_parser_fetch_document_indicator(mutable parser: &Yaml_parser_t, typ: Yaml_token_type_t) -> boolean {
    if not yaml_parser_unroll_indent(parser, -1) {
        return false
    }
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let start_mark = parser.mark
    skip(parser)
    skip(parser)
    skip(parser)
    let end_mark = parser.mark
    let token = Yaml_token_t { typ: typ, start_mark: start_mark, end_mark: end_mark }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the FLOW-SEQUENCE-START or FLOW-MAPPING-START token.
function yaml_parser_fetch_flow_collection_start(mutable parser: &Yaml_parser_t, typ: Yaml_token_type_t) -> boolean {
    if not yaml_parser_save_simple_key(parser) {
        return false
    }
    if not yaml_parser_increase_flow_level(parser) {
        return false
    }
    parser.simple_key_allowed = true
    let start_mark = parser.mark
    skip(parser)
    let end_mark = parser.mark
    let token = Yaml_token_t { typ: typ, start_mark: start_mark, end_mark: end_mark }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the FLOW-SEQUENCE-END or FLOW-MAPPING-END token.
function yaml_parser_fetch_flow_collection_end(mutable parser: &Yaml_parser_t, typ: Yaml_token_type_t) -> boolean {
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    if not yaml_parser_decrease_flow_level(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let start_mark = parser.mark
    skip(parser)
    let end_mark = parser.mark
    let token = Yaml_token_t { typ: typ, start_mark: start_mark, end_mark: end_mark }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the FLOW-ENTRY token.
function yaml_parser_fetch_flow_entry(mutable parser: &Yaml_parser_t) -> boolean {
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = true
    let start_mark = parser.mark
    skip(parser)
    let end_mark = parser.mark
    let token = Yaml_token_t { typ: YAML_FLOW_ENTRY_TOKEN, start_mark: start_mark, end_mark: end_mark }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the BLOCK-ENTRY token.
function yaml_parser_fetch_block_entry(mutable parser: &Yaml_parser_t) -> boolean {
    if parser.flow_level == 0 {
        if not parser.simple_key_allowed {
            return yaml_parser_set_scanner_error(parser, "", parser.mark, "block sequence entries are not allowed in this context")
        }
        if not yaml_parser_roll_indent(parser, parser.mark.column, -1, YAML_BLOCK_SEQUENCE_START_TOKEN, parser.mark) {
            return false
        }
    } else {
    }
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = true
    let start_mark = parser.mark
    skip(parser)
    let end_mark = parser.mark
    let token = Yaml_token_t { typ: YAML_BLOCK_ENTRY_TOKEN, start_mark: start_mark, end_mark: end_mark }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the KEY token.
function yaml_parser_fetch_key(mutable parser: &Yaml_parser_t) -> boolean {
    if parser.flow_level == 0 {
        if not parser.simple_key_allowed {
            return yaml_parser_set_scanner_error(parser, "", parser.mark, "mapping keys are not allowed in this context")
        }
        if not yaml_parser_roll_indent(parser, parser.mark.column, -1, YAML_BLOCK_MAPPING_START_TOKEN, parser.mark) {
            return false
        }
    }
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = parser.flow_level == 0
    let start_mark = parser.mark
    skip(parser)
    let end_mark = parser.mark
    let token = Yaml_token_t { typ: YAML_KEY_TOKEN, start_mark: start_mark, end_mark: end_mark }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the VALUE token.
function yaml_parser_fetch_value(mutable parser: &Yaml_parser_t) -> boolean {
    let mutable simple_key = &parser.simple_keys[parser.simple_keys.length() - 1]
    {
        let (valid, ok) = yaml_simple_key_is_valid(parser, simple_key)
        if not ok {
            return false
        } else if valid {
            let token = Yaml_token_t { typ: YAML_KEY_TOKEN, start_mark: simple_key.mark, end_mark: simple_key.mark }
            yaml_insert_token(parser, simple_key.token_number - parser.tokens_parsed, &token)
            if not yaml_parser_roll_indent(parser, simple_key.mark.column, simple_key.token_number, YAML_BLOCK_MAPPING_START_TOKEN, simple_key.mark) {
                return false
            }
            simple_key.possible = false
            parser.simple_keys_by_tok.remove(simple_key.token_number)
            parser.simple_key_allowed = false
        } else {
            if parser.flow_level == 0 {
                if not parser.simple_key_allowed {
                    return yaml_parser_set_scanner_error(parser, "", parser.mark, "mapping values are not allowed in this context")
                }
                if not yaml_parser_roll_indent(parser, parser.mark.column, -1, YAML_BLOCK_MAPPING_START_TOKEN, parser.mark) {
                    return false
                }
            }
            parser.simple_key_allowed = parser.flow_level == 0
        }
    }
    let start_mark = parser.mark
    skip(parser)
    let end_mark = parser.mark
    let token_1 = Yaml_token_t { typ: YAML_VALUE_TOKEN, start_mark: start_mark, end_mark: end_mark }
    yaml_insert_token(parser, -1, &token_1)
    return true
}

// Produce the ALIAS or ANCHOR token.
function yaml_parser_fetch_anchor(mutable parser: &Yaml_parser_t, typ: Yaml_token_type_t) -> boolean {
    if not yaml_parser_save_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let token: Yaml_token_t = Yaml_token_t {}
    if not yaml_parser_scan_anchor(parser, &token, typ) {
        return false
    }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the TAG token.
function yaml_parser_fetch_tag(mutable parser: &Yaml_parser_t) -> boolean {
    if not yaml_parser_save_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let token: Yaml_token_t = Yaml_token_t {}
    if not yaml_parser_scan_tag(parser, &token) {
        return false
    }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the SCALAR(...,literal) or SCALAR(...,folded) tokens.
function yaml_parser_fetch_block_scalar(mutable parser: &Yaml_parser_t, literal: boolean) -> boolean {
    if not yaml_parser_remove_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = true
    let token: Yaml_token_t = Yaml_token_t {}
    if not yaml_parser_scan_block_scalar(parser, &token, literal) {
        return false
    }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the SCALAR(...,single-quoted) or SCALAR(...,double-quoted) tokens.
function yaml_parser_fetch_flow_scalar(mutable parser: &Yaml_parser_t, single: boolean) -> boolean {
    if not yaml_parser_save_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let token: Yaml_token_t = Yaml_token_t {}
    if not yaml_parser_scan_flow_scalar(parser, &token, single) {
        return false
    }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Produce the SCALAR(...,plain) token.
function yaml_parser_fetch_plain_scalar(mutable parser: &Yaml_parser_t) -> boolean {
    if not yaml_parser_save_simple_key(parser) {
        return false
    }
    parser.simple_key_allowed = false
    let token: Yaml_token_t = Yaml_token_t {}
    if not yaml_parser_scan_plain_scalar(parser, &token) {
        return false
    }
    yaml_insert_token(parser, -1, &token)
    return true
}

// Eat whitespaces and comments until the next token is found.
function yaml_parser_scan_to_next_token(mutable parser: &Yaml_parser_t) -> boolean {
    loop {
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        if (parser.mark.column == 0) and is_bom(parser.buffer, parser.buffer_pos) {
            skip(parser)
        }
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        while (parser.buffer[parser.buffer_pos] == ' ') or (((parser.flow_level > 0) or not parser.simple_key_allowed) and (parser.buffer[parser.buffer_pos] == '\t')) {
            skip(parser)
            if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                return false
            }
        }
        if parser.buffer[parser.buffer_pos] == '#' {
            while not is_breakz(parser.buffer, parser.buffer_pos) {
                skip(parser)
                if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                    return false
                }
            }
        }
        if is_break(parser.buffer, parser.buffer_pos) {
            if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
                return false
            }
            skip_line(parser)
            if parser.flow_level == 0 {
                parser.simple_key_allowed = true
            }
        } else {
            break
        }
    }
    return true
}

// Scan a YAML-DIRECTIVE or TAG-DIRECTIVE token.
//
// Scope:
//      %YAML    1.1    # a comment \n
//      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
//      %TAG    !yaml!  tag:yaml.org,2002:  \n
//      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
//
function yaml_parser_scan_directive(parser: &Yaml_parser_t, token: &Yaml_token_t) -> boolean {
    let start_mark = parser.mark
    skip(parser)
    let name: [byte] = nil
    if not yaml_parser_scan_directive_name(parser, start_mark, &name) {
        return false
    }
    if bytes::equal(name, ("YAML" as [byte])) {
        let major: int8 = 0
        let minor: int8 = 0
        if not yaml_parser_scan_version_directive_value(parser, start_mark, &major, &minor) {
            return false
        }
        let end_mark = parser.mark
        *token = Yaml_token_t { typ: YAML_VERSION_DIRECTIVE_TOKEN, start_mark: start_mark, end_mark: end_mark, major: major, minor: minor }
    } else if bytes::equal(name, ("TAG" as [byte])) {
        let handle: [byte] = nil
        let prefix: [byte] = nil
        if not yaml_parser_scan_tag_directive_value(parser, start_mark, &handle, &prefix) {
            return false
        }
        let end_mark_1 = parser.mark
        *token = Yaml_token_t { typ: YAML_TAG_DIRECTIVE_TOKEN, start_mark: start_mark, end_mark: end_mark_1, value: handle, prefix: prefix }
    } else {
        yaml_parser_set_scanner_error(parser, "while scanning a directive", start_mark, "found unknown directive name")
        return false
    }
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    while is_blank(parser.buffer, parser.buffer_pos) {
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if parser.buffer[parser.buffer_pos] == '#' {
        while not is_breakz(parser.buffer, parser.buffer_pos) {
            skip(parser)
            if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                return false
            }
        }
    }
    if not is_breakz(parser.buffer, parser.buffer_pos) {
        yaml_parser_set_scanner_error(parser, "while scanning a directive", start_mark, "did not find expected comment or line break")
        return false
    }
    if is_break(parser.buffer, parser.buffer_pos) {
        if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
            return false
        }
        skip_line(parser)
    }
    return true
}

// Scan the directive name.
//
// Scope:
//      %YAML   1.1     # a comment \n
//       ^^^^
//      %TAG    !yaml!  tag:yaml.org,2002:  \n
//       ^^^
//
function yaml_parser_scan_directive_name(parser: &Yaml_parser_t, start_mark: Yaml_mark_t, name: &[byte]) -> boolean {
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    let mutable s: [byte] = nil
    while is_alpha(parser.buffer, parser.buffer_pos) {
        s = read(parser, s)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if s.length() == 0 {
        yaml_parser_set_scanner_error(parser, "while scanning a directive", start_mark, "could not find expected directive name")
        return false
    }
    if not is_blankz(parser.buffer, parser.buffer_pos) {
        yaml_parser_set_scanner_error(parser, "while scanning a directive", start_mark, "found unexpected non-alphabetical character")
        return false
    }
    *name = s
    return true
}

// Scan the value of VERSION-DIRECTIVE.
//
// Scope:
//      %YAML   1.1     # a comment \n
//           ^^^^^^
function yaml_parser_scan_version_directive_value(parser: &Yaml_parser_t, start_mark: Yaml_mark_t, major: &int8, minor: &int8) -> boolean {
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    while is_blank(parser.buffer, parser.buffer_pos) {
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if not yaml_parser_scan_version_directive_number(parser, start_mark, major) {
        return false
    }
    if parser.buffer[parser.buffer_pos] != '.' {
        return yaml_parser_set_scanner_error(parser, "while scanning a %YAML directive", start_mark, "did not find expected digit or '.' character")
    }
    skip(parser)
    if not yaml_parser_scan_version_directive_number(parser, start_mark, minor) {
        return false
    }
    return true
}

const MAX_NUMBER_LENGTH = 2

// Scan the version number of VERSION-DIRECTIVE.
//
// Scope:
//      %YAML   1.1     # a comment \n
//              ^
//      %YAML   1.1     # a comment \n
//                ^
function yaml_parser_scan_version_directive_number(parser: &Yaml_parser_t, start_mark: Yaml_mark_t, number: &int8) -> boolean {
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    let mutable value: int8 = 0
    let mutable length: int8 = 0
    while is_digit(parser.buffer, parser.buffer_pos) {
        length += 1
        if length > MAX_NUMBER_LENGTH {
            return yaml_parser_set_scanner_error(parser, "while scanning a %YAML directive", start_mark, "found extremely long version number")
        }
        value = (value * 10) + (as_digit(parser.buffer, parser.buffer_pos) as int8)
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if length == 0 {
        return yaml_parser_set_scanner_error(parser, "while scanning a %YAML directive", start_mark, "did not find expected version number")
    }
    *number = value
    return true
}

// Scan the value of a TAG-DIRECTIVE token.
//
// Scope:
//      %TAG    !yaml!  tag:yaml.org,2002:  \n
//          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
//
function yaml_parser_scan_tag_directive_value(parser: &Yaml_parser_t, start_mark: Yaml_mark_t, handle: &[byte], prefix: &[byte]) -> boolean {
    let handle_value: [byte] = nil
    let prefix_value: [byte] = nil
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    while is_blank(parser.buffer, parser.buffer_pos) {
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if not yaml_parser_scan_tag_handle(parser, true, start_mark, &handle_value) {
        return false
    }
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    if not is_blank(parser.buffer, parser.buffer_pos) {
        yaml_parser_set_scanner_error(parser, "while scanning a %TAG directive", start_mark, "did not find expected whitespace")
        return false
    }
    while is_blank(parser.buffer, parser.buffer_pos) {
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if not yaml_parser_scan_tag_uri(parser, true, nil, start_mark, &prefix_value) {
        return false
    }
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    if not is_blankz(parser.buffer, parser.buffer_pos) {
        yaml_parser_set_scanner_error(parser, "while scanning a %TAG directive", start_mark, "did not find expected whitespace or line break")
        return false
    }
    *handle = handle_value
    *prefix = prefix_value
    return true
}

function yaml_parser_scan_anchor(parser: &Yaml_parser_t, token: &Yaml_token_t, typ: Yaml_token_type_t) -> boolean {
    let mutable s: [byte] = nil
    let start_mark = parser.mark
    skip(parser)
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    while is_alpha(parser.buffer, parser.buffer_pos) {
        s = read(parser, s)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    let end_mark = parser.mark
    if (s.length() == 0) or not (is_blankz(parser.buffer, parser.buffer_pos) or (parser.buffer[parser.buffer_pos] == '?') or (parser.buffer[parser.buffer_pos] == ':') or (parser.buffer[parser.buffer_pos] == ',') or (parser.buffer[parser.buffer_pos] == ']') or (parser.buffer[parser.buffer_pos] == '}') or (parser.buffer[parser.buffer_pos] == '%') or (parser.buffer[parser.buffer_pos] == '@') or (parser.buffer[parser.buffer_pos] == '`')) {
        let mutable context = "while scanning an alias"
        if typ == YAML_ANCHOR_TOKEN {
            context = "while scanning an anchor"
        }
        yaml_parser_set_scanner_error(parser, context, start_mark, "did not find expected alphabetic or numeric character")
        return false
    }
    *token = Yaml_token_t { typ: typ, start_mark: start_mark, end_mark: end_mark, value: s }
    return true
}

function yaml_parser_scan_tag(parser: &Yaml_parser_t, token: &Yaml_token_t) -> boolean {
    let mutable handle: [byte] = nil
    let mutable suffix: [byte] = nil
    let start_mark = parser.mark
    if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
        return false
    }
    if parser.buffer[parser.buffer_pos + 1] == '<' {
        skip(parser)
        skip(parser)
        if not yaml_parser_scan_tag_uri(parser, false, nil, start_mark, &suffix) {
            return false
        }
        if parser.buffer[parser.buffer_pos] != '>' {
            yaml_parser_set_scanner_error(parser, "while scanning a tag", start_mark, "did not find the expected '>'")
            return false
        }
        skip(parser)
    } else {
        if not yaml_parser_scan_tag_handle(parser, false, start_mark, &handle) {
            return false
        }
        if (handle[0] == '!') and (handle.length() > 1) and (handle[handle.length() - 1] == '!') {
            if not yaml_parser_scan_tag_uri(parser, false, nil, start_mark, &suffix) {
                return false
            }
        } else {
            if not yaml_parser_scan_tag_uri(parser, false, handle, start_mark, &suffix) {
                return false
            }
            handle = ([byte]) { '!' }
            if suffix.length() == 0 {
                (handle, suffix) = (suffix, handle)
            }
        }
    }
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    if not is_blankz(parser.buffer, parser.buffer_pos) {
        yaml_parser_set_scanner_error(parser, "while scanning a tag", start_mark, "did not find expected whitespace or line break")
        return false
    }
    let end_mark = parser.mark
    *token = Yaml_token_t { typ: YAML_TAG_TOKEN, start_mark: start_mark, end_mark: end_mark, value: handle, suffix: suffix }
    return true
}

// Scan a tag handle.
function yaml_parser_scan_tag_handle(parser: &Yaml_parser_t, directive: boolean, start_mark: Yaml_mark_t, handle: &[byte]) -> boolean {
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    if parser.buffer[parser.buffer_pos] != '!' {
        yaml_parser_set_scanner_tag_error(parser, directive, start_mark, "did not find expected '!'")
        return false
    }
    let mutable s: [byte] = nil
    s = read(parser, s)
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    while is_alpha(parser.buffer, parser.buffer_pos) {
        s = read(parser, s)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if parser.buffer[parser.buffer_pos] == '!' {
        s = read(parser, s)
    } else {
        if directive and ((s as string) != "!") {
            yaml_parser_set_scanner_tag_error(parser, directive, start_mark, "did not find expected '!'")
            return false
        }
    }
    *handle = s
    return true
}

// Scan a tag.
function yaml_parser_scan_tag_uri(parser: &Yaml_parser_t, directive: boolean, head: [byte], start_mark: Yaml_mark_t, uri: &[byte]) -> boolean {
    let mutable s: [byte] = nil
    let mutable has_tag = head.length() > 0
    if head.length() > 1 {
        s = s.extend(head[1..])
    }
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    while is_alpha(parser.buffer, parser.buffer_pos) or (parser.buffer[parser.buffer_pos] == ';') or (parser.buffer[parser.buffer_pos] == '/') or (parser.buffer[parser.buffer_pos] == '?') or (parser.buffer[parser.buffer_pos] == ':') or (parser.buffer[parser.buffer_pos] == '@') or (parser.buffer[parser.buffer_pos] == '&') or (parser.buffer[parser.buffer_pos] == '=') or (parser.buffer[parser.buffer_pos] == '+') or (parser.buffer[parser.buffer_pos] == '$') or (parser.buffer[parser.buffer_pos] == ',') or (parser.buffer[parser.buffer_pos] == '.') or (parser.buffer[parser.buffer_pos] == '!') or (parser.buffer[parser.buffer_pos] == '~') or (parser.buffer[parser.buffer_pos] == '*') or (parser.buffer[parser.buffer_pos] == '\'') or (parser.buffer[parser.buffer_pos] == '(') or (parser.buffer[parser.buffer_pos] == ')') or (parser.buffer[parser.buffer_pos] == '[') or (parser.buffer[parser.buffer_pos] == ']') or (parser.buffer[parser.buffer_pos] == '%') {
        if parser.buffer[parser.buffer_pos] == '%' {
            if not yaml_parser_scan_uri_escapes(parser, directive, start_mark, &s) {
                return false
            }
        } else {
            s = read(parser, s)
        }
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        has_tag = true
    }
    if not has_tag {
        yaml_parser_set_scanner_tag_error(parser, directive, start_mark, "did not find expected tag URI")
        return false
    }
    *uri = s
    return true
}

// Decode an URI-escape sequence corresponding to a single UTF-8 character.
function yaml_parser_scan_uri_escapes(parser: &Yaml_parser_t, directive: boolean, start_mark: Yaml_mark_t, s: &[byte]) -> boolean {
    let mutable w = 1024
    while w > 0 {
        if (parser.unread < 3) and not yaml_parser_update_buffer(parser, 3) {
            return false
        }
        if not ((parser.buffer[parser.buffer_pos] == '%') and is_hex(parser.buffer, parser.buffer_pos + 1) and is_hex(parser.buffer, parser.buffer_pos + 2)) {
            return yaml_parser_set_scanner_tag_error(parser, directive, start_mark, "did not find URI escaped octet")
        }
        let octet = (((as_hex(parser.buffer, parser.buffer_pos + 1) << 4) + as_hex(parser.buffer, parser.buffer_pos + 2)) as byte)
        if w == 1024 {
            w = width(octet)
            if w == 0 {
                return yaml_parser_set_scanner_tag_error(parser, directive, start_mark, "found an incorrect leading UTF-8 octet")
            }
        } else {
            if (octet & 0xC0) != 0x80 {
                return yaml_parser_set_scanner_tag_error(parser, directive, start_mark, "found an incorrect trailing UTF-8 octet")
            }
        }
        *s = (*s).appending(octet)
        skip(parser)
        skip(parser)
        skip(parser)
        w -= 1
    }
    return true
}

// Scan a block scalar.
function yaml_parser_scan_block_scalar(parser: &Yaml_parser_t, mutable token: &Yaml_token_t, literal: boolean) -> boolean {
    let start_mark = parser.mark
    skip(parser)
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    let mutable chomping: integer = 0
    let mutable increment: integer = 0
    if (parser.buffer[parser.buffer_pos] == '+') or (parser.buffer[parser.buffer_pos] == '-') {
        if parser.buffer[parser.buffer_pos] == '+' {
            chomping = +1
        } else {
            chomping = -1
        }
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        if is_digit(parser.buffer, parser.buffer_pos) {
            if parser.buffer[parser.buffer_pos] == '0' {
                yaml_parser_set_scanner_error(parser, "while scanning a block scalar", start_mark, "found an indentation indicator equal to 0")
                return false
            }
            increment = as_digit(parser.buffer, parser.buffer_pos)
            skip(parser)
        }
    } else if is_digit(parser.buffer, parser.buffer_pos) {
        if parser.buffer[parser.buffer_pos] == '0' {
            yaml_parser_set_scanner_error(parser, "while scanning a block scalar", start_mark, "found an indentation indicator equal to 0")
            return false
        }
        increment = as_digit(parser.buffer, parser.buffer_pos)
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        if (parser.buffer[parser.buffer_pos] == '+') or (parser.buffer[parser.buffer_pos] == '-') {
            if parser.buffer[parser.buffer_pos] == '+' {
                chomping = +1
            } else {
                chomping = -1
            }
            skip(parser)
        }
    }
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    while is_blank(parser.buffer, parser.buffer_pos) {
        skip(parser)
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
    }
    if parser.buffer[parser.buffer_pos] == '#' {
        while not is_breakz(parser.buffer, parser.buffer_pos) {
            skip(parser)
            if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                return false
            }
        }
    }
    if not is_breakz(parser.buffer, parser.buffer_pos) {
        yaml_parser_set_scanner_error(parser, "while scanning a block scalar", start_mark, "did not find expected comment or line break")
        return false
    }
    if is_break(parser.buffer, parser.buffer_pos) {
        if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
            return false
        }
        skip_line(parser)
    }
    let end_mark = parser.mark
    let mutable indent: integer = 0
    if increment > 0 {
        if parser.indent >= 0 {
            indent = parser.indent + increment
        } else {
            indent = increment
        }
    }
    let mutable s: [byte] = nil
    let mutable leading_break: [byte] = nil
    let mutable trailing_breaks: [byte] = nil
    if not yaml_parser_scan_block_scalar_breaks(parser, &indent, &trailing_breaks, start_mark, &end_mark) {
        return false
    }
    if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
        return false
    }
    let mutable leading_blank: boolean = false
    let mutable trailing_blank: boolean = false
    while (parser.mark.column == indent) and not is_z(parser.buffer, parser.buffer_pos) {
        trailing_blank = is_blank(parser.buffer, parser.buffer_pos)
        if not literal and not leading_blank and not trailing_blank and (leading_break.length() > 0) and (leading_break[0] == '\n') {
            if trailing_breaks.length() == 0 {
                s = s.appending(' ')
            }
        } else {
            s = s.extend(leading_break)
        }
        leading_break = leading_break[..<0]
        s = s.extend(trailing_breaks)
        trailing_breaks = trailing_breaks[..<0]
        leading_blank = is_blank(parser.buffer, parser.buffer_pos)
        while not is_breakz(parser.buffer, parser.buffer_pos) {
            s = read(parser, s)
            if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                return false
            }
        }
        if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
            return false
        }
        leading_break = read_line(parser, leading_break)
        if not yaml_parser_scan_block_scalar_breaks(parser, &indent, &trailing_breaks, start_mark, &end_mark) {
            return false
        }
    }
    if chomping != -1 {
        s = s.extend(leading_break)
    }
    if chomping == 1 {
        s = s.extend(trailing_breaks)
    }
    *token = Yaml_token_t { typ: YAML_SCALAR_TOKEN, start_mark: start_mark, end_mark: end_mark, value: s, style: YAML_LITERAL_SCALAR_STYLE }
    if not literal {
        token.style = YAML_FOLDED_SCALAR_STYLE
    }
    return true
}

// Scan indentation spaces and line breaks for a block scalar.  Determine the
// indentation level if needed.
function yaml_parser_scan_block_scalar_breaks(parser: &Yaml_parser_t, indent: &integer, breaks: &[byte], start_mark: Yaml_mark_t, end_mark: &Yaml_mark_t) -> boolean {
    *end_mark = parser.mark
    let mutable max_indent = 0
    loop {
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        while ((*indent == 0) or (parser.mark.column < *indent)) and is_space(parser.buffer, parser.buffer_pos) {
            skip(parser)
            if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                return false
            }
        }
        if parser.mark.column > max_indent {
            max_indent = parser.mark.column
        }
        if ((*indent == 0) or (parser.mark.column < *indent)) and is_tab(parser.buffer, parser.buffer_pos) {
            return yaml_parser_set_scanner_error(parser, "while scanning a block scalar", start_mark, "found a tab character where an indentation space is expected")
        }
        if not is_break(parser.buffer, parser.buffer_pos) {
            break
        }
        if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
            return false
        }
        *breaks = read_line(parser, *breaks)
        *end_mark = parser.mark
    }
    if *indent == 0 {
        *indent = max_indent
        if *indent < (parser.indent + 1) {
            *indent = parser.indent + 1
        }
        if *indent < 1 {
            *indent = 1
        }
    }
    return true
}

// Scan a quoted scalar.
function yaml_parser_scan_flow_scalar(parser: &Yaml_parser_t, mutable token: &Yaml_token_t, single: boolean) -> boolean {
    let start_mark = parser.mark
    skip(parser)
    let mutable s: [byte] = nil
    let mutable leading_break: [byte] = nil
    let mutable trailing_breaks: [byte] = nil
    let mutable whitespaces: [byte] = nil
    loop {
        if (parser.unread < 4) and not yaml_parser_update_buffer(parser, 4) {
            return false
        }
        if (parser.mark.column == 0) and (((parser.buffer[parser.buffer_pos + 0] == '-') and (parser.buffer[parser.buffer_pos + 1] == '-') and (parser.buffer[parser.buffer_pos + 2] == '-')) or ((parser.buffer[parser.buffer_pos + 0] == '.') and (parser.buffer[parser.buffer_pos + 1] == '.') and (parser.buffer[parser.buffer_pos + 2] == '.'))) and is_blankz(parser.buffer, parser.buffer_pos + 3) {
            yaml_parser_set_scanner_error(parser, "while scanning a quoted scalar", start_mark, "found unexpected document indicator")
            return false
        }
        if is_z(parser.buffer, parser.buffer_pos) {
            yaml_parser_set_scanner_error(parser, "while scanning a quoted scalar", start_mark, "found unexpected end of stream")
            return false
        }
        let mutable leading_blanks = false
        while not is_blankz(parser.buffer, parser.buffer_pos) {
            if single and (parser.buffer[parser.buffer_pos] == '\'') and (parser.buffer[parser.buffer_pos + 1] == '\'') {
                s = s.appending('\'')
                skip(parser)
                skip(parser)
            } else if single and (parser.buffer[parser.buffer_pos] == '\'') {
                break
            } else if not single and (parser.buffer[parser.buffer_pos] == '"') {
                break
            } else if not single and (parser.buffer[parser.buffer_pos] == '\\') and is_break(parser.buffer, parser.buffer_pos + 1) {
                if (parser.unread < 3) and not yaml_parser_update_buffer(parser, 3) {
                    return false
                }
                skip(parser)
                skip_line(parser)
                leading_blanks = true
                break
            } else if not single and (parser.buffer[parser.buffer_pos] == '\\') {
                let mutable code_length = 0
                when parser.buffer[parser.buffer_pos + 1] is {
                    '0' => {
                        s = s.appending(0)
                    }
                    'a' => {
                        s = s.appending('\x07')
                    }
                    'b' => {
                        s = s.appending('\x08')
                    }
                    't' | '\t' => {
                        s = s.appending('\x09')
                    }
                    'n' => {
                        s = s.appending('\x0A')
                    }
                    'v' => {
                        s = s.appending('\x0B')
                    }
                    'f' => {
                        s = s.appending('\x0C')
                    }
                    'r' => {
                        s = s.appending('\x0D')
                    }
                    'e' => {
                        s = s.appending('\x1B')
                    }
                    ' ' => {
                        s = s.appending('\x20')
                    }
                    '"' => {
                        s = s.appending('"')
                    }
                    '\'' => {
                        s = s.appending('\'')
                    }
                    '\\' => {
                        s = s.appending('\\')
                    }
                    'N' => {
                        s = s.appending('\xC2')
                        s = s.appending('\x85')
                    }
                    '_' => {
                        s = s.appending('\xC2')
                        s = s.appending('\xA0')
                    }
                    'L' => {
                        s = s.appending('\xE2')
                        s = s.appending('\x80')
                        s = s.appending('\xA8')
                    }
                    'P' => {
                        s = s.appending('\xE2')
                        s = s.appending('\x80')
                        s = s.appending('\xA9')
                    }
                    'x' => {
                        code_length = 2
                    }
                    'u' => {
                        code_length = 4
                    }
                    'U' => {
                        code_length = 8
                    }
                    _ => {
                        yaml_parser_set_scanner_error(parser, "while parsing a quoted scalar", start_mark, "found unknown escape character")
                        return false
                    }
                }
                skip(parser)
                skip(parser)
                if code_length > 0 {
                    let mutable value: integer = 0
                    if (parser.unread < code_length) and not yaml_parser_update_buffer(parser, code_length) {
                        return false
                    }
                    {
                        let mutable k = 0
                        while k < code_length {
                            if not is_hex(parser.buffer, parser.buffer_pos + k) {
                                yaml_parser_set_scanner_error(parser, "while parsing a quoted scalar", start_mark, "did not find expected hexdecimal number")
                                return false
                            }
                            value = (value << 4) + as_hex(parser.buffer, parser.buffer_pos + k)
                            k += 1
                        }
                    }
                    if ((value >= 0xD800) and (value <= 0xDFFF)) or (value > 0x10FFFF) {
                        yaml_parser_set_scanner_error(parser, "while parsing a quoted scalar", start_mark, "found invalid Unicode character escape code")
                        return false
                    }
                    if value <= 0x7F {
                        s = s.appending((value as byte))
                    } else if value <= 0x7FF {
                        s = s.appending(((0xC0 + (value >> 6)) as byte))
                        s = s.appending(((0x80 + (value & 0x3F)) as byte))
                    } else if value <= 0xFFFF {
                        s = s.appending(((0xE0 + (value >> 12)) as byte))
                        s = s.appending(((0x80 + ((value >> 6) & 0x3F)) as byte))
                        s = s.appending(((0x80 + (value & 0x3F)) as byte))
                    } else {
                        s = s.appending(((0xF0 + (value >> 18)) as byte))
                        s = s.appending(((0x80 + ((value >> 12) & 0x3F)) as byte))
                        s = s.appending(((0x80 + ((value >> 6) & 0x3F)) as byte))
                        s = s.appending(((0x80 + (value & 0x3F)) as byte))
                    }
                    {
                        let mutable k_1 = 0
                        while k_1 < code_length {
                            skip(parser)
                            k_1 += 1
                        }
                    }
                }
            } else {
                s = read(parser, s)
            }
            if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
                return false
            }
        }
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        if single {
            if parser.buffer[parser.buffer_pos] == '\'' {
                break
            }
        } else {
            if parser.buffer[parser.buffer_pos] == '"' {
                break
            }
        }
        while is_blank(parser.buffer, parser.buffer_pos) or is_break(parser.buffer, parser.buffer_pos) {
            if is_blank(parser.buffer, parser.buffer_pos) {
                if not leading_blanks {
                    whitespaces = read(parser, whitespaces)
                } else {
                    skip(parser)
                }
            } else {
                if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
                    return false
                }
                if not leading_blanks {
                    whitespaces = whitespaces[..<0]
                    leading_break = read_line(parser, leading_break)
                    leading_blanks = true
                } else {
                    trailing_breaks = read_line(parser, trailing_breaks)
                }
            }
            if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                return false
            }
        }
        if leading_blanks {
            if (leading_break.length() > 0) and (leading_break[0] == '\n') {
                if trailing_breaks.length() == 0 {
                    s = s.appending(' ')
                } else {
                    s = s.extend(trailing_breaks)
                }
            } else {
                s = s.extend(leading_break)
                s = s.extend(trailing_breaks)
            }
            trailing_breaks = trailing_breaks[..<0]
            leading_break = leading_break[..<0]
        } else {
            s = s.extend(whitespaces)
            whitespaces = whitespaces[..<0]
        }
    }
    skip(parser)
    let end_mark = parser.mark
    *token = Yaml_token_t { typ: YAML_SCALAR_TOKEN, start_mark: start_mark, end_mark: end_mark, value: s, style: YAML_SINGLE_QUOTED_SCALAR_STYLE }
    if not single {
        token.style = YAML_DOUBLE_QUOTED_SCALAR_STYLE
    }
    return true
}

// Scan a plain scalar.
function yaml_parser_scan_plain_scalar(mutable parser: &Yaml_parser_t, token: &Yaml_token_t) -> boolean {
    let mutable s: [byte] = nil
    let mutable leading_break: [byte] = nil
    let mutable trailing_breaks: [byte] = nil
    let mutable whitespaces: [byte] = nil
    let mutable leading_blanks: boolean = false
    let indent = parser.indent + 1
    let start_mark = parser.mark
    let mutable end_mark = parser.mark
    loop {
        if (parser.unread < 4) and not yaml_parser_update_buffer(parser, 4) {
            return false
        }
        if (parser.mark.column == 0) and (((parser.buffer[parser.buffer_pos + 0] == '-') and (parser.buffer[parser.buffer_pos + 1] == '-') and (parser.buffer[parser.buffer_pos + 2] == '-')) or ((parser.buffer[parser.buffer_pos + 0] == '.') and (parser.buffer[parser.buffer_pos + 1] == '.') and (parser.buffer[parser.buffer_pos + 2] == '.'))) and is_blankz(parser.buffer, parser.buffer_pos + 3) {
            break
        }
        if parser.buffer[parser.buffer_pos] == '#' {
            break
        }
        while not is_blankz(parser.buffer, parser.buffer_pos) {
            if ((parser.buffer[parser.buffer_pos] == ':') and is_blankz(parser.buffer, parser.buffer_pos + 1)) or ((parser.flow_level > 0) and ((parser.buffer[parser.buffer_pos] == ',') or (parser.buffer[parser.buffer_pos] == '?') or (parser.buffer[parser.buffer_pos] == '[') or (parser.buffer[parser.buffer_pos] == ']') or (parser.buffer[parser.buffer_pos] == '{') or (parser.buffer[parser.buffer_pos] == '}'))) {
                break
            }
            if leading_blanks or (whitespaces.length() > 0) {
                if leading_blanks {
                    if leading_break[0] == '\n' {
                        if trailing_breaks.length() == 0 {
                            s = s.appending(' ')
                        } else {
                            s = s.extend(trailing_breaks)
                        }
                    } else {
                        s = s.extend(leading_break)
                        s = s.extend(trailing_breaks)
                    }
                    trailing_breaks = trailing_breaks[..<0]
                    leading_break = leading_break[..<0]
                    leading_blanks = false
                } else {
                    s = s.extend(whitespaces)
                    whitespaces = whitespaces[..<0]
                }
            }
            s = read(parser, s)
            end_mark = parser.mark
            if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
                return false
            }
        }
        if not (is_blank(parser.buffer, parser.buffer_pos) or is_break(parser.buffer, parser.buffer_pos)) {
            break
        }
        if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
            return false
        }
        while is_blank(parser.buffer, parser.buffer_pos) or is_break(parser.buffer, parser.buffer_pos) {
            if is_blank(parser.buffer, parser.buffer_pos) {
                if leading_blanks and (parser.mark.column < indent) and is_tab(parser.buffer, parser.buffer_pos) {
                    yaml_parser_set_scanner_error(parser, "while scanning a plain scalar", start_mark, "found a tab character that violates indentation")
                    return false
                }
                if not leading_blanks {
                    whitespaces = read(parser, whitespaces)
                } else {
                    skip(parser)
                }
            } else {
                if (parser.unread < 2) and not yaml_parser_update_buffer(parser, 2) {
                    return false
                }
                if not leading_blanks {
                    whitespaces = whitespaces[..<0]
                    leading_break = read_line(parser, leading_break)
                    leading_blanks = true
                } else {
                    trailing_breaks = read_line(parser, trailing_breaks)
                }
            }
            if (parser.unread < 1) and not yaml_parser_update_buffer(parser, 1) {
                return false
            }
        }
        if (parser.flow_level == 0) and (parser.mark.column < indent) {
            break
        }
    }
    *token = Yaml_token_t { typ: YAML_SCALAR_TOKEN, start_mark: start_mark, end_mark: end_mark, value: s, style: YAML_PLAIN_SCALAR_STYLE }
    if leading_blanks {
        parser.simple_key_allowed = true
    }
    return true
}
