module yaml

import bytes
import fmt

// Flush the buffer if needed.
function flush(emitter: &Yaml_emitter_t) -> boolean {
    if (emitter.buffer_pos + 5) >= emitter.buffer.length() {
        return yaml_emitter_flush(emitter)
    }
    return true
}

// Put a character to the output buffer.
function put(mutable emitter: &Yaml_emitter_t, value: byte) -> boolean {
    if ((emitter.buffer_pos + 5) >= emitter.buffer.length()) and not yaml_emitter_flush(emitter) {
        return false
    }
    emitter.buffer[emitter.buffer_pos] = value
    emitter.buffer_pos += 1
    emitter.column += 1
    return true
}

// Put a line break to the output buffer.
function put_break(mutable emitter: &Yaml_emitter_t) -> boolean {
    if ((emitter.buffer_pos + 5) >= emitter.buffer.length()) and not yaml_emitter_flush(emitter) {
        return false
    }
    when emitter.line_break is {
        YAML_CR_BREAK => {
            emitter.buffer[emitter.buffer_pos] = '\r'
            emitter.buffer_pos += 1
        }
        YAML_LN_BREAK => {
            emitter.buffer[emitter.buffer_pos] = '\n'
            emitter.buffer_pos += 1
        }
        YAML_CRLN_BREAK => {
            emitter.buffer[emitter.buffer_pos + 0] = '\r'
            emitter.buffer[emitter.buffer_pos + 1] = '\n'
            emitter.buffer_pos += 2
        }
        _ => {
            panic("unknown line break setting")
        }
    }
    emitter.column = 0
    emitter.line += 1
    return true
}

// Copy a character from a string into buffer.
function write(mutable emitter: &Yaml_emitter_t, s: [byte], i: &integer) -> boolean {
    if ((emitter.buffer_pos + 5) >= emitter.buffer.length()) and not yaml_emitter_flush(emitter) {
        return false
    }
    let p = emitter.buffer_pos
    let w = width(s[*i])
    when w is {
        4 => {
            emitter.buffer[p + 3] = s[*i + 3]
            {
                emitter.buffer[p + 2] = s[*i + 2]
                {
                    emitter.buffer[p + 1] = s[*i + 1]
                    {
                        emitter.buffer[p + 0] = s[*i + 0]
                    }
                }
            }
        }
        3 => {
            emitter.buffer[p + 2] = s[*i + 2]
            {
                emitter.buffer[p + 1] = s[*i + 1]
                {
                    emitter.buffer[p + 0] = s[*i + 0]
                }
            }
        }
        2 => {
            emitter.buffer[p + 1] = s[*i + 1]
            {
                emitter.buffer[p + 0] = s[*i + 0]
            }
        }
        1 => {
            emitter.buffer[p + 0] = s[*i + 0]
        }
        _ => {
            panic("unknown character width")
        }
    }
    emitter.column += 1
    emitter.buffer_pos += w
    *i += w
    return true
}

// Write a whole string into buffer.
function write_all(emitter: &Yaml_emitter_t, s: [byte]) -> boolean {
    {
        let i = 0
        while i < s.length() {
            if not write(emitter, s, &i) {
                return false
            }
        }
    }
    return true
}

// Copy a line break character from a string into buffer.
function write_break(mutable emitter: &Yaml_emitter_t, s: [byte], i: &integer) -> boolean {
    if s[*i] == '\n' {
        if not put_break(emitter) {
            return false
        }
        *i += 1
    } else {
        if not write(emitter, s, i) {
            return false
        }
        emitter.column = 0
        emitter.line += 1
    }
    return true
}

// Set an emitter error and return false.
function yaml_emitter_set_emitter_error(mutable emitter: &Yaml_emitter_t, problem: string) -> boolean {
    emitter.error = YAML_EMITTER_ERROR
    emitter.problem = problem
    return false
}

// Emit an event.
function yaml_emitter_emit(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    emitter.events = emitter.events.appending(*event)
    while not yaml_emitter_need_more_events(emitter) {
        let event_1 = &emitter.events[emitter.events_head]
        if not yaml_emitter_analyze_event(emitter, event_1) {
            return false
        }
        if not yaml_emitter_state_machine(emitter, event_1) {
            return false
        }
        yaml_event_delete(event_1)
        emitter.events_head += 1
    }
    return true
}

// Check if we need to accumulate more events before emitting.
//
// We accumulate extra
//  - 1 event for DOCUMENT-START
//  - 2 events for SEQUENCE-START
//  - 3 events for MAPPING-START
//
function yaml_emitter_need_more_events(emitter: &Yaml_emitter_t) -> boolean {
    if emitter.events_head == emitter.events.length() {
        return true
    }
    let mutable accumulate: integer = 0
    when emitter.events[emitter.events_head].typ is {
        YAML_DOCUMENT_START_EVENT => {
            accumulate = 1
            break
        }
        YAML_SEQUENCE_START_EVENT => {
            accumulate = 2
            break
        }
        YAML_MAPPING_START_EVENT => {
            accumulate = 3
            break
        }
        _ => {
            return false
        }
    }
    if (emitter.events.length() - emitter.events_head) > accumulate {
        return false
    }
    let mutable level: integer = 0
    {
        let mutable i = emitter.events_head
        while i < emitter.events.length() {
            when emitter.events[i].typ is {
                YAML_STREAM_START_EVENT | YAML_DOCUMENT_START_EVENT | YAML_SEQUENCE_START_EVENT | YAML_MAPPING_START_EVENT => {
                    level += 1
                }
                YAML_STREAM_END_EVENT | YAML_DOCUMENT_END_EVENT | YAML_SEQUENCE_END_EVENT | YAML_MAPPING_END_EVENT => {
                    level -= 1
                }
            }
            if level == 0 {
                return false
            }
            i += 1
        }
    }
    return true
}

// Append a directive to the directives stack.
function yaml_emitter_append_tag_directive(mutable emitter: &Yaml_emitter_t, value: &Yaml_tag_directive_t, allow_duplicates: boolean) -> boolean {
    {
        let mutable i = 0
        while i < emitter.tag_directives.length() {
            if bytes::equal(value.handle, emitter.tag_directives[i].handle) {
                if allow_duplicates {
                    return true
                }
                return yaml_emitter_set_emitter_error(emitter, "duplicate %TAG directive")
            }
            i += 1
        }
    }
    let tag_copy = Yaml_tag_directive_t { handle: ([byte])::with_length(value.handle.length()), prefix: ([byte])::with_length(value.prefix.length()) }
    tag_copy.handle.copy_from(value.handle)
    tag_copy.prefix.copy_from(value.prefix)
    emitter.tag_directives = emitter.tag_directives.appending(tag_copy)
    return true
}

// Increase the indentation level.
function yaml_emitter_increase_indent(mutable emitter: &Yaml_emitter_t, flow: boolean, indentless: boolean) -> boolean {
    emitter.indents = emitter.indents.appending(emitter.indent)
    if emitter.indent < 0 {
        if flow {
            emitter.indent = emitter.best_indent
        } else {
            emitter.indent = 0
        }
    } else if not indentless {
        emitter.indent += emitter.best_indent
    }
    return true
}

