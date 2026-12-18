module yaml

import io

function yaml_insert_token(mutable parser: &Yaml_parser_t, pos: integer, token: &Yaml_token_t) {
    if (parser.tokens_head > 0) and (parser.tokens.length() == parser.tokens.capacity()) {
        if parser.tokens_head != parser.tokens.length() {
            parser.tokens.copy_from(parser.tokens[parser.tokens_head..])
        }
        parser.tokens = parser.tokens[..<parser.tokens.length() - parser.tokens_head]
        parser.tokens_head = 0
    }
    parser.tokens = parser.tokens.appending(*token)
    if pos < 0 {
        return
    }
    parser.tokens[parser.tokens_head + pos + 1..].copy_from(parser.tokens[parser.tokens_head + pos..])
    parser.tokens[parser.tokens_head + pos] = *token
}

// Create a new parser object.
function yaml_parser_initialize(parser: &Yaml_parser_t) -> boolean {
    *parser = Yaml_parser_t { raw_buffer: ([byte])::with_capacity(INPUT_RAW_BUFFER_SIZE), buffer: ([byte])::with_capacity(INPUT_BUFFER_SIZE) }
    return true
}

// Destroy a parser object.
function yaml_parser_delete(parser: &Yaml_parser_t) {
    *parser = Yaml_parser_t {}
}

// String read handler.
function yaml_string_read_handler(mutable parser: &Yaml_parser_t, buffer: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    if parser.input_pos == parser.input.length() {
        return (0, io::eof)
    }
    n = buffer.copy_from(parser.input[parser.input_pos..])
    parser.input_pos += n
    return (n, nil)
}

// Reader read handler.
function yaml_reader_read_handler(parser: &Yaml_parser_t, buffer: [byte]) -> (integer, Error) {
    return parser.input_reader.read(buffer)
}

// Set a string input.
function yaml_parser_set_input_string(mutable parser: &Yaml_parser_t, input: [byte]) {
    if parser.read_handler != nil {
        panic("must set the input source only once")
    }
    parser.read_handler = yaml_string_read_handler
    parser.input = input
    parser.input_pos = 0
}

// Set a file input.
function yaml_parser_set_input_reader(mutable parser: &Yaml_parser_t, r: io::Reader) {
    if parser.read_handler != nil {
        panic("must set the input source only once")
    }
    parser.read_handler = yaml_reader_read_handler
    parser.input_reader = r
}

// Set the source encoding.
function yaml_parser_set_encoding(mutable parser: &Yaml_parser_t, encoding: Yaml_encoding_t) {
    if parser.encoding != YAML_ANY_ENCODING {
        panic("must set the encoding only once")
    }
    parser.encoding = encoding
}

let mutable disable_line_wrapping = false

// Create a new emitter object.
function yaml_emitter_initialize(mutable emitter: &Yaml_emitter_t) {
    *emitter = Yaml_emitter_t { buffer: ([byte])::with_length(OUTPUT_BUFFER_SIZE), raw_buffer: ([byte])::with_capacity(OUTPUT_RAW_BUFFER_SIZE), states: ([Yaml_emitter_state_t])::with_capacity(INITIAL_STACK_SIZE), events: ([Yaml_event_t])::with_capacity(INITIAL_QUEUE_SIZE) }
    if disable_line_wrapping {
        emitter.best_width = -1
    }
}

// Destroy an emitter object.
function yaml_emitter_delete(emitter: &Yaml_emitter_t) {
    *emitter = Yaml_emitter_t {}
}

// String write handler.
function yaml_string_write_handler(emitter: &Yaml_emitter_t, buffer: [byte]) -> Error {
    *emitter.output_buffer = (*emitter.output_buffer).extend(buffer)
    return nil
}

// yaml_writer_write_handler uses emitter.output_writer to write the
// emitted text.
function yaml_writer_write_handler(emitter: &Yaml_emitter_t, buffer: [byte]) -> Error {
    let (_, err) = emitter.output_writer.write(buffer)
    return err
}

// Set a string output.
function yaml_emitter_set_output_string(mutable emitter: &Yaml_emitter_t, output_buffer: &[byte]) {
    if emitter.write_handler != nil {
        panic("must set the output target only once")
    }
    emitter.write_handler = yaml_string_write_handler
    emitter.output_buffer = output_buffer
}

