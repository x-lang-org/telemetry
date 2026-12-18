module yaml

import bytes

// Peek the next token in the token queue.
function peek_token(parser: &Yaml_parser_t) -> &Yaml_token_t {
    if parser.token_available or yaml_parser_fetch_more_tokens(parser) {
        return &parser.tokens[parser.tokens_head]
    }
    return nil
}

// Remove the next token from the queue (must be called after peek_token).
function skip_token(mutable parser: &Yaml_parser_t) {
    parser.token_available = false
    parser.tokens_parsed += 1
    parser.stream_end_produced = parser.tokens[parser.tokens_head].typ == YAML_STREAM_END_TOKEN
    parser.tokens_head += 1
}

// Get the next event.
function yaml_parser_parse(parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    *event = Yaml_event_t {}
    if parser.stream_end_produced or (parser.error != YAML_NO_ERROR) or (parser.state == YAML_PARSE_END_STATE) {
        return true
    }
    return yaml_parser_state_machine(parser, event)
}

// Set parser error.
function yaml_parser_set_parser_error(mutable parser: &Yaml_parser_t, problem: string, problem_mark: Yaml_mark_t) -> boolean {
    parser.error = YAML_PARSER_ERROR
    parser.problem = problem
    parser.problem_mark = problem_mark
    return false
}

function yaml_parser_set_parser_error_context(mutable parser: &Yaml_parser_t, context: string, context_mark: Yaml_mark_t, problem: string, problem_mark: Yaml_mark_t) -> boolean {
    parser.error = YAML_PARSER_ERROR
    parser.context = context
    parser.context_mark = context_mark
    parser.problem = problem
    parser.problem_mark = problem_mark
    return false
}