// State dispatcher.
function yaml_emitter_state_machine(emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    when emitter.state is {
        _ => {
        }
        YAML_EMIT_STREAM_START_STATE => {
            return yaml_emitter_emit_stream_start(emitter, event)
        }
        YAML_EMIT_FIRST_DOCUMENT_START_STATE => {
            return yaml_emitter_emit_document_start(emitter, event, true)
        }
        YAML_EMIT_DOCUMENT_START_STATE => {
            return yaml_emitter_emit_document_start(emitter, event, false)
        }
        YAML_EMIT_DOCUMENT_CONTENT_STATE => {
            return yaml_emitter_emit_document_content(emitter, event)
        }
        YAML_EMIT_DOCUMENT_END_STATE => {
            return yaml_emitter_emit_document_end(emitter, event)
        }
        YAML_EMIT_FLOW_SEQUENCE_FIRST_ITEM_STATE => {
            return yaml_emitter_emit_flow_sequence_item(emitter, event, true)
        }
        YAML_EMIT_FLOW_SEQUENCE_ITEM_STATE => {
            return yaml_emitter_emit_flow_sequence_item(emitter, event, false)
        }
        YAML_EMIT_FLOW_MAPPING_FIRST_KEY_STATE => {
            return yaml_emitter_emit_flow_mapping_key(emitter, event, true)
        }
        YAML_EMIT_FLOW_MAPPING_KEY_STATE => {
            return yaml_emitter_emit_flow_mapping_key(emitter, event, false)
        }
        YAML_EMIT_FLOW_MAPPING_SIMPLE_VALUE_STATE => {
            return yaml_emitter_emit_flow_mapping_value(emitter, event, true)
        }
        YAML_EMIT_FLOW_MAPPING_VALUE_STATE => {
            return yaml_emitter_emit_flow_mapping_value(emitter, event, false)
        }
        YAML_EMIT_BLOCK_SEQUENCE_FIRST_ITEM_STATE => {
            return yaml_emitter_emit_block_sequence_item(emitter, event, true)
        }
        YAML_EMIT_BLOCK_SEQUENCE_ITEM_STATE => {
            return yaml_emitter_emit_block_sequence_item(emitter, event, false)
        }
        YAML_EMIT_BLOCK_MAPPING_FIRST_KEY_STATE => {
            return yaml_emitter_emit_block_mapping_key(emitter, event, true)
        }
        YAML_EMIT_BLOCK_MAPPING_KEY_STATE => {
            return yaml_emitter_emit_block_mapping_key(emitter, event, false)
        }
        YAML_EMIT_BLOCK_MAPPING_SIMPLE_VALUE_STATE => {
            return yaml_emitter_emit_block_mapping_value(emitter, event, true)
        }
        YAML_EMIT_BLOCK_MAPPING_VALUE_STATE => {
            return yaml_emitter_emit_block_mapping_value(emitter, event, false)
        }
        YAML_EMIT_END_STATE => {
            return yaml_emitter_set_emitter_error(emitter, "expected nothing after STREAM-END")
        }
    }
    panic("invalid emitter state")
}

// Expect STREAM-START.
function yaml_emitter_emit_stream_start(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    if event.typ != YAML_STREAM_START_EVENT {
        return yaml_emitter_set_emitter_error(emitter, "expected STREAM-START")
    }
    if emitter.encoding == YAML_ANY_ENCODING {
        emitter.encoding = event.encoding
        if emitter.encoding == YAML_ANY_ENCODING {
            emitter.encoding = YAML_UTF8_ENCODING
        }
    }
    if (emitter.best_indent < 2) or (emitter.best_indent > 9) {
        emitter.best_indent = 2
    }
    if (emitter.best_width >= 0) and (emitter.best_width <= (emitter.best_indent * 2)) {
        emitter.best_width = 80
    }
    if emitter.best_width < 0 {
        emitter.best_width = (1 << 31) - 1
    }
    if emitter.line_break == YAML_ANY_BREAK {
        emitter.line_break = YAML_LN_BREAK
    }
    emitter.indent = -1
    emitter.line = 0
    emitter.column = 0
    emitter.whitespace = true
    emitter.indention = true
    if emitter.encoding != YAML_UTF8_ENCODING {
        if not yaml_emitter_write_bom(emitter) {
            return false
        }
    }
    emitter.state = YAML_EMIT_FIRST_DOCUMENT_START_STATE
    return true
}

// Expect DOCUMENT-START or STREAM-END.
function yaml_emitter_emit_document_start(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if event.typ == YAML_DOCUMENT_START_EVENT {
        if event.version_directive != nil {
            if not yaml_emitter_analyze_version_directive(emitter, event.version_directive) {
                return false
            }
        }
        {
            let mutable i = 0
            while i < event.tag_directives.length() {
                let tag_directive = &event.tag_directives[i]
                if not yaml_emitter_analyze_tag_directive(emitter, tag_directive) {
                    return false
                }
                if not yaml_emitter_append_tag_directive(emitter, tag_directive, false) {
                    return false
                }
                i += 1
            }
        }
        {
            let mutable i_1 = 0
            while i_1 < default_tag_directives.length() {
                let tag_directive_1 = &default_tag_directives[i_1]
                if not yaml_emitter_append_tag_directive(emitter, tag_directive_1, true) {
                    return false
                }
                i_1 += 1
            }
        }
        let mutable implicit = event.implicit
        if not first or emitter.canonical {
            implicit = false
        }
        if emitter.open_ended and ((event.version_directive != nil) or (event.tag_directives.length() > 0)) {
            if not yaml_emitter_write_indicator(emitter, ("..." as [byte]), true, false, false) {
                return false
            }
            if not yaml_emitter_write_indent(emitter) {
                return false
            }
        }
        if event.version_directive != nil {
            implicit = false
            if not yaml_emitter_write_indicator(emitter, ("%YAML" as [byte]), true, false, false) {
                return false
            }
            if not yaml_emitter_write_indicator(emitter, ("1.1" as [byte]), true, false, false) {
                return false
            }
            if not yaml_emitter_write_indent(emitter) {
                return false
            }
        }
        if event.tag_directives.length() > 0 {
            implicit = false
            {
                let mutable i_2 = 0
                while i_2 < event.tag_directives.length() {
                    let tag_directive_2 = &event.tag_directives[i_2]
                    if not yaml_emitter_write_indicator(emitter, ("%TAG" as [byte]), true, false, false) {
                        return false
                    }
                    if not yaml_emitter_write_tag_handle(emitter, tag_directive_2.handle) {
                        return false
                    }
                    if not yaml_emitter_write_tag_content(emitter, tag_directive_2.prefix, true) {
                        return false
                    }
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                    i_2 += 1
                }
            }
        }
        if yaml_emitter_check_empty_document(emitter) {
            implicit = false
        }
        if not implicit {
            if not yaml_emitter_write_indent(emitter) {
                return false
            }
            if not yaml_emitter_write_indicator(emitter, ("---" as [byte]), true, false, false) {
                return false
            }
            if emitter.canonical {
                if not yaml_emitter_write_indent(emitter) {
                    return false
                }
            }
        }
        emitter.state = YAML_EMIT_DOCUMENT_CONTENT_STATE
        return true
    }
    if event.typ == YAML_STREAM_END_EVENT {
        if emitter.open_ended {
            if not yaml_emitter_write_indicator(emitter, ("..." as [byte]), true, false, false) {
                return false
            }
            if not yaml_emitter_write_indent(emitter) {
                return false
            }
        }
        if not yaml_emitter_flush(emitter) {
            return false
        }
        emitter.state = YAML_EMIT_END_STATE
        return true
    }
    return yaml_emitter_set_emitter_error(emitter, "expected DOCUMENT-START or STREAM-END")
}

