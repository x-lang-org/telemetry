module yaml

import fmt
import io

// The version directive data.
struct Yaml_version_directive_t {
    major: int8,
    minor: int8,
}

// The tag directive data.
struct Yaml_tag_directive_t {
    handle: [byte],
    prefix: [byte],
}

type Yaml_encoding_t = integer

// The stream encoding.
// Let the parser choose the encoding.
const YAML_ANY_ENCODING: Yaml_encoding_t = 0
const YAML_UTF8_ENCODING: Yaml_encoding_t = 1
const YAML_UTF16_LE_ENCODING: Yaml_encoding_t = 2
const YAML_UTF16_BE_ENCODING: Yaml_encoding_t = 3

type Yaml_break_t = integer

// Line break types.
// Let the parser choose the break type.
const YAML_ANY_BREAK: Yaml_break_t = 0
const YAML_CR_BREAK: Yaml_break_t = 1
const YAML_LN_BREAK: Yaml_break_t = 2
const YAML_CRLN_BREAK: Yaml_break_t = 3

type Yaml_error_type_t = integer

// Many bad things could happen with the parser and emitter.
// No error is produced.
const YAML_NO_ERROR: Yaml_error_type_t = 0
const YAML_MEMORY_ERROR: Yaml_error_type_t = 1
const YAML_READER_ERROR: Yaml_error_type_t = 2
const YAML_SCANNER_ERROR: Yaml_error_type_t = 3
const YAML_PARSER_ERROR: Yaml_error_type_t = 4
const YAML_COMPOSER_ERROR: Yaml_error_type_t = 5
const YAML_WRITER_ERROR: Yaml_error_type_t = 6
const YAML_EMITTER_ERROR: Yaml_error_type_t = 7

// The pointer position.
struct Yaml_mark_t {
    index: integer,
    line: integer,
    column: integer,
}

type Yaml_style_t = int8

type Yaml_scalar_style_t = Yaml_style_t

// Scalar styles.
// Let the emitter choose the style.
const YAML_ANY_SCALAR_STYLE: Yaml_scalar_style_t = 0
const YAML_PLAIN_SCALAR_STYLE: Yaml_scalar_style_t = 1
const YAML_SINGLE_QUOTED_SCALAR_STYLE: Yaml_scalar_style_t = 2
const YAML_DOUBLE_QUOTED_SCALAR_STYLE: Yaml_scalar_style_t = 3
const YAML_LITERAL_SCALAR_STYLE: Yaml_scalar_style_t = 4
const YAML_FOLDED_SCALAR_STYLE: Yaml_scalar_style_t = 5

type Yaml_sequence_style_t = Yaml_style_t

// Sequence styles.
// Let the emitter choose the style.
const YAML_ANY_SEQUENCE_STYLE: Yaml_sequence_style_t = 0
const YAML_BLOCK_SEQUENCE_STYLE: Yaml_sequence_style_t = 1
const YAML_FLOW_SEQUENCE_STYLE: Yaml_sequence_style_t = 2

type Yaml_mapping_style_t = Yaml_style_t

// Mapping styles.
// Let the emitter choose the style.
const YAML_ANY_MAPPING_STYLE: Yaml_mapping_style_t = 0
const YAML_BLOCK_MAPPING_STYLE: Yaml_mapping_style_t = 1
const YAML_FLOW_MAPPING_STYLE: Yaml_mapping_style_t = 2

type Yaml_token_type_t = integer