// State dispatcher.
function yaml_parser_state_machine(parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    when parser.state is {
        YAML_PARSE_STREAM_START_STATE => {
            return yaml_parser_parse_stream_start(parser, event)
        }
        YAML_PARSE_IMPLICIT_DOCUMENT_START_STATE => {
            return yaml_parser_parse_document_start(parser, event, true)
        }
        YAML_PARSE_DOCUMENT_START_STATE => {
            return yaml_parser_parse_document_start(parser, event, false)
        }
        YAML_PARSE_DOCUMENT_CONTENT_STATE => {
            return yaml_parser_parse_document_content(parser, event)
        }
        YAML_PARSE_DOCUMENT_END_STATE => {
            return yaml_parser_parse_document_end(parser, event)
        }
        YAML_PARSE_BLOCK_NODE_STATE => {
            return yaml_parser_parse_node(parser, event, true, false)
        }
        YAML_PARSE_BLOCK_NODE_OR_INDENTLESS_SEQUENCE_STATE => {
            return yaml_parser_parse_node(parser, event, true, true)
        }
        YAML_PARSE_FLOW_NODE_STATE => {
            return yaml_parser_parse_node(parser, event, false, false)
        }
        YAML_PARSE_BLOCK_SEQUENCE_FIRST_ENTRY_STATE => {
            return yaml_parser_parse_block_sequence_entry(parser, event, true)
        }
        YAML_PARSE_BLOCK_SEQUENCE_ENTRY_STATE => {
            return yaml_parser_parse_block_sequence_entry(parser, event, false)
        }
        YAML_PARSE_INDENTLESS_SEQUENCE_ENTRY_STATE => {
            return yaml_parser_parse_indentless_sequence_entry(parser, event)
        }
        YAML_PARSE_BLOCK_MAPPING_FIRST_KEY_STATE => {
            return yaml_parser_parse_block_mapping_key(parser, event, true)
        }
        YAML_PARSE_BLOCK_MAPPING_KEY_STATE => {
            return yaml_parser_parse_block_mapping_key(parser, event, false)
        }
        YAML_PARSE_BLOCK_MAPPING_VALUE_STATE => {
            return yaml_parser_parse_block_mapping_value(parser, event)
        }
        YAML_PARSE_FLOW_SEQUENCE_FIRST_ENTRY_STATE => {
            return yaml_parser_parse_flow_sequence_entry(parser, event, true)
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_STATE => {
            return yaml_parser_parse_flow_sequence_entry(parser, event, false)
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_KEY_STATE => {
            return yaml_parser_parse_flow_sequence_entry_mapping_key(parser, event)
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_VALUE_STATE => {
            return yaml_parser_parse_flow_sequence_entry_mapping_value(parser, event)
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_END_STATE => {
            return yaml_parser_parse_flow_sequence_entry_mapping_end(parser, event)
        }
        YAML_PARSE_FLOW_MAPPING_FIRST_KEY_STATE => {
            return yaml_parser_parse_flow_mapping_key(parser, event, true)
        }
        YAML_PARSE_FLOW_MAPPING_KEY_STATE => {
            return yaml_parser_parse_flow_mapping_key(parser, event, false)
        }
        YAML_PARSE_FLOW_MAPPING_VALUE_STATE => {
            return yaml_parser_parse_flow_mapping_value(parser, event, false)
        }
        YAML_PARSE_FLOW_MAPPING_EMPTY_VALUE_STATE => {
            return yaml_parser_parse_flow_mapping_value(parser, event, true)
        }
        _ => {
            panic("invalid parser state")
        }
    }
}

// Parse the production:
// stream   ::= STREAM-START implicit_document? explicit_document* STREAM-END
//              ************
function yaml_parser_parse_stream_start(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let token = peek_token(parser)
    if token == nil {
        return false
    }
    if token.typ != YAML_STREAM_START_TOKEN {
        return yaml_parser_set_parser_error(parser, "did not find expected <stream-start>", token.start_mark)
    }
    parser.state = YAML_PARSE_IMPLICIT_DOCUMENT_START_STATE
    *event = Yaml_event_t { typ: YAML_STREAM_START_EVENT, start_mark: token.start_mark, end_mark: token.end_mark, encoding: token.encoding }
    skip_token(parser)
    return true
}

// Parse the productions:
// implicit_document    ::= block_node DOCUMENT-END*
//                          *
// explicit_document    ::= DIRECTIVE* DOCUMENT-START block_node? DOCUMENT-END*
//                          *************************
function yaml_parser_parse_document_start(mutable parser: &Yaml_parser_t, event: &Yaml_event_t, implicit: boolean) -> boolean {
    let mutable token = peek_token(parser)
    if token == nil {
        return false
    }
    if not implicit {
        while token.typ == YAML_DOCUMENT_END_TOKEN {
            skip_token(parser)
            token = peek_token(parser)
            if token == nil {
                return false
            }
        }
    }
    if implicit and (token.typ != YAML_VERSION_DIRECTIVE_TOKEN) and (token.typ != YAML_TAG_DIRECTIVE_TOKEN) and (token.typ != YAML_DOCUMENT_START_TOKEN) and (token.typ != YAML_STREAM_END_TOKEN) {
        if not yaml_parser_process_directives(parser, nil, nil) {
            return false
        }
        parser.states = parser.states.appending(YAML_PARSE_DOCUMENT_END_STATE)
        parser.state = YAML_PARSE_BLOCK_NODE_STATE
        *event = Yaml_event_t { typ: YAML_DOCUMENT_START_EVENT, start_mark: token.start_mark, end_mark: token.end_mark }
    } else if token.typ != YAML_STREAM_END_TOKEN {
        let version_directive: &Yaml_version_directive_t = nil
        let tag_directives: [Yaml_tag_directive_t] = nil
        let start_mark = token.start_mark
        if not yaml_parser_process_directives(parser, &version_directive, &tag_directives) {
            return false
        }
        token = peek_token(parser)
        if token == nil {
            return false
        }
        if token.typ != YAML_DOCUMENT_START_TOKEN {
            yaml_parser_set_parser_error(parser, "did not find expected <document start>", token.start_mark)
            return false
        }
        parser.states = parser.states.appending(YAML_PARSE_DOCUMENT_END_STATE)
        parser.state = YAML_PARSE_DOCUMENT_CONTENT_STATE
        let end_mark = token.end_mark
        *event = Yaml_event_t { typ: YAML_DOCUMENT_START_EVENT, start_mark: start_mark, end_mark: end_mark, version_directive: version_directive, tag_directives: tag_directives, implicit: false }
        skip_token(parser)
    } else {
        parser.state = YAML_PARSE_END_STATE
        *event = Yaml_event_t { typ: YAML_STREAM_END_EVENT, start_mark: token.start_mark, end_mark: token.end_mark }
        skip_token(parser)
    }
    return true
}

// Parse the productions:
// explicit_document    ::= DIRECTIVE* DOCUMENT-START block_node? DOCUMENT-END*
//                                                    ***********
//
function yaml_parser_parse_document_content(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let token = peek_token(parser)
    if token == nil {
        return false
    }
    if (token.typ == YAML_VERSION_DIRECTIVE_TOKEN) or (token.typ == YAML_TAG_DIRECTIVE_TOKEN) or (token.typ == YAML_DOCUMENT_START_TOKEN) or (token.typ == YAML_DOCUMENT_END_TOKEN) or (token.typ == YAML_STREAM_END_TOKEN) {
        parser.state = parser.states[parser.states.length() - 1]
        parser.states = parser.states[..<parser.states.length() - 1]
        return yaml_parser_process_empty_scalar(parser, event, token.start_mark)
    }
    return yaml_parser_parse_node(parser, event, true, false)
}

// Parse the productions:
// implicit_document    ::= block_node DOCUMENT-END*
//                                     *************
// explicit_document    ::= DIRECTIVE* DOCUMENT-START block_node? DOCUMENT-END*
//
function yaml_parser_parse_document_end(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let token = peek_token(parser)
    if token == nil {
        return false
    }
    let start_mark = token.start_mark
    let mutable end_mark = token.start_mark
    let mutable implicit = true
    if token.typ == YAML_DOCUMENT_END_TOKEN {
        end_mark = token.end_mark
        skip_token(parser)
        implicit = false
    }
    parser.tag_directives = parser.tag_directives[..<0]
    parser.state = YAML_PARSE_DOCUMENT_START_STATE
    *event = Yaml_event_t { typ: YAML_DOCUMENT_END_EVENT, start_mark: start_mark, end_mark: end_mark, implicit: implicit }
    return true
}

// Parse the productions:
// block_node_or_indentless_sequence    ::=
//                          ALIAS
//                          *****
//                          | properties (block_content | indentless_block_sequence)?
//                            **********  *
//                          | block_content | indentless_block_sequence
//                            *
// block_node           ::= ALIAS
//                          *****
//                          | properties block_content?
//                            ********** *
//                          | block_content
//                            *
// flow_node            ::= ALIAS
//                          *****
//                          | properties flow_content?
//                            ********** *
//                          | flow_content
//                            *
// properties           ::= TAG ANCHOR? | ANCHOR TAG?
//                          *************************
// block_content        ::= block_collection | flow_collection | SCALAR
//                                                               ******
// flow_content         ::= flow_collection | SCALAR
//                                            ******
function yaml_parser_parse_node(mutable parser: &Yaml_parser_t, event: &Yaml_event_t, block: boolean, indentless_sequence: boolean) -> boolean {
    let mutable token = peek_token(parser)
    if token == nil {
        return false
    }
    if token.typ == YAML_ALIAS_TOKEN {
        parser.state = parser.states[parser.states.length() - 1]
        parser.states = parser.states[..<parser.states.length() - 1]
        *event = Yaml_event_t { typ: YAML_ALIAS_EVENT, start_mark: token.start_mark, end_mark: token.end_mark, anchor: token.value }
        skip_token(parser)
        return true
    }
    let mutable start_mark = token.start_mark
    let mutable end_mark = token.start_mark
    let mutable tag_token: boolean = false
    let mutable tag_handle: [byte] = nil
    let mutable tag_suffix: [byte] = nil
    let mutable anchor: [byte] = nil
    let mutable tag_mark: Yaml_mark_t = Yaml_mark_t {}
    if token.typ == YAML_ANCHOR_TOKEN {
        anchor = token.value
        start_mark = token.start_mark
        end_mark = token.end_mark
        skip_token(parser)
        token = peek_token(parser)
        if token == nil {
            return false
        }
        if token.typ == YAML_TAG_TOKEN {
            tag_token = true
            tag_handle = token.value
            tag_suffix = token.suffix
            tag_mark = token.start_mark
            end_mark = token.end_mark
            skip_token(parser)
            token = peek_token(parser)
            if token == nil {
                return false
            }
        }
    } else if token.typ == YAML_TAG_TOKEN {
        tag_token = true
        tag_handle = token.value
        tag_suffix = token.suffix
        start_mark = token.start_mark
        tag_mark = token.start_mark
        end_mark = token.end_mark
        skip_token(parser)
        token = peek_token(parser)
        if token == nil {
            return false
        }
        if token.typ == YAML_ANCHOR_TOKEN {
            anchor = token.value
            end_mark = token.end_mark
            skip_token(parser)
            token = peek_token(parser)
            if token == nil {
                return false
            }
        }
    }
    let mutable tag: [byte] = nil
    if tag_token {
        if tag_handle.length() == 0 {
            tag = tag_suffix
            tag_suffix = nil
        } else {
            for i in 0..<parser.tag_directives.length() {
                if bytes::equal(parser.tag_directives[i].handle, tag_handle) {
                    tag = (nil as [byte]).extend(parser.tag_directives[i].prefix)
                    tag = tag.extend(tag_suffix)
                    break
                }
            }
            if tag.length() == 0 {
                yaml_parser_set_parser_error_context(parser, "while parsing a node", start_mark, "found undefined tag handle", tag_mark)
                return false
            }
        }
    }
    let implicit = tag.length() == 0
    if indentless_sequence and (token.typ == YAML_BLOCK_ENTRY_TOKEN) {
        end_mark = token.end_mark
        parser.state = YAML_PARSE_INDENTLESS_SEQUENCE_ENTRY_STATE
        *event = Yaml_event_t { typ: YAML_SEQUENCE_START_EVENT, start_mark: start_mark, end_mark: end_mark, anchor: anchor, tag: tag, implicit: implicit, style: (YAML_BLOCK_SEQUENCE_STYLE as Yaml_style_t) }
        return true
    }
    if token.typ == YAML_SCALAR_TOKEN {
        let mutable plain_implicit: boolean = false
        let mutable quoted_implicit: boolean = false
        end_mark = token.end_mark
        if ((tag.length() == 0) and (token.style == YAML_PLAIN_SCALAR_STYLE)) or ((tag.length() == 1) and (tag[0] == '!')) {
            plain_implicit = true
        } else if tag.length() == 0 {
            quoted_implicit = true
        }
        parser.state = parser.states[parser.states.length() - 1]
        parser.states = parser.states[..<parser.states.length() - 1]
        *event = Yaml_event_t { typ: YAML_SCALAR_EVENT, start_mark: start_mark, end_mark: end_mark, anchor: anchor, tag: tag, value: token.value, implicit: plain_implicit, quoted_implicit: quoted_implicit, style: (token.style as Yaml_style_t) }
        skip_token(parser)
        return true
    }
    if token.typ == YAML_FLOW_SEQUENCE_START_TOKEN {
        end_mark = token.end_mark
        parser.state = YAML_PARSE_FLOW_SEQUENCE_FIRST_ENTRY_STATE
        *event = Yaml_event_t { typ: YAML_SEQUENCE_START_EVENT, start_mark: start_mark, end_mark: end_mark, anchor: anchor, tag: tag, implicit: implicit, style: (YAML_FLOW_SEQUENCE_STYLE as Yaml_style_t) }
        return true
    }
    if token.typ == YAML_FLOW_MAPPING_START_TOKEN {
        end_mark = token.end_mark
        parser.state = YAML_PARSE_FLOW_MAPPING_FIRST_KEY_STATE
        *event = Yaml_event_t { typ: YAML_MAPPING_START_EVENT, start_mark: start_mark, end_mark: end_mark, anchor: anchor, tag: tag, implicit: implicit, style: (YAML_FLOW_MAPPING_STYLE as Yaml_style_t) }
        return true
    }
    if block and (token.typ == YAML_BLOCK_SEQUENCE_START_TOKEN) {
        end_mark = token.end_mark
        parser.state = YAML_PARSE_BLOCK_SEQUENCE_FIRST_ENTRY_STATE
        *event = Yaml_event_t { typ: YAML_SEQUENCE_START_EVENT, start_mark: start_mark, end_mark: end_mark, anchor: anchor, tag: tag, implicit: implicit, style: (YAML_BLOCK_SEQUENCE_STYLE as Yaml_style_t) }
        return true
    }
    if block and (token.typ == YAML_BLOCK_MAPPING_START_TOKEN) {
        end_mark = token.end_mark
        parser.state = YAML_PARSE_BLOCK_MAPPING_FIRST_KEY_STATE
        *event = Yaml_event_t { typ: YAML_MAPPING_START_EVENT, start_mark: start_mark, end_mark: end_mark, anchor: anchor, tag: tag, implicit: implicit, style: (YAML_BLOCK_MAPPING_STYLE as Yaml_style_t) }
        return true
    }
    if (anchor.length() > 0) or (tag.length() > 0) {
        parser.state = parser.states[parser.states.length() - 1]
        parser.states = parser.states[..<parser.states.length() - 1]
        *event = Yaml_event_t { typ: YAML_SCALAR_EVENT, start_mark: start_mark, end_mark: end_mark, anchor: anchor, tag: tag, implicit: implicit, quoted_implicit: false, style: (YAML_PLAIN_SCALAR_STYLE as Yaml_style_t) }
        return true
    }
    let mutable context = "while parsing a flow node"
    if block {
        context = "while parsing a block node"
    }
    yaml_parser_set_parser_error_context(parser, context, start_mark, "did not find expected node content", token.start_mark)
    return false
}

// Parse the productions:
// block_sequence ::= BLOCK-SEQUENCE-START (BLOCK-ENTRY block_node?)* BLOCK-END
//                    ********************  *********** *             *********
//
function yaml_parser_parse_block_sequence_entry(mutable parser: &Yaml_parser_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        let mutable token = peek_token(parser)
        parser.marks = parser.marks.appending(token.start_mark)
        skip_token(parser)
    }
    let mutable token_1 = peek_token(parser)
    if token_1 == nil {
        return false
    }
    if token_1.typ == YAML_BLOCK_ENTRY_TOKEN {
        let mark = token_1.end_mark
        skip_token(parser)
        token_1 = peek_token(parser)
        if token_1 == nil {
            return false
        }
        if (token_1.typ != YAML_BLOCK_ENTRY_TOKEN) and (token_1.typ != YAML_BLOCK_END_TOKEN) {
            parser.states = parser.states.appending(YAML_PARSE_BLOCK_SEQUENCE_ENTRY_STATE)
            return yaml_parser_parse_node(parser, event, true, false)
        } else {
            parser.state = YAML_PARSE_BLOCK_SEQUENCE_ENTRY_STATE
            return yaml_parser_process_empty_scalar(parser, event, mark)
        }
    }
    if token_1.typ == YAML_BLOCK_END_TOKEN {
        parser.state = parser.states[parser.states.length() - 1]
        parser.states = parser.states[..<parser.states.length() - 1]
        parser.marks = parser.marks[..<parser.marks.length() - 1]
        *event = Yaml_event_t { typ: YAML_SEQUENCE_END_EVENT, start_mark: token_1.start_mark, end_mark: token_1.end_mark }
        skip_token(parser)
        return true
    }
    let context_mark = parser.marks[parser.marks.length() - 1]
    parser.marks = parser.marks[..<parser.marks.length() - 1]
    return yaml_parser_set_parser_error_context(parser, "while parsing a block collection", context_mark, "did not find expected '-' indicator", token_1.start_mark)
}

// Parse the productions:
// indentless_sequence  ::= (BLOCK-ENTRY block_node?)+
//                           *********** *
function yaml_parser_parse_indentless_sequence_entry(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let mutable token = peek_token(parser)
    if token == nil {
        return false
    }
    if token.typ == YAML_BLOCK_ENTRY_TOKEN {
        let mark = token.end_mark
        skip_token(parser)
        token = peek_token(parser)
        if token == nil {
            return false
        }
        if (token.typ != YAML_BLOCK_ENTRY_TOKEN) and (token.typ != YAML_KEY_TOKEN) and (token.typ != YAML_VALUE_TOKEN) and (token.typ != YAML_BLOCK_END_TOKEN) {
            parser.states = parser.states.appending(YAML_PARSE_INDENTLESS_SEQUENCE_ENTRY_STATE)
            return yaml_parser_parse_node(parser, event, true, false)
        }
        parser.state = YAML_PARSE_INDENTLESS_SEQUENCE_ENTRY_STATE
        return yaml_parser_process_empty_scalar(parser, event, mark)
    }
    parser.state = parser.states[parser.states.length() - 1]
    parser.states = parser.states[..<parser.states.length() - 1]
    *event = Yaml_event_t { typ: YAML_SEQUENCE_END_EVENT, start_mark: token.start_mark, end_mark: token.start_mark }
    return true
}

// Parse the productions:
// block_mapping        ::= BLOCK-MAPPING_START
//                          *******************
//                          ((KEY block_node_or_indentless_sequence?)?
//                            *** *
//                          (VALUE block_node_or_indentless_sequence?)?)*
//
//                          BLOCK-END
//                          *********
//
function yaml_parser_parse_block_mapping_key(mutable parser: &Yaml_parser_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        let mutable token = peek_token(parser)
        parser.marks = parser.marks.appending(token.start_mark)
        skip_token(parser)
    }
    let mutable token_1 = peek_token(parser)
    if token_1 == nil {
        return false
    }
    if token_1.typ == YAML_KEY_TOKEN {
        let mark = token_1.end_mark
        skip_token(parser)
        token_1 = peek_token(parser)
        if token_1 == nil {
            return false
        }
        if (token_1.typ != YAML_KEY_TOKEN) and (token_1.typ != YAML_VALUE_TOKEN) and (token_1.typ != YAML_BLOCK_END_TOKEN) {
            parser.states = parser.states.appending(YAML_PARSE_BLOCK_MAPPING_VALUE_STATE)
            return yaml_parser_parse_node(parser, event, true, true)
        } else {
            parser.state = YAML_PARSE_BLOCK_MAPPING_VALUE_STATE
            return yaml_parser_process_empty_scalar(parser, event, mark)
        }
    } else if token_1.typ == YAML_BLOCK_END_TOKEN {
        parser.state = parser.states[parser.states.length() - 1]
        parser.states = parser.states[..<parser.states.length() - 1]
        parser.marks = parser.marks[..<parser.marks.length() - 1]
        *event = Yaml_event_t { typ: YAML_MAPPING_END_EVENT, start_mark: token_1.start_mark, end_mark: token_1.end_mark }
        skip_token(parser)
        return true
    }
    let context_mark = parser.marks[parser.marks.length() - 1]
    parser.marks = parser.marks[..<parser.marks.length() - 1]
    return yaml_parser_set_parser_error_context(parser, "while parsing a block mapping", context_mark, "did not find expected key", token_1.start_mark)
}

// Parse the productions:
// block_mapping        ::= BLOCK-MAPPING_START
//
//                          ((KEY block_node_or_indentless_sequence?)?
//
//                          (VALUE block_node_or_indentless_sequence?)?)*
//                           ***** *
//                          BLOCK-END
//
//
function yaml_parser_parse_block_mapping_value(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let mutable token = peek_token(parser)
    if token == nil {
        return false
    }
    if token.typ == YAML_VALUE_TOKEN {
        let mark = token.end_mark
        skip_token(parser)
        token = peek_token(parser)
        if token == nil {
            return false
        }
        if (token.typ != YAML_KEY_TOKEN) and (token.typ != YAML_VALUE_TOKEN) and (token.typ != YAML_BLOCK_END_TOKEN) {
            parser.states = parser.states.appending(YAML_PARSE_BLOCK_MAPPING_KEY_STATE)
            return yaml_parser_parse_node(parser, event, true, true)
        }
        parser.state = YAML_PARSE_BLOCK_MAPPING_KEY_STATE
        return yaml_parser_process_empty_scalar(parser, event, mark)
    }
    parser.state = YAML_PARSE_BLOCK_MAPPING_KEY_STATE
    return yaml_parser_process_empty_scalar(parser, event, token.start_mark)
}

// Parse the productions:
// flow_sequence        ::= FLOW-SEQUENCE-START
//                          *******************
//                          (flow_sequence_entry FLOW-ENTRY)*
//                           *                   **********
//                          flow_sequence_entry?
//                          *
//                          FLOW-SEQUENCE-END
//                          *****************
// flow_sequence_entry  ::= flow_node | KEY flow_node? (VALUE flow_node?)?
//                          *
//
function yaml_parser_parse_flow_sequence_entry(mutable parser: &Yaml_parser_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        let mutable token = peek_token(parser)
        parser.marks = parser.marks.appending(token.start_mark)
        skip_token(parser)
    }
    let mutable token_1 = peek_token(parser)
    if token_1 == nil {
        return false
    }
    if token_1.typ != YAML_FLOW_SEQUENCE_END_TOKEN {
        if not first {
            if token_1.typ == YAML_FLOW_ENTRY_TOKEN {
                skip_token(parser)
                token_1 = peek_token(parser)
                if token_1 == nil {
                    return false
                }
            } else {
                let context_mark = parser.marks[parser.marks.length() - 1]
                parser.marks = parser.marks[..<parser.marks.length() - 1]
                return yaml_parser_set_parser_error_context(parser, "while parsing a flow sequence", context_mark, "did not find expected ',' or ']'", token_1.start_mark)
            }
        }
        if token_1.typ == YAML_KEY_TOKEN {
            parser.state = YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_KEY_STATE
            *event = Yaml_event_t { typ: YAML_MAPPING_START_EVENT, start_mark: token_1.start_mark, end_mark: token_1.end_mark, implicit: true, style: (YAML_FLOW_MAPPING_STYLE as Yaml_style_t) }
            skip_token(parser)
            return true
        } else if token_1.typ != YAML_FLOW_SEQUENCE_END_TOKEN {
            parser.states = parser.states.appending(YAML_PARSE_FLOW_SEQUENCE_ENTRY_STATE)
            return yaml_parser_parse_node(parser, event, false, false)
        }
    }
    parser.state = parser.states[parser.states.length() - 1]
    parser.states = parser.states[..<parser.states.length() - 1]
    parser.marks = parser.marks[..<parser.marks.length() - 1]
    *event = Yaml_event_t { typ: YAML_SEQUENCE_END_EVENT, start_mark: token_1.start_mark, end_mark: token_1.end_mark }
    skip_token(parser)
    return true
}

//
// Parse the productions:
// flow_sequence_entry  ::= flow_node | KEY flow_node? (VALUE flow_node?)?
//                                      *** *
//
function yaml_parser_parse_flow_sequence_entry_mapping_key(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let token = peek_token(parser)
    if token == nil {
        return false
    }
    if (token.typ != YAML_VALUE_TOKEN) and (token.typ != YAML_FLOW_ENTRY_TOKEN) and (token.typ != YAML_FLOW_SEQUENCE_END_TOKEN) {
        parser.states = parser.states.appending(YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_VALUE_STATE)
        return yaml_parser_parse_node(parser, event, false, false)
    }
    let mark = token.end_mark
    skip_token(parser)
    parser.state = YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_VALUE_STATE
    return yaml_parser_process_empty_scalar(parser, event, mark)
}

// Parse the productions:
// flow_sequence_entry  ::= flow_node | KEY flow_node? (VALUE flow_node?)?
//                                                      ***** *
//
function yaml_parser_parse_flow_sequence_entry_mapping_value(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let token = peek_token(parser)
    if token == nil {
        return false
    }
    if token.typ == YAML_VALUE_TOKEN {
        skip_token(parser)
        let token_1 = peek_token(parser)
        if token_1 == nil {
            return false
        }
        if (token_1.typ != YAML_FLOW_ENTRY_TOKEN) and (token_1.typ != YAML_FLOW_SEQUENCE_END_TOKEN) {
            parser.states = parser.states.appending(YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_END_STATE)
            return yaml_parser_parse_node(parser, event, false, false)
        }
    }
    parser.state = YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_END_STATE
    return yaml_parser_process_empty_scalar(parser, event, token.start_mark)
}

// Parse the productions:
// flow_sequence_entry  ::= flow_node | KEY flow_node? (VALUE flow_node?)?
//                                                                      *
//
function yaml_parser_parse_flow_sequence_entry_mapping_end(mutable parser: &Yaml_parser_t, event: &Yaml_event_t) -> boolean {
    let token = peek_token(parser)
    if token == nil {
        return false
    }
    parser.state = YAML_PARSE_FLOW_SEQUENCE_ENTRY_STATE
    *event = Yaml_event_t { typ: YAML_MAPPING_END_EVENT, start_mark: token.start_mark, end_mark: token.start_mark }
    return true
}

// Parse the productions:
// flow_mapping         ::= FLOW-MAPPING-START
//                          ******************
//                          (flow_mapping_entry FLOW-ENTRY)*
//                           *                  **********
//                          flow_mapping_entry?
//                          ******************
//                          FLOW-MAPPING-END
//                          ****************
// flow_mapping_entry   ::= flow_node | KEY flow_node? (VALUE flow_node?)?
//                          *           *** *
//
function yaml_parser_parse_flow_mapping_key(mutable parser: &Yaml_parser_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        let mutable token = peek_token(parser)
        parser.marks = parser.marks.appending(token.start_mark)
        skip_token(parser)
    }
    let mutable token_1 = peek_token(parser)
    if token_1 == nil {
        return false
    }
    if token_1.typ != YAML_FLOW_MAPPING_END_TOKEN {
        if not first {
            if token_1.typ == YAML_FLOW_ENTRY_TOKEN {
                skip_token(parser)
                token_1 = peek_token(parser)
                if token_1 == nil {
                    return false
                }
            } else {
                let context_mark = parser.marks[parser.marks.length() - 1]
                parser.marks = parser.marks[..<parser.marks.length() - 1]
                return yaml_parser_set_parser_error_context(parser, "while parsing a flow mapping", context_mark, "did not find expected ',' or '}'", token_1.start_mark)
            }
        }
        if token_1.typ == YAML_KEY_TOKEN {
            skip_token(parser)
            token_1 = peek_token(parser)
            if token_1 == nil {
                return false
            }
            if (token_1.typ != YAML_VALUE_TOKEN) and (token_1.typ != YAML_FLOW_ENTRY_TOKEN) and (token_1.typ != YAML_FLOW_MAPPING_END_TOKEN) {
                parser.states = parser.states.appending(YAML_PARSE_FLOW_MAPPING_VALUE_STATE)
                return yaml_parser_parse_node(parser, event, false, false)
            } else {
                parser.state = YAML_PARSE_FLOW_MAPPING_VALUE_STATE
                return yaml_parser_process_empty_scalar(parser, event, token_1.start_mark)
            }
        } else if token_1.typ != YAML_FLOW_MAPPING_END_TOKEN {
            parser.states = parser.states.appending(YAML_PARSE_FLOW_MAPPING_EMPTY_VALUE_STATE)
            return yaml_parser_parse_node(parser, event, false, false)
        }
    }
    parser.state = parser.states[parser.states.length() - 1]
    parser.states = parser.states[..<parser.states.length() - 1]
    parser.marks = parser.marks[..<parser.marks.length() - 1]
    *event = Yaml_event_t { typ: YAML_MAPPING_END_EVENT, start_mark: token_1.start_mark, end_mark: token_1.end_mark }
    skip_token(parser)
    return true
}