// Expect the root node.
function yaml_emitter_emit_document_content(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    emitter.states = emitter.states.appending(YAML_EMIT_DOCUMENT_END_STATE)
    return yaml_emitter_emit_node(emitter, event, true, false, false, false)
}

// Expect DOCUMENT-END.
function yaml_emitter_emit_document_end(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    if event.typ != YAML_DOCUMENT_END_EVENT {
        return yaml_emitter_set_emitter_error(emitter, "expected DOCUMENT-END")
    }
    if not yaml_emitter_write_indent(emitter) {
        return false
    }
    if not event.implicit {
        if not yaml_emitter_write_indicator(emitter, ("..." as [byte]), true, false, false) {
            return false
        }
        if not yaml_emitter_write_indent(emitter) {
            return false
        }
    }
    if not yaml_emitter_flush(emitter) {
        return false
    }
    emitter.state = YAML_EMIT_DOCUMENT_START_STATE
    emitter.tag_directives = emitter.tag_directives[..<0]
    return true
}

// Expect a flow item node.
function yaml_emitter_emit_flow_sequence_item(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        if not yaml_emitter_write_indicator(emitter, ([byte]) { '[' }, true, true, false) {
            return false
        }
        if not yaml_emitter_increase_indent(emitter, true, false) {
            return false
        }
        emitter.flow_level += 1
    }
    if event.typ == YAML_SEQUENCE_END_EVENT {
        emitter.flow_level -= 1
        emitter.indent = emitter.indents[emitter.indents.length() - 1]
        emitter.indents = emitter.indents[..<emitter.indents.length() - 1]
        if emitter.canonical and not first {
            if not yaml_emitter_write_indicator(emitter, ([byte]) { ',' }, false, false, false) {
                return false
            }
            if not yaml_emitter_write_indent(emitter) {
                return false
            }
        }
        if not yaml_emitter_write_indicator(emitter, ([byte]) { ']' }, false, false, false) {
            return false
        }
        emitter.state = emitter.states[emitter.states.length() - 1]
        emitter.states = emitter.states[..<emitter.states.length() - 1]
        return true
    }
    if not first {
        if not yaml_emitter_write_indicator(emitter, ([byte]) { ',' }, false, false, false) {
            return false
        }
    }
    if emitter.canonical or (emitter.column > emitter.best_width) {
        if not yaml_emitter_write_indent(emitter) {
            return false
        }
    }
    emitter.states = emitter.states.appending(YAML_EMIT_FLOW_SEQUENCE_ITEM_STATE)
    return yaml_emitter_emit_node(emitter, event, false, true, false, false)
}

// Expect a flow key node.
function yaml_emitter_emit_flow_mapping_key(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        if not yaml_emitter_write_indicator(emitter, ([byte]) { '{' }, true, true, false) {
            return false
        }
        if not yaml_emitter_increase_indent(emitter, true, false) {
            return false
        }
        emitter.flow_level += 1
    }
    if event.typ == YAML_MAPPING_END_EVENT {
        emitter.flow_level -= 1
        emitter.indent = emitter.indents[emitter.indents.length() - 1]
        emitter.indents = emitter.indents[..<emitter.indents.length() - 1]
        if emitter.canonical and not first {
            if not yaml_emitter_write_indicator(emitter, ([byte]) { ',' }, false, false, false) {
                return false
            }
            if not yaml_emitter_write_indent(emitter) {
                return false
            }
        }
        if not yaml_emitter_write_indicator(emitter, ([byte]) { '}' }, false, false, false) {
            return false
        }
        emitter.state = emitter.states[emitter.states.length() - 1]
        emitter.states = emitter.states[..<emitter.states.length() - 1]
        return true
    }
    if not first {
        if not yaml_emitter_write_indicator(emitter, ([byte]) { ',' }, false, false, false) {
            return false
        }
    }
    if emitter.canonical or (emitter.column > emitter.best_width) {
        if not yaml_emitter_write_indent(emitter) {
            return false
        }
    }
    if not emitter.canonical and yaml_emitter_check_simple_key(emitter) {
        emitter.states = emitter.states.appending(YAML_EMIT_FLOW_MAPPING_SIMPLE_VALUE_STATE)
        return yaml_emitter_emit_node(emitter, event, false, false, true, true)
    }
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '?' }, true, false, false) {
        return false
    }
    emitter.states = emitter.states.appending(YAML_EMIT_FLOW_MAPPING_VALUE_STATE)
    return yaml_emitter_emit_node(emitter, event, false, false, true, false)
}

// Expect a flow value node.
function yaml_emitter_emit_flow_mapping_value(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, simple: boolean) -> boolean {
    if simple {
        if not yaml_emitter_write_indicator(emitter, ([byte]) { ':' }, false, false, false) {
            return false
        }
    } else {
        if emitter.canonical or (emitter.column > emitter.best_width) {
            if not yaml_emitter_write_indent(emitter) {
                return false
            }
        }
        if not yaml_emitter_write_indicator(emitter, ([byte]) { ':' }, true, false, false) {
            return false
        }
    }
    emitter.states = emitter.states.appending(YAML_EMIT_FLOW_MAPPING_KEY_STATE)
    return yaml_emitter_emit_node(emitter, event, false, false, true, false)
}

// Expect a block item node.
function yaml_emitter_emit_block_sequence_item(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        if not yaml_emitter_increase_indent(emitter, false, emitter.mapping_context and not emitter.indention) {
            return false
        }
    }
    if event.typ == YAML_SEQUENCE_END_EVENT {
        emitter.indent = emitter.indents[emitter.indents.length() - 1]
        emitter.indents = emitter.indents[..<emitter.indents.length() - 1]
        emitter.state = emitter.states[emitter.states.length() - 1]
        emitter.states = emitter.states[..<emitter.states.length() - 1]
        return true
    }
    if not yaml_emitter_write_indent(emitter) {
        return false
    }
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '-' }, true, false, true) {
        return false
    }
    emitter.states = emitter.states.appending(YAML_EMIT_BLOCK_SEQUENCE_ITEM_STATE)
    return yaml_emitter_emit_node(emitter, event, false, true, false, false)
}