// Token types.
// An empty token.
const YAML_NO_TOKEN: Yaml_token_type_t = 0
const YAML_STREAM_START_TOKEN: Yaml_token_type_t = 1
const YAML_STREAM_END_TOKEN: Yaml_token_type_t = 2
const YAML_VERSION_DIRECTIVE_TOKEN: Yaml_token_type_t = 3
const YAML_TAG_DIRECTIVE_TOKEN: Yaml_token_type_t = 4
const YAML_DOCUMENT_START_TOKEN: Yaml_token_type_t = 5
const YAML_DOCUMENT_END_TOKEN: Yaml_token_type_t = 6
const YAML_BLOCK_SEQUENCE_START_TOKEN: Yaml_token_type_t = 7
const YAML_BLOCK_MAPPING_START_TOKEN: Yaml_token_type_t = 8
const YAML_BLOCK_END_TOKEN: Yaml_token_type_t = 9
const YAML_FLOW_SEQUENCE_START_TOKEN: Yaml_token_type_t = 10
const YAML_FLOW_SEQUENCE_END_TOKEN: Yaml_token_type_t = 11
const YAML_FLOW_MAPPING_START_TOKEN: Yaml_token_type_t = 12
const YAML_FLOW_MAPPING_END_TOKEN: Yaml_token_type_t = 13
const YAML_BLOCK_ENTRY_TOKEN: Yaml_token_type_t = 14
const YAML_FLOW_ENTRY_TOKEN: Yaml_token_type_t = 15
const YAML_KEY_TOKEN: Yaml_token_type_t = 16
const YAML_VALUE_TOKEN: Yaml_token_type_t = 17
const YAML_ALIAS_TOKEN: Yaml_token_type_t = 18
const YAML_ANCHOR_TOKEN: Yaml_token_type_t = 19
const YAML_TAG_TOKEN: Yaml_token_type_t = 20
const YAML_SCALAR_TOKEN: Yaml_token_type_t = 21

export function (tt: Yaml_token_type_t).string() -> string {
    when tt is {
        YAML_NO_TOKEN => {
            return "yaml_NO_TOKEN"
        }
        YAML_STREAM_START_TOKEN => {
            return "yaml_STREAM_START_TOKEN"
        }
        YAML_STREAM_END_TOKEN => {
            return "yaml_STREAM_END_TOKEN"
        }
        YAML_VERSION_DIRECTIVE_TOKEN => {
            return "yaml_VERSION_DIRECTIVE_TOKEN"
        }
        YAML_TAG_DIRECTIVE_TOKEN => {
            return "yaml_TAG_DIRECTIVE_TOKEN"
        }
        YAML_DOCUMENT_START_TOKEN => {
            return "yaml_DOCUMENT_START_TOKEN"
        }
        YAML_DOCUMENT_END_TOKEN => {
            return "yaml_DOCUMENT_END_TOKEN"
        }
        YAML_BLOCK_SEQUENCE_START_TOKEN => {
            return "yaml_BLOCK_SEQUENCE_START_TOKEN"
        }
        YAML_BLOCK_MAPPING_START_TOKEN => {
            return "yaml_BLOCK_MAPPING_START_TOKEN"
        }
        YAML_BLOCK_END_TOKEN => {
            return "yaml_BLOCK_END_TOKEN"
        }
        YAML_FLOW_SEQUENCE_START_TOKEN => {
            return "yaml_FLOW_SEQUENCE_START_TOKEN"
        }
        YAML_FLOW_SEQUENCE_END_TOKEN => {
            return "yaml_FLOW_SEQUENCE_END_TOKEN"
        }
        YAML_FLOW_MAPPING_START_TOKEN => {
            return "yaml_FLOW_MAPPING_START_TOKEN"
        }
        YAML_FLOW_MAPPING_END_TOKEN => {
            return "yaml_FLOW_MAPPING_END_TOKEN"
        }
        YAML_BLOCK_ENTRY_TOKEN => {
            return "yaml_BLOCK_ENTRY_TOKEN"
        }
        YAML_FLOW_ENTRY_TOKEN => {
            return "yaml_FLOW_ENTRY_TOKEN"
        }
        YAML_KEY_TOKEN => {
            return "yaml_KEY_TOKEN"
        }
        YAML_VALUE_TOKEN => {
            return "yaml_VALUE_TOKEN"
        }
        YAML_ALIAS_TOKEN => {
            return "yaml_ALIAS_TOKEN"
        }
        YAML_ANCHOR_TOKEN => {
            return "yaml_ANCHOR_TOKEN"
        }
        YAML_TAG_TOKEN => {
            return "yaml_TAG_TOKEN"
        }
        YAML_SCALAR_TOKEN => {
            return "yaml_SCALAR_TOKEN"
        }
    }
    return "<unknown token>"
}