// Parse the productions:
// flow_mapping_entry   ::= flow_node | KEY flow_node? (VALUE flow_node?)?
//                                   *                  ***** *
//
function yaml_parser_parse_flow_mapping_value(mutable parser: &Yaml_parser_t, event: &Yaml_event_t, empty: boolean) -> boolean {
    let mutable token = peek_token(parser)
    if token == nil {
        return false
    }
    if empty {
        parser.state = YAML_PARSE_FLOW_MAPPING_KEY_STATE
        return yaml_parser_process_empty_scalar(parser, event, token.start_mark)
    }
    if token.typ == YAML_VALUE_TOKEN {
        skip_token(parser)
        token = peek_token(parser)
        if token == nil {
            return false
        }
        if (token.typ != YAML_FLOW_ENTRY_TOKEN) and (token.typ != YAML_FLOW_MAPPING_END_TOKEN) {
            parser.states = parser.states.appending(YAML_PARSE_FLOW_MAPPING_KEY_STATE)
            return yaml_parser_parse_node(parser, event, false, false)
        }
    }
    parser.state = YAML_PARSE_FLOW_MAPPING_KEY_STATE
    return yaml_parser_process_empty_scalar(parser, event, token.start_mark)
}

// Generate an empty scalar event.
function yaml_parser_process_empty_scalar(parser: &Yaml_parser_t, event: &Yaml_event_t, mark: Yaml_mark_t) -> boolean {
    *event = Yaml_event_t { typ: YAML_SCALAR_EVENT, start_mark: mark, end_mark: mark, value: nil, implicit: true, style: (YAML_PLAIN_SCALAR_STYLE as Yaml_style_t) }
    return true
}