// Expect a block key node.
function yaml_emitter_emit_block_mapping_key(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, first: boolean) -> boolean {
    if first {
        if not yaml_emitter_increase_indent(emitter, false, false) {
            return false
        }
    }
    if event.typ == YAML_MAPPING_END_EVENT {
        emitter.indent = emitter.indents[emitter.indents.length() - 1]
        emitter.indents = emitter.indents[..<emitter.indents.length() - 1]
        emitter.state = emitter.states[emitter.states.length() - 1]
        emitter.states = emitter.states[..<emitter.states.length() - 1]
        return true
    }
    if not yaml_emitter_write_indent(emitter) {
        return false
    }
    if yaml_emitter_check_simple_key(emitter) {
        emitter.states = emitter.states.appending(YAML_EMIT_BLOCK_MAPPING_SIMPLE_VALUE_STATE)
        return yaml_emitter_emit_node(emitter, event, false, false, true, true)
    }
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '?' }, true, false, true) {
        return false
    }
    emitter.states = emitter.states.appending(YAML_EMIT_BLOCK_MAPPING_VALUE_STATE)
    return yaml_emitter_emit_node(emitter, event, false, false, true, false)
}

// Expect a block value node.
function yaml_emitter_emit_block_mapping_value(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, simple: boolean) -> boolean {
    if simple {
        if not yaml_emitter_write_indicator(emitter, ([byte]) { ':' }, false, false, false) {
            return false
        }
    } else {
        if not yaml_emitter_write_indent(emitter) {
            return false
        }
        if not yaml_emitter_write_indicator(emitter, ([byte]) { ':' }, true, false, true) {
            return false
        }
    }
    emitter.states = emitter.states.appending(YAML_EMIT_BLOCK_MAPPING_KEY_STATE)
    return yaml_emitter_emit_node(emitter, event, false, false, true, false)
}

// Expect a node.
function yaml_emitter_emit_node(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t, root: boolean, sequence: boolean, mapping: boolean, simple_key: boolean) -> boolean {
    emitter.root_context = root
    emitter.sequence_context = sequence
    emitter.mapping_context = mapping
    emitter.simple_key_context = simple_key
    when event.typ is {
        YAML_ALIAS_EVENT => {
            return yaml_emitter_emit_alias(emitter, event)
        }
        YAML_SCALAR_EVENT => {
            return yaml_emitter_emit_scalar(emitter, event)
        }
        YAML_SEQUENCE_START_EVENT => {
            return yaml_emitter_emit_sequence_start(emitter, event)
        }
        YAML_MAPPING_START_EVENT => {
            return yaml_emitter_emit_mapping_start(emitter, event)
        }
        _ => {
            return yaml_emitter_set_emitter_error(emitter, fmt::sprintf("expected SCALAR, SEQUENCE-START, MAPPING-START, or ALIAS, but got %v", event.typ))
        }
    }
}

// Expect ALIAS.
function yaml_emitter_emit_alias(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    if not yaml_emitter_process_anchor(emitter) {
        return false
    }
    emitter.state = emitter.states[emitter.states.length() - 1]
    emitter.states = emitter.states[..<emitter.states.length() - 1]
    return true
}

// Expect SCALAR.
function yaml_emitter_emit_scalar(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    if not yaml_emitter_select_scalar_style(emitter, event) {
        return false
    }
    if not yaml_emitter_process_anchor(emitter) {
        return false
    }
    if not yaml_emitter_process_tag(emitter) {
        return false
    }
    if not yaml_emitter_increase_indent(emitter, true, false) {
        return false
    }
    if not yaml_emitter_process_scalar(emitter) {
        return false
    }
    emitter.indent = emitter.indents[emitter.indents.length() - 1]
    emitter.indents = emitter.indents[..<emitter.indents.length() - 1]
    emitter.state = emitter.states[emitter.states.length() - 1]
    emitter.states = emitter.states[..<emitter.states.length() - 1]
    return true
}

// Expect SEQUENCE-START.
function yaml_emitter_emit_sequence_start(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    if not yaml_emitter_process_anchor(emitter) {
        return false
    }
    if not yaml_emitter_process_tag(emitter) {
        return false
    }
    if (emitter.flow_level > 0) or emitter.canonical or (event.sequence_style() == YAML_FLOW_SEQUENCE_STYLE) or yaml_emitter_check_empty_sequence(emitter) {
        emitter.state = YAML_EMIT_FLOW_SEQUENCE_FIRST_ITEM_STATE
    } else {
        emitter.state = YAML_EMIT_BLOCK_SEQUENCE_FIRST_ITEM_STATE
    }
    return true
}

// Expect MAPPING-START.
function yaml_emitter_emit_mapping_start(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    if not yaml_emitter_process_anchor(emitter) {
        return false
    }
    if not yaml_emitter_process_tag(emitter) {
        return false
    }
    if (emitter.flow_level > 0) or emitter.canonical or (event.mapping_style() == YAML_FLOW_MAPPING_STYLE) or yaml_emitter_check_empty_mapping(emitter) {
        emitter.state = YAML_EMIT_FLOW_MAPPING_FIRST_KEY_STATE
    } else {
        emitter.state = YAML_EMIT_BLOCK_MAPPING_FIRST_KEY_STATE
    }
    return true
}

// Check if the document content is an empty scalar.
function yaml_emitter_check_empty_document(emitter: &Yaml_emitter_t) -> boolean {
    return false
}

// Check if the next events represent an empty sequence.
function yaml_emitter_check_empty_sequence(emitter: &Yaml_emitter_t) -> boolean {
    if (emitter.events.length() - emitter.events_head) < 2 {
        return false
    }
    return (emitter.events[emitter.events_head].typ == YAML_SEQUENCE_START_EVENT) and (emitter.events[emitter.events_head + 1].typ == YAML_SEQUENCE_END_EVENT)
}

// Check if the next events represent an empty mapping.
function yaml_emitter_check_empty_mapping(emitter: &Yaml_emitter_t) -> boolean {
    if (emitter.events.length() - emitter.events_head) < 2 {
        return false
    }
    return (emitter.events[emitter.events_head].typ == YAML_MAPPING_START_EVENT) and (emitter.events[emitter.events_head + 1].typ == YAML_MAPPING_END_EVENT)
}

// Check if the next node can be expressed as a simple key.
function yaml_emitter_check_simple_key(emitter: &Yaml_emitter_t) -> boolean {
    let mutable length = 0
    when emitter.events[emitter.events_head].typ is {
        YAML_ALIAS_EVENT => {
            length += emitter.anchor_data.anchor.length()
        }
        YAML_SCALAR_EVENT => {
            if emitter.scalar_data.multiline {
                return false
            }
            length += emitter.anchor_data.anchor.length() + emitter.tag_data.handle.length() + emitter.tag_data.suffix.length() + emitter.scalar_data.value.length()
        }
        YAML_SEQUENCE_START_EVENT => {
            if not yaml_emitter_check_empty_sequence(emitter) {
                return false
            }
            length += emitter.anchor_data.anchor.length() + emitter.tag_data.handle.length() + emitter.tag_data.suffix.length()
        }
        YAML_MAPPING_START_EVENT => {
            if not yaml_emitter_check_empty_mapping(emitter) {
                return false
            }
            length += emitter.anchor_data.anchor.length() + emitter.tag_data.handle.length() + emitter.tag_data.suffix.length()
        }
        _ => {
            return false
        }
    }
    return length <= 128
}