// The token structure.
struct Yaml_token_t {
    typ: Yaml_token_type_t,
    start_mark: Yaml_mark_t,
    end_mark: Yaml_mark_t,
    encoding: Yaml_encoding_t,
    value: [byte],
    suffix: [byte],
    prefix: [byte],
    style: Yaml_scalar_style_t,
    major: int8,
    minor: int8,
}

type Yaml_event_type_t = int8

// Event types.
// An empty event.
const YAML_NO_EVENT: Yaml_event_type_t = 0
const YAML_STREAM_START_EVENT: Yaml_event_type_t = 1
const YAML_STREAM_END_EVENT: Yaml_event_type_t = 2
const YAML_DOCUMENT_START_EVENT: Yaml_event_type_t = 3
const YAML_DOCUMENT_END_EVENT: Yaml_event_type_t = 4
const YAML_ALIAS_EVENT: Yaml_event_type_t = 5
const YAML_SCALAR_EVENT: Yaml_event_type_t = 6
const YAML_SEQUENCE_START_EVENT: Yaml_event_type_t = 7
const YAML_SEQUENCE_END_EVENT: Yaml_event_type_t = 8
const YAML_MAPPING_START_EVENT: Yaml_event_type_t = 9
const YAML_MAPPING_END_EVENT: Yaml_event_type_t = 10

let event_strings = ([string]) { YAML_NO_EVENT: "none", YAML_STREAM_START_EVENT: "stream start", YAML_STREAM_END_EVENT: "stream end", YAML_DOCUMENT_START_EVENT: "document start", YAML_DOCUMENT_END_EVENT: "document end", YAML_ALIAS_EVENT: "alias", YAML_SCALAR_EVENT: "scalar", YAML_SEQUENCE_START_EVENT: "sequence start", YAML_SEQUENCE_END_EVENT: "sequence end", YAML_MAPPING_START_EVENT: "mapping start", YAML_MAPPING_END_EVENT: "mapping end" }

export function (e: Yaml_event_type_t).string() -> string {
    if (e < 0) or ((e as integer) >= event_strings.length()) {
        return fmt::sprintf("unknown event %d", e)
    }
    return event_strings[e]
}

// The event structure.
struct Yaml_event_t {
    typ: Yaml_event_type_t,
    start_mark: Yaml_mark_t,
    end_mark: Yaml_mark_t,
    encoding: Yaml_encoding_t,
    version_directive: &Yaml_version_directive_t,
    tag_directives: [Yaml_tag_directive_t],
    anchor: [byte],
    tag: [byte],
    value: [byte],
    implicit: boolean,
    quoted_implicit: boolean,
    style: Yaml_style_t,
}

function (e: &Yaml_event_t).scalar_style() -> Yaml_scalar_style_t {
    return (e.style as Yaml_scalar_style_t)
}

function (e: &Yaml_event_t).sequence_style() -> Yaml_sequence_style_t {
    return (e.style as Yaml_sequence_style_t)
}

function (e: &Yaml_event_t).mapping_style() -> Yaml_mapping_style_t {
    return (e.style as Yaml_mapping_style_t)
}