// Set a file output.
function yaml_emitter_set_output_writer(mutable emitter: &Yaml_emitter_t, w: io::Writer) {
    if emitter.write_handler != nil {
        panic("must set the output target only once")
    }
    emitter.write_handler = yaml_writer_write_handler
    emitter.output_writer = w
}

// Set the output encoding.
function yaml_emitter_set_encoding(mutable emitter: &Yaml_emitter_t, encoding: Yaml_encoding_t) {
    if emitter.encoding != YAML_ANY_ENCODING {
        panic("must set the output encoding only once")
    }
    emitter.encoding = encoding
}

// Set the canonical output style.
function yaml_emitter_set_canonical(mutable emitter: &Yaml_emitter_t, canonical: boolean) {
    emitter.canonical = canonical
}

//// Set the indentation increment.
function yaml_emitter_set_indent(mutable emitter: &Yaml_emitter_t, mutable indent: integer) {
    if (indent < 2) or (indent > 9) {
        indent = 2
    }
    emitter.best_indent = indent
}

// Set the preferred line width.
function yaml_emitter_set_width(mutable emitter: &Yaml_emitter_t, mutable width_1: integer) {
    if width_1 < 0 {
        width_1 = -1
    }
    emitter.best_width = width_1
}

// Set if unescaped non-ASCII characters are allowed.
function yaml_emitter_set_unicode(mutable emitter: &Yaml_emitter_t, unicode: boolean) {
    emitter.unicode = unicode
}

// Set the preferred line break character.
function yaml_emitter_set_break(mutable emitter: &Yaml_emitter_t, line_break: Yaml_break_t) {
    emitter.line_break = line_break
}

// Create STREAM-START.
function yaml_stream_start_event_initialize(event: &Yaml_event_t, encoding: Yaml_encoding_t) {
    *event = Yaml_event_t { typ: YAML_STREAM_START_EVENT, encoding: encoding }
}

// Create STREAM-END.
function yaml_stream_end_event_initialize(event: &Yaml_event_t) {
    *event = Yaml_event_t { typ: YAML_STREAM_END_EVENT }
}

// Create DOCUMENT-START.
function yaml_document_start_event_initialize(event: &Yaml_event_t, version_directive: &Yaml_version_directive_t, tag_directives: [Yaml_tag_directive_t], implicit: boolean) {
    *event = Yaml_event_t { typ: YAML_DOCUMENT_START_EVENT, version_directive: version_directive, tag_directives: tag_directives, implicit: implicit }
}

// Create DOCUMENT-END.
function yaml_document_end_event_initialize(event: &Yaml_event_t, implicit: boolean) {
    *event = Yaml_event_t { typ: YAML_DOCUMENT_END_EVENT, implicit: implicit }
}

// Create SCALAR.
function yaml_scalar_event_initialize(event: &Yaml_event_t, anchor: [byte], tag: [byte], value: [byte], plain_implicit: boolean, quoted_implicit: boolean, style: Yaml_scalar_style_t) -> boolean {
    *event = Yaml_event_t { typ: YAML_SCALAR_EVENT, anchor: anchor, tag: tag, value: value, implicit: plain_implicit, quoted_implicit: quoted_implicit, style: (style as Yaml_style_t) }
    return true
}

// Create SEQUENCE-START.
function yaml_sequence_start_event_initialize(event: &Yaml_event_t, anchor: [byte], tag: [byte], implicit: boolean, style: Yaml_sequence_style_t) -> boolean {
    *event = Yaml_event_t { typ: YAML_SEQUENCE_START_EVENT, anchor: anchor, tag: tag, implicit: implicit, style: (style as Yaml_style_t) }
    return true
}

// Create SEQUENCE-END.
function yaml_sequence_end_event_initialize(event: &Yaml_event_t) -> boolean {
    *event = Yaml_event_t { typ: YAML_SEQUENCE_END_EVENT }
    return true
}

// Create MAPPING-START.
function yaml_mapping_start_event_initialize(event: &Yaml_event_t, anchor: [byte], tag: [byte], implicit: boolean, style: Yaml_mapping_style_t) {
    *event = Yaml_event_t { typ: YAML_MAPPING_START_EVENT, anchor: anchor, tag: tag, implicit: implicit, style: (style as Yaml_style_t) }
}

// Create MAPPING-END.
function yaml_mapping_end_event_initialize(event: &Yaml_event_t) {
    *event = Yaml_event_t { typ: YAML_MAPPING_END_EVENT }
}

// Destroy an event object.
function yaml_event_delete(event: &Yaml_event_t) {
    *event = Yaml_event_t {}
}