// Determine an acceptable scalar style.
function yaml_emitter_select_scalar_style(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    let no_tag = (emitter.tag_data.handle.length() == 0) and (emitter.tag_data.suffix.length() == 0)
    if no_tag and not event.implicit and not event.quoted_implicit {
        return yaml_emitter_set_emitter_error(emitter, "neither tag nor implicit flags are specified")
    }
    let mutable style = event.scalar_style()
    if style == YAML_ANY_SCALAR_STYLE {
        style = YAML_PLAIN_SCALAR_STYLE
    }
    if emitter.canonical {
        style = YAML_DOUBLE_QUOTED_SCALAR_STYLE
    }
    if emitter.simple_key_context and emitter.scalar_data.multiline {
        style = YAML_DOUBLE_QUOTED_SCALAR_STYLE
    }
    if style == YAML_PLAIN_SCALAR_STYLE {
        if ((emitter.flow_level > 0) and not emitter.scalar_data.flow_plain_allowed) or ((emitter.flow_level == 0) and not emitter.scalar_data.block_plain_allowed) {
            style = YAML_SINGLE_QUOTED_SCALAR_STYLE
        }
        if (emitter.scalar_data.value.length() == 0) and ((emitter.flow_level > 0) or emitter.simple_key_context) {
            style = YAML_SINGLE_QUOTED_SCALAR_STYLE
        }
        if no_tag and not event.implicit {
            style = YAML_SINGLE_QUOTED_SCALAR_STYLE
        }
    }
    if style == YAML_SINGLE_QUOTED_SCALAR_STYLE {
        if not emitter.scalar_data.single_quoted_allowed {
            style = YAML_DOUBLE_QUOTED_SCALAR_STYLE
        }
    }
    if (style == YAML_LITERAL_SCALAR_STYLE) or (style == YAML_FOLDED_SCALAR_STYLE) {
        if not emitter.scalar_data.block_allowed or (emitter.flow_level > 0) or emitter.simple_key_context {
            style = YAML_DOUBLE_QUOTED_SCALAR_STYLE
        }
    }
    if no_tag and not event.quoted_implicit and (style != YAML_PLAIN_SCALAR_STYLE) {
        emitter.tag_data.handle = ([byte]) { '!' }
    }
    emitter.scalar_data.style = style
    return true
}

// Write an anchor.
function yaml_emitter_process_anchor(emitter: &Yaml_emitter_t) -> boolean {
    if emitter.anchor_data.anchor == nil {
        return true
    }
    let mutable c = ([byte]) { '&' }
    if emitter.anchor_data.alias {
        c[0] = '*'
    }
    if not yaml_emitter_write_indicator(emitter, c, true, false, false) {
        return false
    }
    return yaml_emitter_write_anchor(emitter, emitter.anchor_data.anchor)
}

// Write a tag.
function yaml_emitter_process_tag(emitter: &Yaml_emitter_t) -> boolean {
    if (emitter.tag_data.handle.length() == 0) and (emitter.tag_data.suffix.length() == 0) {
        return true
    }
    if emitter.tag_data.handle.length() > 0 {
        if not yaml_emitter_write_tag_handle(emitter, emitter.tag_data.handle) {
            return false
        }
        if emitter.tag_data.suffix.length() > 0 {
            if not yaml_emitter_write_tag_content(emitter, emitter.tag_data.suffix, false) {
                return false
            }
        }
    } else {
        if not yaml_emitter_write_indicator(emitter, ("!<" as [byte]), true, false, false) {
            return false
        }
        if not yaml_emitter_write_tag_content(emitter, emitter.tag_data.suffix, false) {
            return false
        }
        if not yaml_emitter_write_indicator(emitter, ([byte]) { '>' }, false, false, false) {
            return false
        }
    }
    return true
}

// Write a scalar.
function yaml_emitter_process_scalar(emitter: &Yaml_emitter_t) -> boolean {
    when emitter.scalar_data.style is {
        YAML_PLAIN_SCALAR_STYLE => {
            return yaml_emitter_write_plain_scalar(emitter, emitter.scalar_data.value, not emitter.simple_key_context)
        }
        YAML_SINGLE_QUOTED_SCALAR_STYLE => {
            return yaml_emitter_write_single_quoted_scalar(emitter, emitter.scalar_data.value, not emitter.simple_key_context)
        }
        YAML_DOUBLE_QUOTED_SCALAR_STYLE => {
            return yaml_emitter_write_double_quoted_scalar(emitter, emitter.scalar_data.value, not emitter.simple_key_context)
        }
        YAML_LITERAL_SCALAR_STYLE => {
            return yaml_emitter_write_literal_scalar(emitter, emitter.scalar_data.value)
        }
        YAML_FOLDED_SCALAR_STYLE => {
            return yaml_emitter_write_folded_scalar(emitter, emitter.scalar_data.value)
        }
    }
    panic("unknown scalar style")
}

// Check if a %YAML directive is valid.
function yaml_emitter_analyze_version_directive(emitter: &Yaml_emitter_t, version_directive: &Yaml_version_directive_t) -> boolean {
    if (version_directive.major != 1) or (version_directive.minor != 1) {
        return yaml_emitter_set_emitter_error(emitter, "incompatible %YAML directive")
    }
    return true
}

// Check if a %TAG directive is valid.
function yaml_emitter_analyze_tag_directive(emitter: &Yaml_emitter_t, tag_directive: &Yaml_tag_directive_t) -> boolean {
    let handle = tag_directive.handle
    let prefix = tag_directive.prefix
    if handle.length() == 0 {
        return yaml_emitter_set_emitter_error(emitter, "tag handle must not be empty")
    }
    if handle[0] != '!' {
        return yaml_emitter_set_emitter_error(emitter, "tag handle must start with '!'")
    }
    if handle[handle.length() - 1] != '!' {
        return yaml_emitter_set_emitter_error(emitter, "tag handle must end with '!'")
    }
    {
        let mutable i = 1
        while i < (handle.length() - 1) {
            if not is_alpha(handle, i) {
                return yaml_emitter_set_emitter_error(emitter, "tag handle must contain alphanumerical characters only")
            }
            i += width(handle[i])
        }
    }
    if prefix.length() == 0 {
        return yaml_emitter_set_emitter_error(emitter, "tag prefix must not be empty")
    }
    return true
}