const YAML_NULL_TAG = "tag:yaml.org,2002:null"
const YAML_BOOL_TAG = "tag:yaml.org,2002:bool"
const YAML_STR_TAG = "tag:yaml.org,2002:str"
const YAML_INT_TAG = "tag:yaml.org,2002:int"
const YAML_FLOAT_TAG = "tag:yaml.org,2002:float"
const YAML_TIMESTAMP_TAG = "tag:yaml.org,2002:timestamp"
const YAML_SEQ_TAG = "tag:yaml.org,2002:seq"
const YAML_MAP_TAG = "tag:yaml.org,2002:map"
// Not in original libyaml.
const YAML_BINARY_TAG = "tag:yaml.org,2002:binary"
const YAML_MERGE_TAG = "tag:yaml.org,2002:merge"
const YAML_DEFAULT_SCALAR_TAG = YAML_STR_TAG
const YAML_DEFAULT_SEQUENCE_TAG = YAML_SEQ_TAG
const YAML_DEFAULT_MAPPING_TAG = YAML_MAP_TAG

type Yaml_node_type_t = integer

// Node types.
// An empty node.
const YAML_NO_NODE: Yaml_node_type_t = 0
const YAML_SCALAR_NODE: Yaml_node_type_t = 1
const YAML_SEQUENCE_NODE: Yaml_node_type_t = 2
const YAML_MAPPING_NODE: Yaml_node_type_t = 3

// An element of a sequence node.
type Yaml_node_item_t = integer

// An element of a mapping node.
struct Yaml_node_pair_t {
    key: integer,
    value: integer,
}

// The node structure.
struct Yaml_node_t {
    typ: Yaml_node_type_t,
    tag: [byte],
    scalar: struct { value: [byte], length: integer, style: Yaml_scalar_style_t },
    sequence: struct { items_data: [Yaml_node_item_t], style: Yaml_sequence_style_t },
    mapping: struct { pairs_data: [Yaml_node_pair_t], pairs_start: &Yaml_node_pair_t, pairs_end: &Yaml_node_pair_t, pairs_top: &Yaml_node_pair_t, style: Yaml_mapping_style_t },
    start_mark: Yaml_mark_t,
    end_mark: Yaml_mark_t,
}

// The document structure.
struct Yaml_document_t {
    nodes: [Yaml_node_t],
    version_directive: &Yaml_version_directive_t,
    tag_directives_data: [Yaml_tag_directive_t],
    tag_directives_start: integer,
    tag_directives_end: integer,
    start_implicit: integer,
    end_implicit: integer,
    start_mark: Yaml_mark_t,
    end_mark: Yaml_mark_t,
}

// The prototype of a read handler.
//
// The read handler is called when the parser needs to read more bytes from the
// source. The handler should write not more than size bytes to the buffer.
// The number of written bytes should be set to the size_read variable.
//
// [in,out]   data        A pointer to an application data specified by
//                        yaml_parser_set_input().
// [out]      buffer      The buffer to write the data from the source.
// [in]       size        The size of the buffer.
// [out]      size_read   The actual number of bytes read from the source.
//
// On success, the handler should return 1.  If the handler failed,
// the returned value should be 0. On EOF, the handler should set the
// size_read to 0 and return 1.
type Yaml_read_handler_t = (parser: &Yaml_parser_t, buffer: [byte]) -> (integer, Error)

// This structure holds information about a potential simple key.
struct Yaml_simple_key_t {
    possible: boolean,
    required: boolean,
    token_number: integer,
    mark: Yaml_mark_t,
}

// The states of the parser.
type Yaml_parser_state_t = integer