let mutable default_tag_directives = ([Yaml_tag_directive_t]) { Yaml_tag_directive_t { handle: ("!" as [byte]), prefix: ("!" as [byte]) }, Yaml_tag_directive_t { handle: ("!!" as [byte]), prefix: ("tag:yaml.org,2002:" as [byte]) } }

// Parse directives.
function yaml_parser_process_directives(parser: &Yaml_parser_t, version_directive_ref: &&Yaml_version_directive_t, tag_directives_ref: &[Yaml_tag_directive_t]) -> boolean {
    let mutable version_directive: &Yaml_version_directive_t = nil
    let mutable tag_directives: [Yaml_tag_directive_t] = nil
    let mutable token = peek_token(parser)
    if token == nil {
        return false
    }
    while (token.typ == YAML_VERSION_DIRECTIVE_TOKEN) or (token.typ == YAML_TAG_DIRECTIVE_TOKEN) {
        if token.typ == YAML_VERSION_DIRECTIVE_TOKEN {
            if version_directive != nil {
                yaml_parser_set_parser_error(parser, "found duplicate %YAML directive", token.start_mark)
                return false
            }
            if (token.major != 1) or (token.minor != 1) {
                yaml_parser_set_parser_error(parser, "found incompatible YAML document", token.start_mark)
                return false
            }
            version_directive = &Yaml_version_directive_t { major: token.major, minor: token.minor }
        } else if token.typ == YAML_TAG_DIRECTIVE_TOKEN {
            let value = Yaml_tag_directive_t { handle: token.value, prefix: token.prefix }
            if not yaml_parser_append_tag_directive(parser, value, false, token.start_mark) {
                return false
            }
            tag_directives = tag_directives.appending(value)
        }
        skip_token(parser)
        token = peek_token(parser)
        if token == nil {
            return false
        }
    }
    for i in 0..<default_tag_directives.length() {
        if not yaml_parser_append_tag_directive(parser, default_tag_directives[i], true, token.start_mark) {
            return false
        }
    }
    if version_directive_ref != nil {
        *version_directive_ref = version_directive
    }
    if tag_directives_ref != nil {
        *tag_directives_ref = tag_directives
    }
    return true
}

// Append a tag directive to the directives stack.
function yaml_parser_append_tag_directive(mutable parser: &Yaml_parser_t, value: Yaml_tag_directive_t, allow_duplicates: boolean, mark: Yaml_mark_t) -> boolean {
    for i in 0..<parser.tag_directives.length() {
        if bytes::equal(value.handle, parser.tag_directives[i].handle) {
            if allow_duplicates {
                return true
            }
            return yaml_parser_set_parser_error(parser, "found duplicate %TAG directive", mark)
        }
    }
    let value_copy = Yaml_tag_directive_t { handle: ([byte])::with_length(value.handle.length()), prefix: ([byte])::with_length(value.prefix.length()) }
    value_copy.handle.copy_from(value.handle)
    value_copy.prefix.copy_from(value.prefix)
    parser.tag_directives = parser.tag_directives.appending(value_copy)
    return true
}