// Check if an anchor is valid.
function yaml_emitter_analyze_anchor(mutable emitter: &Yaml_emitter_t, anchor: [byte], alias_: boolean) -> boolean {
    if anchor.length() == 0 {
        let mutable problem = "anchor value must not be empty"
        if alias_ {
            problem = "alias value must not be empty"
        }
        return yaml_emitter_set_emitter_error(emitter, problem)
    }
    {
        let mutable i = 0
        while i < anchor.length() {
            if not is_alpha(anchor, i) {
                let mutable problem_1 = "anchor value must contain alphanumerical characters only"
                if alias_ {
                    problem_1 = "alias value must contain alphanumerical characters only"
                }
                return yaml_emitter_set_emitter_error(emitter, problem_1)
            }
            i += width(anchor[i])
        }
    }
    emitter.anchor_data.anchor = anchor
    emitter.anchor_data.alias = alias_
    return true
}

// Check if a tag is valid.
function yaml_emitter_analyze_tag(mutable emitter: &Yaml_emitter_t, tag: [byte]) -> boolean {
    if tag.length() == 0 {
        return yaml_emitter_set_emitter_error(emitter, "tag value must not be empty")
    }
    {
        let mutable i = 0
        while i < emitter.tag_directives.length() {
            let tag_directive = &emitter.tag_directives[i]
            if bytes::has_prefix(tag, tag_directive.prefix) {
                emitter.tag_data.handle = tag_directive.handle
                emitter.tag_data.suffix = tag[tag_directive.prefix.length()..]
                return true
            }
            i += 1
        }
    }
    emitter.tag_data.suffix = tag
    return true
}

// Check if a scalar is valid.
function yaml_emitter_analyze_scalar(mutable emitter: &Yaml_emitter_t, value: [byte]) -> boolean {
    let mutable block_indicators = false
    let mutable flow_indicators = false
    let mutable line_breaks = false
    let mutable special_characters = false
    let mutable leading_space = false
    let mutable leading_break = false
    let mutable trailing_space = false
    let mutable trailing_break = false
    let mutable break_space = false
    let mutable space_break = false
    let mutable preceded_by_whitespace = false
    let mutable followed_by_whitespace = false
    let mutable previous_space = false
    let mutable previous_break = false
    emitter.scalar_data.value = value
    if value.length() == 0 {
        emitter.scalar_data.multiline = false
        emitter.scalar_data.flow_plain_allowed = false
        emitter.scalar_data.block_plain_allowed = true
        emitter.scalar_data.single_quoted_allowed = true
        emitter.scalar_data.block_allowed = false
        return true
    }
    if (value.length() >= 3) and (((value[0] == '-') and (value[1] == '-') and (value[2] == '-')) or ((value[0] == '.') and (value[1] == '.') and (value[2] == '.'))) {
        block_indicators = true
        flow_indicators = true
    }
    preceded_by_whitespace = true
    {
        let (mutable i, mutable w) = (0, 0)
        while i < value.length() {
            w = width(value[i])
            followed_by_whitespace = ((i + w) >= value.length()) or is_blank(value, i + w)
            if i == 0 {
                when value[i] is {
                    '#' | ',' | '[' | ']' | '{' | '}' | '&' | '*' | '!' | '|' | '>' | '\'' | '"' | '%' | '@' | '`' => {
                        flow_indicators = true
                        block_indicators = true
                    }
                    '?' | ':' => {
                        flow_indicators = true
                        if followed_by_whitespace {
                            block_indicators = true
                        }
                    }
                    '-' => {
                        if followed_by_whitespace {
                            flow_indicators = true
                            block_indicators = true
                        }
                    }
                }
            } else {
                when value[i] is {
                    ',' | '?' | '[' | ']' | '{' | '}' => {
                        flow_indicators = true
                    }
                    ':' => {
                        flow_indicators = true
                        if followed_by_whitespace {
                            block_indicators = true
                        }
                    }
                    '#' => {
                        if preceded_by_whitespace {
                            flow_indicators = true
                            block_indicators = true
                        }
                    }
                }
            }
            if not is_printable(value, i) or (not is_ascii(value, i) and not emitter.unicode) {
                special_characters = true
            }
            if is_space(value, i) {
                if i == 0 {
                    leading_space = true
                }
                if (i + width(value[i])) == value.length() {
                    trailing_space = true
                }
                if previous_break {
                    break_space = true
                }
                previous_space = true
                previous_break = false
            } else if is_break(value, i) {
                line_breaks = true
                if i == 0 {
                    leading_break = true
                }
                if (i + width(value[i])) == value.length() {
                    trailing_break = true
                }
                if previous_space {
                    space_break = true
                }
                previous_space = false
                previous_break = true
            } else {
                previous_space = false
                previous_break = false
            }
            preceded_by_whitespace = is_blankz(value, i)
            i += w
        }
    }
    emitter.scalar_data.multiline = line_breaks
    emitter.scalar_data.flow_plain_allowed = true
    emitter.scalar_data.block_plain_allowed = true
    emitter.scalar_data.single_quoted_allowed = true
    emitter.scalar_data.block_allowed = true
    if leading_space or leading_break or trailing_space or trailing_break {
        emitter.scalar_data.flow_plain_allowed = false
        emitter.scalar_data.block_plain_allowed = false
    }
    if trailing_space {
        emitter.scalar_data.block_allowed = false
    }
    if break_space {
        emitter.scalar_data.flow_plain_allowed = false
        emitter.scalar_data.block_plain_allowed = false
        emitter.scalar_data.single_quoted_allowed = false
    }
    if space_break or special_characters {
        emitter.scalar_data.flow_plain_allowed = false
        emitter.scalar_data.block_plain_allowed = false
        emitter.scalar_data.single_quoted_allowed = false
        emitter.scalar_data.block_allowed = false
    }
    if line_breaks {
        emitter.scalar_data.flow_plain_allowed = false
        emitter.scalar_data.block_plain_allowed = false
    }
    if flow_indicators {
        emitter.scalar_data.flow_plain_allowed = false
    }
    if block_indicators {
        emitter.scalar_data.block_plain_allowed = false
    }
    return true
}

// Check if the event data is valid.
function yaml_emitter_analyze_event(mutable emitter: &Yaml_emitter_t, event: &Yaml_event_t) -> boolean {
    emitter.anchor_data.anchor = nil
    emitter.tag_data.handle = nil
    emitter.tag_data.suffix = nil
    emitter.scalar_data.value = nil
    when event.typ is {
        YAML_ALIAS_EVENT => {
            if not yaml_emitter_analyze_anchor(emitter, event.anchor, true) {
                return false
            }
        }
        YAML_SCALAR_EVENT => {
            if event.anchor.length() > 0 {
                if not yaml_emitter_analyze_anchor(emitter, event.anchor, false) {
                    return false
                }
            }
            if (event.tag.length() > 0) and (emitter.canonical or (not event.implicit and not event.quoted_implicit)) {
                if not yaml_emitter_analyze_tag(emitter, event.tag) {
                    return false
                }
            }
            if not yaml_emitter_analyze_scalar(emitter, event.value) {
                return false
            }
        }
        YAML_SEQUENCE_START_EVENT => {
            if event.anchor.length() > 0 {
                if not yaml_emitter_analyze_anchor(emitter, event.anchor, false) {
                    return false
                }
            }
            if (event.tag.length() > 0) and (emitter.canonical or not event.implicit) {
                if not yaml_emitter_analyze_tag(emitter, event.tag) {
                    return false
                }
            }
        }
        YAML_MAPPING_START_EVENT => {
            if event.anchor.length() > 0 {
                if not yaml_emitter_analyze_anchor(emitter, event.anchor, false) {
                    return false
                }
            }
            if (event.tag.length() > 0) and (emitter.canonical or not event.implicit) {
                if not yaml_emitter_analyze_tag(emitter, event.tag) {
                    return false
                }
            }
        }
    }
    return true
}