const YAML_PARSE_STREAM_START_STATE: Yaml_parser_state_t = 0
const YAML_PARSE_IMPLICIT_DOCUMENT_START_STATE: Yaml_parser_state_t = 1
const YAML_PARSE_DOCUMENT_START_STATE: Yaml_parser_state_t = 2
const YAML_PARSE_DOCUMENT_CONTENT_STATE: Yaml_parser_state_t = 3
const YAML_PARSE_DOCUMENT_END_STATE: Yaml_parser_state_t = 4
const YAML_PARSE_BLOCK_NODE_STATE: Yaml_parser_state_t = 5
const YAML_PARSE_BLOCK_NODE_OR_INDENTLESS_SEQUENCE_STATE: Yaml_parser_state_t = 6
const YAML_PARSE_FLOW_NODE_STATE: Yaml_parser_state_t = 7
const YAML_PARSE_BLOCK_SEQUENCE_FIRST_ENTRY_STATE: Yaml_parser_state_t = 8
const YAML_PARSE_BLOCK_SEQUENCE_ENTRY_STATE: Yaml_parser_state_t = 9
const YAML_PARSE_INDENTLESS_SEQUENCE_ENTRY_STATE: Yaml_parser_state_t = 10
const YAML_PARSE_BLOCK_MAPPING_FIRST_KEY_STATE: Yaml_parser_state_t = 11
const YAML_PARSE_BLOCK_MAPPING_KEY_STATE: Yaml_parser_state_t = 12
const YAML_PARSE_BLOCK_MAPPING_VALUE_STATE: Yaml_parser_state_t = 13
const YAML_PARSE_FLOW_SEQUENCE_FIRST_ENTRY_STATE: Yaml_parser_state_t = 14
const YAML_PARSE_FLOW_SEQUENCE_ENTRY_STATE: Yaml_parser_state_t = 15
const YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_KEY_STATE: Yaml_parser_state_t = 16
const YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_VALUE_STATE: Yaml_parser_state_t = 17
const YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_END_STATE: Yaml_parser_state_t = 18
const YAML_PARSE_FLOW_MAPPING_FIRST_KEY_STATE: Yaml_parser_state_t = 19
const YAML_PARSE_FLOW_MAPPING_KEY_STATE: Yaml_parser_state_t = 20
const YAML_PARSE_FLOW_MAPPING_VALUE_STATE: Yaml_parser_state_t = 21
const YAML_PARSE_FLOW_MAPPING_EMPTY_VALUE_STATE: Yaml_parser_state_t = 22
const YAML_PARSE_END_STATE: Yaml_parser_state_t = 23

export function (ps: Yaml_parser_state_t).string() -> string {
    when ps is {
        YAML_PARSE_STREAM_START_STATE => {
            return "yaml_PARSE_STREAM_START_STATE"
        }
        YAML_PARSE_IMPLICIT_DOCUMENT_START_STATE => {
            return "yaml_PARSE_IMPLICIT_DOCUMENT_START_STATE"
        }
        YAML_PARSE_DOCUMENT_START_STATE => {
            return "yaml_PARSE_DOCUMENT_START_STATE"
        }
        YAML_PARSE_DOCUMENT_CONTENT_STATE => {
            return "yaml_PARSE_DOCUMENT_CONTENT_STATE"
        }
        YAML_PARSE_DOCUMENT_END_STATE => {
            return "yaml_PARSE_DOCUMENT_END_STATE"
        }
        YAML_PARSE_BLOCK_NODE_STATE => {
            return "yaml_PARSE_BLOCK_NODE_STATE"
        }
        YAML_PARSE_BLOCK_NODE_OR_INDENTLESS_SEQUENCE_STATE => {
            return "yaml_PARSE_BLOCK_NODE_OR_INDENTLESS_SEQUENCE_STATE"
        }
        YAML_PARSE_FLOW_NODE_STATE => {
            return "yaml_PARSE_FLOW_NODE_STATE"
        }
        YAML_PARSE_BLOCK_SEQUENCE_FIRST_ENTRY_STATE => {
            return "yaml_PARSE_BLOCK_SEQUENCE_FIRST_ENTRY_STATE"
        }
        YAML_PARSE_BLOCK_SEQUENCE_ENTRY_STATE => {
            return "yaml_PARSE_BLOCK_SEQUENCE_ENTRY_STATE"
        }
        YAML_PARSE_INDENTLESS_SEQUENCE_ENTRY_STATE => {
            return "yaml_PARSE_INDENTLESS_SEQUENCE_ENTRY_STATE"
        }
        YAML_PARSE_BLOCK_MAPPING_FIRST_KEY_STATE => {
            return "yaml_PARSE_BLOCK_MAPPING_FIRST_KEY_STATE"
        }
        YAML_PARSE_BLOCK_MAPPING_KEY_STATE => {
            return "yaml_PARSE_BLOCK_MAPPING_KEY_STATE"
        }
        YAML_PARSE_BLOCK_MAPPING_VALUE_STATE => {
            return "yaml_PARSE_BLOCK_MAPPING_VALUE_STATE"
        }
        YAML_PARSE_FLOW_SEQUENCE_FIRST_ENTRY_STATE => {
            return "yaml_PARSE_FLOW_SEQUENCE_FIRST_ENTRY_STATE"
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_STATE => {
            return "yaml_PARSE_FLOW_SEQUENCE_ENTRY_STATE"
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_KEY_STATE => {
            return "yaml_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_KEY_STATE"
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_VALUE_STATE => {
            return "yaml_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_VALUE_STATE"
        }
        YAML_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_END_STATE => {
            return "yaml_PARSE_FLOW_SEQUENCE_ENTRY_MAPPING_END_STATE"
        }
        YAML_PARSE_FLOW_MAPPING_FIRST_KEY_STATE => {
            return "yaml_PARSE_FLOW_MAPPING_FIRST_KEY_STATE"
        }
        YAML_PARSE_FLOW_MAPPING_KEY_STATE => {
            return "yaml_PARSE_FLOW_MAPPING_KEY_STATE"
        }
        YAML_PARSE_FLOW_MAPPING_VALUE_STATE => {
            return "yaml_PARSE_FLOW_MAPPING_VALUE_STATE"
        }
        YAML_PARSE_FLOW_MAPPING_EMPTY_VALUE_STATE => {
            return "yaml_PARSE_FLOW_MAPPING_EMPTY_VALUE_STATE"
        }
        YAML_PARSE_END_STATE => {
            return "yaml_PARSE_END_STATE"
        }
    }
    return "<unknown parser state>"
}

// This structure holds aliases data.
struct Yaml_alias_data_t {
    anchor: [byte],
    index: integer,
    mark: Yaml_mark_t,
}

// The parser structure.
//
// All members are internal. Manage the structure using the
// yaml_parser_ family of functions.
struct Yaml_parser_t {
    error: Yaml_error_type_t,
    problem: string,
    problem_offset: integer,
    problem_value: integer,
    problem_mark: Yaml_mark_t,
    context: string,
    context_mark: Yaml_mark_t,
    read_handler: Yaml_read_handler_t,
    input_reader: io::Reader,
    input: [byte],
    input_pos: integer,
    eof: boolean,
    buffer: [byte],
    buffer_pos: integer,
    unread: integer,
    raw_buffer: [byte],
    raw_buffer_pos: integer,
    encoding: Yaml_encoding_t,
    offset: integer,
    mark: Yaml_mark_t,
    stream_start_produced: boolean,
    stream_end_produced: boolean,
    flow_level: integer,
    tokens: [Yaml_token_t],
    tokens_head: integer,
    tokens_parsed: integer,
    token_available: boolean,
    indent: integer,
    indents: [integer],
    simple_key_allowed: boolean,
    simple_keys: [Yaml_simple_key_t],
    simple_keys_by_tok: {integer: integer},
    state: Yaml_parser_state_t,
    states: [Yaml_parser_state_t],
    marks: [Yaml_mark_t],
    tag_directives: [Yaml_tag_directive_t],
    aliases: [Yaml_alias_data_t],
    document: &Yaml_document_t,
}

// The prototype of a write handler.
//
// The write handler is called when the emitter needs to flush the accumulated
// characters to the output.  The handler should write @a size bytes of the
// @a buffer to the output.
//
// @param[in,out]   data        A pointer to an application data specified by
//                              yaml_emitter_set_output().
// @param[in]       buffer      The buffer with bytes to be written.
// @param[in]       size        The size of the buffer.
//
// @returns On success, the handler should return @c 1.  If the handler failed,
// the returned value should be @c 0.
//
type Yaml_write_handler_t = (emitter: &Yaml_emitter_t, buffer: [byte]) -> Error

type Yaml_emitter_state_t = integer

// The emitter states.
// Expect STREAM-START.
const YAML_EMIT_STREAM_START_STATE: Yaml_emitter_state_t = 0
const YAML_EMIT_FIRST_DOCUMENT_START_STATE: Yaml_emitter_state_t = 1
const YAML_EMIT_DOCUMENT_START_STATE: Yaml_emitter_state_t = 2
const YAML_EMIT_DOCUMENT_CONTENT_STATE: Yaml_emitter_state_t = 3
const YAML_EMIT_DOCUMENT_END_STATE: Yaml_emitter_state_t = 4
const YAML_EMIT_FLOW_SEQUENCE_FIRST_ITEM_STATE: Yaml_emitter_state_t = 5
const YAML_EMIT_FLOW_SEQUENCE_ITEM_STATE: Yaml_emitter_state_t = 6
const YAML_EMIT_FLOW_MAPPING_FIRST_KEY_STATE: Yaml_emitter_state_t = 7
const YAML_EMIT_FLOW_MAPPING_KEY_STATE: Yaml_emitter_state_t = 8
const YAML_EMIT_FLOW_MAPPING_SIMPLE_VALUE_STATE: Yaml_emitter_state_t = 9
const YAML_EMIT_FLOW_MAPPING_VALUE_STATE: Yaml_emitter_state_t = 10
const YAML_EMIT_BLOCK_SEQUENCE_FIRST_ITEM_STATE: Yaml_emitter_state_t = 11
const YAML_EMIT_BLOCK_SEQUENCE_ITEM_STATE: Yaml_emitter_state_t = 12
const YAML_EMIT_BLOCK_MAPPING_FIRST_KEY_STATE: Yaml_emitter_state_t = 13
const YAML_EMIT_BLOCK_MAPPING_KEY_STATE: Yaml_emitter_state_t = 14
const YAML_EMIT_BLOCK_MAPPING_SIMPLE_VALUE_STATE: Yaml_emitter_state_t = 15
const YAML_EMIT_BLOCK_MAPPING_VALUE_STATE: Yaml_emitter_state_t = 16
const YAML_EMIT_END_STATE: Yaml_emitter_state_t = 17

// The emitter structure.
//
// All members are internal.  Manage the structure using the @c yaml_emitter_
// family of functions.
struct Yaml_emitter_t {
    error: Yaml_error_type_t,
    problem: string,
    write_handler: Yaml_write_handler_t,
    output_buffer: &[byte],
    output_writer: io::Writer,
    buffer: [byte],
    buffer_pos: integer,
    raw_buffer: [byte],
    raw_buffer_pos: integer,
    encoding: Yaml_encoding_t,
    canonical: boolean,
    best_indent: integer,
    best_width: integer,
    unicode: boolean,
    line_break: Yaml_break_t,
    state: Yaml_emitter_state_t,
    states: [Yaml_emitter_state_t],
    events: [Yaml_event_t],
    events_head: integer,
    indents: [integer],
    tag_directives: [Yaml_tag_directive_t],
    indent: integer,
    flow_level: integer,
    root_context: boolean,
    sequence_context: boolean,
    mapping_context: boolean,
    simple_key_context: boolean,
    line: integer,
    column: integer,
    whitespace: boolean,
    indention: boolean,
    open_ended: boolean,
    anchor_data: struct { anchor: [byte], alias: boolean },
    tag_data: struct { handle: [byte], suffix: [byte] },
    scalar_data: struct { value: [byte], multiline: boolean, flow_plain_allowed: boolean, block_plain_allowed: boolean, single_quoted_allowed: boolean, block_allowed: boolean, style: Yaml_scalar_style_t },
    opened: boolean,
    closed: boolean,
    anchors: &struct { references: integer, anchor: integer, serialized: boolean },
    last_anchor_id: integer,
    document: &Yaml_document_t,
}