// Write the BOM character.
function yaml_emitter_write_bom(mutable emitter: &Yaml_emitter_t) -> boolean {
    if not flush(emitter) {
        return false
    }
    let pos = emitter.buffer_pos
    emitter.buffer[pos + 0] = '\xEF'
    emitter.buffer[pos + 1] = '\xBB'
    emitter.buffer[pos + 2] = '\xBF'
    emitter.buffer_pos += 3
    return true
}

function yaml_emitter_write_indent(mutable emitter: &Yaml_emitter_t) -> boolean {
    let mutable indent = emitter.indent
    if indent < 0 {
        indent = 0
    }
    if not emitter.indention or (emitter.column > indent) or ((emitter.column == indent) and not emitter.whitespace) {
        if not put_break(emitter) {
            return false
        }
    }
    while emitter.column < indent {
        if not put(emitter, ' ') {
            return false
        }
    }
    emitter.whitespace = true
    emitter.indention = true
    return true
}

function yaml_emitter_write_indicator(mutable emitter: &Yaml_emitter_t, indicator: [byte], need_whitespace: boolean, is_whitespace: boolean, is_indention: boolean) -> boolean {
    if need_whitespace and not emitter.whitespace {
        if not put(emitter, ' ') {
            return false
        }
    }
    if not write_all(emitter, indicator) {
        return false
    }
    emitter.whitespace = is_whitespace
    emitter.indention = (emitter.indention and is_indention)
    emitter.open_ended = false
    return true
}

function yaml_emitter_write_anchor(mutable emitter: &Yaml_emitter_t, value: [byte]) -> boolean {
    if not write_all(emitter, value) {
        return false
    }
    emitter.whitespace = false
    emitter.indention = false
    return true
}

function yaml_emitter_write_tag_handle(mutable emitter: &Yaml_emitter_t, value: [byte]) -> boolean {
    if not emitter.whitespace {
        if not put(emitter, ' ') {
            return false
        }
    }
    if not write_all(emitter, value) {
        return false
    }
    emitter.whitespace = false
    emitter.indention = false
    return true
}

function yaml_emitter_write_tag_content(mutable emitter: &Yaml_emitter_t, value: [byte], need_whitespace: boolean) -> boolean {
    if need_whitespace and not emitter.whitespace {
        if not put(emitter, ' ') {
            return false
        }
    }
    {
        let mutable i = 0
        while i < value.length() {
            let mutable must_write: boolean = false
            when value[i] is {
                ';' | '/' | '?' | ':' | '@' | '&' | '=' | '+' | '$' | ',' | '_' | '.' | '~' | '*' | '\'' | '(' | ')' | '[' | ']' => {
                    must_write = true
                }
                _ => {
                    must_write = is_alpha(value, i)
                }
            }
            if must_write {
                if not write(emitter, value, &i) {
                    return false
                }
            } else {
                let w = width(value[i])
                {
                    let mutable k = 0
                    while k < w {
                        let octet = value[i]
                        i += 1
                        if not put(emitter, '%') {
                            return false
                        }
                        let mutable c = octet >> 4
                        if c < 10 {
                            c += '0'
                        } else {
                            c += 'A' - 10
                        }
                        if not put(emitter, c) {
                            return false
                        }
                        c = octet & 0x0f
                        if c < 10 {
                            c += '0'
                        } else {
                            c += 'A' - 10
                        }
                        if not put(emitter, c) {
                            return false
                        }
                        k += 1
                    }
                }
            }
        }
    }
    emitter.whitespace = false
    emitter.indention = false
    return true
}

function yaml_emitter_write_plain_scalar(mutable emitter: &Yaml_emitter_t, value: [byte], allow_breaks: boolean) -> boolean {
    if not emitter.whitespace {
        if not put(emitter, ' ') {
            return false
        }
    }
    let mutable spaces = false
    let mutable breaks = false
    {
        let mutable i = 0
        while i < value.length() {
            if is_space(value, i) {
                if allow_breaks and not spaces and (emitter.column > emitter.best_width) and not is_space(value, i + 1) {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                    i += width(value[i])
                } else {
                    if not write(emitter, value, &i) {
                        return false
                    }
                }
                spaces = true
            } else if is_break(value, i) {
                if not breaks and (value[i] == '\n') {
                    if not put_break(emitter) {
                        return false
                    }
                }
                if not write_break(emitter, value, &i) {
                    return false
                }
                emitter.indention = true
                breaks = true
            } else {
                if breaks {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                }
                if not write(emitter, value, &i) {
                    return false
                }
                emitter.indention = false
                spaces = false
                breaks = false
            }
        }
    }
    emitter.whitespace = false
    emitter.indention = false
    if emitter.root_context {
        emitter.open_ended = true
    }
    return true
}

function yaml_emitter_write_single_quoted_scalar(mutable emitter: &Yaml_emitter_t, value: [byte], allow_breaks: boolean) -> boolean {
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '\'' }, true, false, false) {
        return false
    }
    let mutable spaces = false
    let mutable breaks = false
    {
        let mutable i = 0
        while i < value.length() {
            if is_space(value, i) {
                if allow_breaks and not spaces and (emitter.column > emitter.best_width) and (i > 0) and (i < (value.length() - 1)) and not is_space(value, i + 1) {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                    i += width(value[i])
                } else {
                    if not write(emitter, value, &i) {
                        return false
                    }
                }
                spaces = true
            } else if is_break(value, i) {
                if not breaks and (value[i] == '\n') {
                    if not put_break(emitter) {
                        return false
                    }
                }
                if not write_break(emitter, value, &i) {
                    return false
                }
                emitter.indention = true
                breaks = true
            } else {
                if breaks {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                }
                if value[i] == '\'' {
                    if not put(emitter, '\'') {
                        return false
                    }
                }
                if not write(emitter, value, &i) {
                    return false
                }
                emitter.indention = false
                spaces = false
                breaks = false
            }
        }
    }
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '\'' }, false, false, false) {
        return false
    }
    emitter.whitespace = false
    emitter.indention = false
    return true
}

function yaml_emitter_write_double_quoted_scalar(mutable emitter: &Yaml_emitter_t, value: [byte], allow_breaks: boolean) -> boolean {
    let mutable spaces = false
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '"' }, true, false, false) {
        return false
    }
    {
        let mutable i = 0
        while i < value.length() {
            if not is_printable(value, i) or (not emitter.unicode and not is_ascii(value, i)) or is_bom(value, i) or is_break(value, i) or (value[i] == '"') or (value[i] == '\\') {
                let mutable octet = value[i]
                let mutable w: integer = 0
                let mutable v: character = 0
                when {
                    ((octet & 0x80) == 0x00) => {
                        (w, v) = (1, ((octet & 0x7F) as character))
                    }
                    ((octet & 0xE0) == 0xC0) => {
                        (w, v) = (2, ((octet & 0x1F) as character))
                    }
                    ((octet & 0xF0) == 0xE0) => {
                        (w, v) = (3, ((octet & 0x0F) as character))
                    }
                    ((octet & 0xF8) == 0xF0) => {
                        (w, v) = (4, ((octet & 0x07) as character))
                    }
                }
                {
                    let mutable k = 1
                    while k < w {
                        octet = value[i + k]
                        v = (v << 6) + ((octet as character) & 0x3F)
                        k += 1
                    }
                }
                i += w
                if not put(emitter, '\\') {
                    return false
                }
                let mutable ok: boolean = false
                when v is {
                    0x00 => {
                        ok = put(emitter, '0')
                    }
                    0x07 => {
                        ok = put(emitter, 'a')
                    }
                    0x08 => {
                        ok = put(emitter, 'b')
                    }
                    0x09 => {
                        ok = put(emitter, 't')
                    }
                    0x0A => {
                        ok = put(emitter, 'n')
                    }
                    0x0b => {
                        ok = put(emitter, 'v')
                    }
                    0x0c => {
                        ok = put(emitter, 'f')
                    }
                    0x0d => {
                        ok = put(emitter, 'r')
                    }
                    0x1b => {
                        ok = put(emitter, 'e')
                    }
                    0x22 => {
                        ok = put(emitter, '"')
                    }
                    0x5c => {
                        ok = put(emitter, '\\')
                    }
                    0x85 => {
                        ok = put(emitter, 'N')
                    }
                    0xA0 => {
                        ok = put(emitter, '_')
                    }
                    0x2028 => {
                        ok = put(emitter, 'L')
                    }
                    0x2029 => {
                        ok = put(emitter, 'P')
                    }
                    _ => {
                        if v <= 0xFF {
                            ok = put(emitter, 'x')
                            w = 2
                        } else if v <= 0xFFFF {
                            ok = put(emitter, 'u')
                            w = 4
                        } else {
                            ok = put(emitter, 'U')
                            w = 8
                        }
                        {
                            let mutable k_1 = (w - 1) * 4
                            while ok and (k_1 >= 0) {
                                let digit = (((v >> (k_1 as uint)) & 0x0F) as byte)
                                if digit < 10 {
                                    ok = put(emitter, digit + '0')
                                } else {
                                    ok = put(emitter, (digit + 'A') - 10)
                                }
                                k_1 -= 4
                            }
                        }
                    }
                }
                if not ok {
                    return false
                }
                spaces = false
            } else if is_space(value, i) {
                if allow_breaks and not spaces and (emitter.column > emitter.best_width) and (i > 0) and (i < (value.length() - 1)) {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                    if is_space(value, i + 1) {
                        if not put(emitter, '\\') {
                            return false
                        }
                    }
                    i += width(value[i])
                } else if not write(emitter, value, &i) {
                    return false
                }
                spaces = true
            } else {
                if not write(emitter, value, &i) {
                    return false
                }
                spaces = false
            }
        }
    }
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '"' }, false, false, false) {
        return false
    }
    emitter.whitespace = false
    emitter.indention = false
    return true
}

function yaml_emitter_write_block_scalar_hints(mutable emitter: &Yaml_emitter_t, value: [byte]) -> boolean {
    if is_space(value, 0) or is_break(value, 0) {
        let indent_hint = ([byte]) { '0' + (emitter.best_indent as byte) }
        if not yaml_emitter_write_indicator(emitter, indent_hint, false, false, false) {
            return false
        }
    }
    emitter.open_ended = false
    let mutable chomp_hint: [byte; 1] = ([byte; 1])::zero()
    if value.length() == 0 {
        chomp_hint[0] = '-'
    } else {
        let mutable i = value.length() - 1
        while (value[i] & 0xC0) == 0x80 {
            i -= 1
        }
        if not is_break(value, i) {
            chomp_hint[0] = '-'
        } else if i == 0 {
            chomp_hint[0] = '+'
            emitter.open_ended = true
        } else {
            i -= 1
            while (value[i] & 0xC0) == 0x80 {
                i -= 1
            }
            if is_break(value, i) {
                chomp_hint[0] = '+'
                emitter.open_ended = true
            }
        }
    }
    if chomp_hint[0] != 0 {
        if not yaml_emitter_write_indicator(emitter, chomp_hint[..], false, false, false) {
            return false
        }
    }
    return true
}

function yaml_emitter_write_literal_scalar(mutable emitter: &Yaml_emitter_t, value: [byte]) -> boolean {
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '|' }, true, false, false) {
        return false
    }
    if not yaml_emitter_write_block_scalar_hints(emitter, value) {
        return false
    }
    if not put_break(emitter) {
        return false
    }
    emitter.indention = true
    emitter.whitespace = true
    let mutable breaks = true
    {
        let i = 0
        while i < value.length() {
            if is_break(value, i) {
                if not write_break(emitter, value, &i) {
                    return false
                }
                emitter.indention = true
                breaks = true
            } else {
                if breaks {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                }
                if not write(emitter, value, &i) {
                    return false
                }
                emitter.indention = false
                breaks = false
            }
        }
    }
    return true
}

function yaml_emitter_write_folded_scalar(mutable emitter: &Yaml_emitter_t, value: [byte]) -> boolean {
    if not yaml_emitter_write_indicator(emitter, ([byte]) { '>' }, true, false, false) {
        return false
    }
    if not yaml_emitter_write_block_scalar_hints(emitter, value) {
        return false
    }
    if not put_break(emitter) {
        return false
    }
    emitter.indention = true
    emitter.whitespace = true
    let mutable breaks = true
    let mutable leading_spaces = true
    {
        let mutable i = 0
        while i < value.length() {
            if is_break(value, i) {
                if not breaks and not leading_spaces and (value[i] == '\n') {
                    let mutable k = 0
                    while is_break(value, k) {
                        k += width(value[k])
                    }
                    if not is_blankz(value, k) {
                        if not put_break(emitter) {
                            return false
                        }
                    }
                }
                if not write_break(emitter, value, &i) {
                    return false
                }
                emitter.indention = true
                breaks = true
            } else {
                if breaks {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                    leading_spaces = is_blank(value, i)
                }
                if not breaks and is_space(value, i) and not is_space(value, i + 1) and (emitter.column > emitter.best_width) {
                    if not yaml_emitter_write_indent(emitter) {
                        return false
                    }
                    i += width(value[i])
                } else {
                    if not write(emitter, value, &i) {
                        return false
                    }
                }
                emitter.indention = false
                breaks = false
            }
        }
    }
    return true
}
