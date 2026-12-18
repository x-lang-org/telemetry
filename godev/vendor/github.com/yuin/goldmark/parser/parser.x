// Package parser contains stuff that are related to parsing a Markdown text.

module parser

import fmt
import strings
import sync
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

// A Reference interface represents a link reference in Markdown text.
export interface Reference {
    function string() -> string
    function label() -> [byte]
    function destination() -> [byte]
    function title() -> [byte]
}

struct Reference_1 {
    label_field: [byte],
    destination_field: [byte],
    title_field: [byte],
}

// NewReference returns a new Reference.
export function new_reference(label_: [byte], destination: [byte], title: [byte]) -> Reference {
    return &Reference_1 { label_field: label_, destination_field: destination, title_field: title }
}

export function (r: &Reference_1).label() -> [byte] {
    return r.label_field
}

export function (r: &Reference_1).destination() -> [byte] {
    return r.destination_field
}

export function (r: &Reference_1).title() -> [byte] {
    return r.title_field
}

export function (r: &Reference_1).string() -> string {
    return fmt::sprintf("Reference{Label:%s, Destination:%s, Title:%s}", r.label_field, r.destination_field, r.title_field)
}

// An IDs interface is a collection of the element ids.
export interface IDs {
    function generate(value: [byte], kind: ast::NodeKind) -> [byte]
    function put(value: [byte])
}

struct Ids {
    values: {string: boolean},
}

function new_i_ds() -> IDs {
    return &Ids { values: ({string: boolean})::new() }
}

export function (mutable s: &Ids).generate(mutable value: [byte], kind: ast::NodeKind) -> [byte] {
    value = util::trim_left_space(value)
    value = util::trim_right_space(value)
    let mutable result = ([byte])::with_length(0)
    {
        let mutable i = 0
        while i < value.length() {
            let mutable v = value[i]
            let l = util::utf8_len(v)
            i += (l as integer)
            if l != 1 {
                continue
            }
            if util::is_alpha_numeric(v) {
                if ('A' <= v) and (v <= 'Z') {
                    v += 'a' - 'A'
                }
                result = result.appending(v)
            } else if util::is_space(v) or (v == '-') or (v == '_') {
                result = result.appending('-')
            }
        }
    }
    if result.length() == 0 {
        if kind == ast::kind_heading {
            result = ("heading" as [byte])
        } else {
            result = ("id" as [byte])
        }
    }
    {
        let (_, ok) = s.values[util::bytes_to_read_only_string(result)]
        if not ok {
            s.values[util::bytes_to_read_only_string(result)] = true
            return result
        }
    }
    {
        let mutable i_1 = 1
        loop {
            let new_result = fmt::sprintf("%s-%d", result, i_1)
            {
                let (_, ok_1) = s.values[new_result]
                if not ok_1 {
                    s.values[new_result] = true
                    return (new_result as [byte])
                }
            }
            i_1 += 1
        }
    }
}

export function (mutable s: &Ids).put(value: [byte]) {
    s.values[util::bytes_to_read_only_string(value)] = true
}

// ContextKey is a key that is used to set arbitrary values to the context.
export type ContextKey = integer

// ContextKeyMax is a maximum value of the ContextKey.
export let mutable context_key_max: ContextKey

// NewContextKey return a new ContextKey value.
export function new_context_key() -> ContextKey {
    context_key_max += 1
    return context_key_max
}

// A Context interface holds a information that are necessary to parse
// Markdown text.
export interface Context {
    function string() -> string
    function get(ContextKey) -> any
    function compute_if_absent(ContextKey, () -> any) -> any
    function set(ContextKey, any)
    function add_reference(Reference)
    function reference(label_: string) -> (Reference, boolean)
    function references() -> [Reference]
    function i_ds() -> IDs
    function block_offset() -> integer
    function set_block_offset(integer)
    function block_indent() -> integer
    function set_block_indent(integer)
    function first_delimiter() -> &Delimiter
    function last_delimiter() -> &Delimiter
    function push_delimiter(delimiter: &Delimiter)
    function remove_delimiter(d: &Delimiter)
    function clear_delimiters(bottom: ast::Node)
    function opened_blocks() -> [Block]
    function set_opened_blocks([Block])
    function last_opened_block() -> Block
    function is_in_link_label() -> boolean
}

// A ContextConfig struct is a data structure that holds configuration of the Context.
export struct ContextConfig {
    export i_ds: IDs `json:"IDs" xml:"IDs,xdefault"`,
}

// An ContextOption is a functional option type for the Context.
export type ContextOption = (&ContextConfig) -> unit

// WithIDs is a functional option for the Context.
export function with_i_ds(ids: IDs) -> ContextOption {
    return function(mutable c: &ContextConfig) {
        c.i_ds = ids
    }
}

struct ParseContext {
    store: [any],
    ids: IDs,
    refs: {string: Reference},
    block_offset_field: integer,
    block_indent_field: integer,
    delimiters: &Delimiter,
    last_delimiter_field: &Delimiter,
    opened_blocks_field: [Block],
}

// NewContext returns a new Context.
export function new_context(options: [ContextOption]...) -> Context {
    let cfg = &ContextConfig { i_ds: new_i_ds() }
    for option in options {
        option(cfg)
    }
    return &ParseContext { store: ([any])::with_length(context_key_max + 1), refs: ({string: Reference})::new(), ids: cfg.i_ds, block_offset_field: -1, block_indent_field: -1, delimiters: nil, last_delimiter_field: nil, opened_blocks_field: ([Block])::with_length(0) }
}

export function (p: &ParseContext).get(key: ContextKey) -> any {
    return p.store[key]
}

export function (mutable p: &ParseContext).compute_if_absent(key: ContextKey, f: () -> any) -> any {
    let mutable v = p.store[key]
    if v == nil {
        v = f()
        p.store[key] = v
    }
    return v
}

export function (mutable p: &ParseContext).set(key: ContextKey, value: any) {
    p.store[key] = value
}

export function (p: &ParseContext).i_ds() -> IDs {
    return p.ids
}

export function (p: &ParseContext).block_offset() -> integer {
    return p.block_offset_field
}

export function (mutable p: &ParseContext).set_block_offset(v: integer) {
    p.block_offset_field = v
}

export function (p: &ParseContext).block_indent() -> integer {
    return p.block_indent_field
}

export function (mutable p: &ParseContext).set_block_indent(v: integer) {
    p.block_indent_field = v
}

export function (p: &ParseContext).last_delimiter() -> &Delimiter {
    return p.last_delimiter_field
}

export function (p: &ParseContext).first_delimiter() -> &Delimiter {
    return p.delimiters
}

export function (mutable p: &ParseContext).push_delimiter(mutable d: &Delimiter) {
    if p.delimiters == nil {
        p.delimiters = d
        p.last_delimiter_field = d
    } else {
        let mutable l = p.last_delimiter_field
        p.last_delimiter_field = d
        l.next_delimiter = d
        d.previous_delimiter = l
    }
}

export function (mutable p: &ParseContext).remove_delimiter(mutable d: &Delimiter) {
    if d.previous_delimiter == nil {
        p.delimiters = d.next_delimiter
    } else {
        d.previous_delimiter.next_delimiter = d.next_delimiter
        if d.next_delimiter != nil {
            d.next_delimiter.previous_delimiter = d.previous_delimiter
        }
    }
    if d.next_delimiter == nil {
        p.last_delimiter_field = d.previous_delimiter
    }
    if p.delimiters != nil {
        p.delimiters.previous_delimiter = nil
    }
    if p.last_delimiter_field != nil {
        p.last_delimiter_field.next_delimiter = nil
    }
    d.next_delimiter = nil
    d.previous_delimiter = nil
    if d.length != 0 {
        ast::merge_or_replace_text_segment(d.parent(), d, d.segment)
    } else {
        d.parent().remove_child(d.parent(), d)
    }
}

export function (p: &ParseContext).clear_delimiters(bottom: ast::Node) {
    if p.last_delimiter_field == nil {
        return
    }
    let mutable c: ast::Node = nil
    {
        c = p.last_delimiter_field
        while (c != nil) and (c != bottom) {
            let prev = c.previous_sibling()
            {
                let (d, ok) = try_as<&Delimiter>(c)
                if ok {
                    p.remove_delimiter(d)
                }
            }
            c = prev
        }
    }
}

export function (mutable p: &ParseContext).add_reference(ref: Reference) {
    let key = util::to_link_reference(ref.label())
    {
        let (_, ok) = p.refs[key]
        if not ok {
            p.refs[key] = ref
        }
    }
}

export function (p: &ParseContext).reference(label_: string) -> (Reference, boolean) {
    let (v, ok) = p.refs[label_]
    return (v, ok)
}

export function (p: &ParseContext).references() -> [Reference] {
    let mutable ret = ([Reference])::with_capacity(p.refs.length())
    for (_, v) in p.refs {
        ret = ret.appending(v)
    }
    return ret
}

export function (p: &ParseContext).string() -> string {
    let mutable refs = ([string])::with_length(0)
    for (_, r) in p.refs {
        refs = refs.appending(r.string())
    }
    return fmt::sprintf("Context{Store:%#v, Refs:%s}", p.store, strings::join(refs, ","))
}

export function (p: &ParseContext).opened_blocks() -> [Block] {
    return p.opened_blocks_field
}

export function (mutable p: &ParseContext).set_opened_blocks(v: [Block]) {
    p.opened_blocks_field = v
}

export function (p: &ParseContext).last_opened_block() -> Block {
    {
        let l = p.opened_blocks_field.length()
        if l != 0 {
            return p.opened_blocks_field[l - 1]
        }
    }
    return Block {}
}

export function (p: &ParseContext).is_in_link_label() -> boolean {
    let tlist = p.get(link_label_state_key)
    return tlist != nil
}

// State represents parser's state.
// State is designed to use as a bit flag.
export type State = integer

const NONE: State = 1 << 0
// Continue indicates parser can continue parsing.
export const CONTINUE: State = 1 << 1
// Close indicates parser cannot parse anymore.
export const CLOSE: State = 1 << 2
// HasChildren indicates parser may have child blocks.
export const HAS_CHILDREN: State = 1 << 3
// NoChildren indicates parser does not have child blocks.
export const NO_CHILDREN: State = 1 << 4
// RequireParagraph indicates parser requires that the last node
// must be a paragraph and is not converted to other nodes by
// ParagraphTransformers.
export const REQUIRE_PARAGRAPH: State = 1 << 5

// A Config struct is a data structure that holds configuration of the Parser.
export struct Config {
    export options: {OptionName: any} `json:"Options" xml:"Options,xdefault"`,
    export block_parsers: util::PrioritizedSlice `json:"BlockParsers" xml:"BlockParsers,xdefault"`,
    export inline_parsers: util::PrioritizedSlice `json:"InlineParsers" xml:"InlineParsers,xdefault"`,
    export paragraph_transformers: util::PrioritizedSlice `json:"ParagraphTransformers" xml:"ParagraphTransformers,xdefault"`,
    export ast_transformers: util::PrioritizedSlice `json:"ASTTransformers" xml:"ASTTransformers,xdefault"`,
    export escaped_space: boolean `json:"EscapedSpace" xml:"EscapedSpace,xdefault"`,
}

// NewConfig returns a new Config.
export function new_config() -> &Config {
    return &Config { options: ({OptionName: any})::new(), block_parsers: util::PrioritizedSlice::with_length(0), inline_parsers: util::PrioritizedSlice::with_length(0), paragraph_transformers: util::PrioritizedSlice::with_length(0), ast_transformers: util::PrioritizedSlice::with_length(0) }
}

// An Option interface is a functional option type for the Parser.
export interface Option {
    function set_parser_option(&Config)
}

// OptionName is a name of parser options.
export type OptionName = string

// Attribute is an option name that spacify attributes of elements.
const OPT_ATTRIBUTE: OptionName = "Attribute"

struct WithAttribute {
}

export function (o: &WithAttribute).set_parser_option(mutable c: &Config) {
    c.options[OPT_ATTRIBUTE] = true
}

// WithAttribute is a functional option that enables custom attributes.
export function with_attribute() -> Option {
    return &WithAttribute {}
}

// A Parser interface parses Markdown text into AST nodes.
export interface Parser {
    function parse(reader: text::Reader, opts: [ParseOption]...) -> ast::Node
    function add_options([Option]...)
}

// A SetOptioner interface sets the given option to the object.
export interface SetOptioner {
    function set_option(name: OptionName, value: any)
}

// A BlockParser interface parses a block level element like Paragraph, List,
// Blockquote etc.
export interface BlockParser {
    function trigger() -> [byte]
    function open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State)
    function continue(node: ast::Node, reader: text::Reader, pc: Context) -> State
    function close(node: ast::Node, reader: text::Reader, pc: Context)
    function can_interrupt_paragraph() -> boolean
    function can_accept_indented_line() -> boolean
}

// An InlineParser interface parses an inline level element like CodeSpan, Link etc.
export interface InlineParser {
    function trigger() -> [byte]
    function parse(parent: ast::Node, block: text::Reader, pc: Context) -> ast::Node
}

// A CloseBlocker interface is a callback function that will be
// called when block is closed in the inline parsing.
export interface CloseBlocker {
    function close_block(parent: ast::Node, block: text::Reader, pc: Context)
}

// A ParagraphTransformer transforms parsed Paragraph nodes.
// For example, link references are searched in parsed Paragraphs.
export interface ParagraphTransformer {
    function transform(node: &ast::Paragraph, reader: text::Reader, pc: Context)
}

// ASTTransformer transforms entire Markdown document AST tree.
export interface ASTTransformer {
    function transform(node: &ast::Document, reader: text::Reader, pc: Context)
}

// DefaultBlockParsers returns a new list of default BlockParsers.
// Priorities of default BlockParsers are:
//
//	SetextHeadingParser, 100
//	ThematicBreakParser, 200
//	ListParser, 300
//	ListItemParser, 400
//	CodeBlockParser, 500
//	ATXHeadingParser, 600
//	FencedCodeBlockParser, 700
//	BlockquoteParser, 800
//	HTMLBlockParser, 900
//	ParagraphParser, 1000
export function default_block_parsers() -> [util::PrioritizedValue] {
    return ([util::PrioritizedValue]) { util::prioritized(new_setext_heading_parser(), 100), util::prioritized(new_thematic_break_parser(), 200), util::prioritized(new_list_parser(), 300), util::prioritized(new_list_item_parser(), 400), util::prioritized(new_code_block_parser(), 500), util::prioritized(new_atx_heading_parser(), 600), util::prioritized(new_fenced_code_block_parser(), 700), util::prioritized(new_blockquote_parser(), 800), util::prioritized(new_html_block_parser(), 900), util::prioritized(new_paragraph_parser(), 1000) }
}

// DefaultInlineParsers returns a new list of default InlineParsers.
// Priorities of default InlineParsers are:
//
//	CodeSpanParser, 100
//	LinkParser, 200
//	AutoLinkParser, 300
//	RawHTMLParser, 400
//	EmphasisParser, 500
export function default_inline_parsers() -> [util::PrioritizedValue] {
    return ([util::PrioritizedValue]) { util::prioritized(new_code_span_parser(), 100), util::prioritized(new_link_parser(), 200), util::prioritized(new_auto_link_parser(), 300), util::prioritized(new_raw_html_parser(), 400), util::prioritized(new_emphasis_parser(), 500) }
}

// DefaultParagraphTransformers returns a new list of default ParagraphTransformers.
// Priorities of default ParagraphTransformers are:
//
//	LinkReferenceParagraphTransformer, 100
export function default_paragraph_transformers() -> [util::PrioritizedValue] {
    return ([util::PrioritizedValue]) { util::prioritized(link_reference_paragraph_transformer, 100) }
}

// A Block struct holds a node and correspond parser pair.
export struct Block {
    export node: ast::Node `json:"Node" xml:"Node,xdefault"`,
    export parser: BlockParser `json:"Parser" xml:"Parser,xdefault"`,
}

struct Parser_1 {
    options: {OptionName: any},
    block_parsers: [[BlockParser]; 256],
    free_block_parsers: [BlockParser],
    inline_parsers: [[InlineParser]; 256],
    close_blockers: [CloseBlocker],
    paragraph_transformers: [ParagraphTransformer],
    ast_transformers: [ASTTransformer],
    escaped_space: boolean,
    config: &Config,
    init_sync: sync::Once,
}

struct WithBlockParsers {
    value: [util::PrioritizedValue],
}

export function (o: &WithBlockParsers).set_parser_option(mutable c: &Config) {
    c.block_parsers = c.block_parsers.extend(o.value)
}

// WithBlockParsers is a functional option that allow you to add
// BlockParsers to the parser.
export function with_block_parsers(bs: [util::PrioritizedValue]...) -> Option {
    return &WithBlockParsers { value: bs }
}

struct WithInlineParsers {
    value: [util::PrioritizedValue],
}

export function (o: &WithInlineParsers).set_parser_option(mutable c: &Config) {
    c.inline_parsers = c.inline_parsers.extend(o.value)
}

// WithInlineParsers is a functional option that allow you to add
// InlineParsers to the parser.
export function with_inline_parsers(bs: [util::PrioritizedValue]...) -> Option {
    return &WithInlineParsers { value: bs }
}

struct WithParagraphTransformers {
    value: [util::PrioritizedValue],
}

export function (o: &WithParagraphTransformers).set_parser_option(mutable c: &Config) {
    c.paragraph_transformers = c.paragraph_transformers.extend(o.value)
}

// WithParagraphTransformers is a functional option that allow you to add
// ParagraphTransformers to the parser.
export function with_paragraph_transformers(ps: [util::PrioritizedValue]...) -> Option {
    return &WithParagraphTransformers { value: ps }
}

struct WithASTTransformers {
    value: [util::PrioritizedValue],
}

export function (o: &WithASTTransformers).set_parser_option(mutable c: &Config) {
    c.ast_transformers = c.ast_transformers.extend(o.value)
}

// WithASTTransformers is a functional option that allow you to add
// ASTTransformers to the parser.
export function with_ast_transformers(ps: [util::PrioritizedValue]...) -> Option {
    return &WithASTTransformers { value: ps }
}

struct WithEscapedSpace {
}

export function (o: &WithEscapedSpace).set_parser_option(mutable c: &Config) {
    c.escaped_space = true
}

// WithEscapedSpace is a functional option indicates that a '\' escaped half-space(0x20) should not trigger parsers.
export function with_escaped_space() -> Option {
    return &WithEscapedSpace {}
}

struct WithOption {
    name: OptionName,
    value: any,
}

export function (o: &WithOption).set_parser_option(mutable c: &Config) {
    c.options[o.name] = o.value
}

// WithOption is a functional option that allow you to set
// an arbitrary option to the parser.
export function with_option(name: OptionName, value: any) -> Option {
    return &WithOption { name: name, value: value }
}

// NewParser returns a new Parser with given options.
export function new_parser(options: [Option]...) -> Parser {
    let config = new_config()
    for opt in options {
        opt.set_parser_option(config)
    }
    let p = &Parser_1 { options: ({OptionName: any})::new(), config: config }
    return p
}

export function (p: &Parser_1).add_options(opts: [Option]...) {
    for opt in opts {
        opt.set_parser_option(p.config)
    }
}

function (mutable p: &Parser_1).add_block_parser(v: util::PrioritizedValue, options: {OptionName: any}) {
    let (bp, mutable ok) = try_as<BlockParser>(v.value)
    if not ok {
        panic(fmt::sprintf("%v is not a BlockParser", v.value))
    }
    let tcs = bp.trigger()
    let (so, _tmp) = try_as<SetOptioner>(v.value)
    ok = _tmp
    if ok {
        for (oname, ovalue) in options {
            so.set_option(oname, ovalue)
        }
    }
    if tcs == nil {
        p.free_block_parsers = p.free_block_parsers.appending(bp)
    } else {
        for tc in tcs {
            if p.block_parsers[tc] == nil {
                p.block_parsers[tc] = ([BlockParser])::with_length(0)
            }
            p.block_parsers[tc] = p.block_parsers[tc].appending(bp)
        }
    }
}

function (mutable p: &Parser_1).add_inline_parser(v: util::PrioritizedValue, options: {OptionName: any}) {
    let (ip, mutable ok) = try_as<InlineParser>(v.value)
    if not ok {
        panic(fmt::sprintf("%v is not a InlineParser", v.value))
    }
    let tcs = ip.trigger()
    let (so, _tmp) = try_as<SetOptioner>(v.value)
    ok = _tmp
    if ok {
        for (oname, ovalue) in options {
            so.set_option(oname, ovalue)
        }
    }
    {
        let (cb, mutable ok_1) = try_as<CloseBlocker>(ip)
        if ok_1 {
            p.close_blockers = p.close_blockers.appending(cb)
        }
    }
    for tc in tcs {
        if p.inline_parsers[tc] == nil {
            p.inline_parsers[tc] = ([InlineParser])::with_length(0)
        }
        p.inline_parsers[tc] = p.inline_parsers[tc].appending(ip)
    }
}

function (mutable p: &Parser_1).add_paragraph_transformer(v: util::PrioritizedValue, options: {OptionName: any}) {
    let (pt, mutable ok) = try_as<ParagraphTransformer>(v.value)
    if not ok {
        panic(fmt::sprintf("%v is not a ParagraphTransformer", v.value))
    }
    let (so, _tmp) = try_as<SetOptioner>(v.value)
    ok = _tmp
    if ok {
        for (oname, ovalue) in options {
            so.set_option(oname, ovalue)
        }
    }
    p.paragraph_transformers = p.paragraph_transformers.appending(pt)
}

function (mutable p: &Parser_1).add_ast_transformer(v: util::PrioritizedValue, options: {OptionName: any}) {
    let (at, mutable ok) = try_as<ASTTransformer>(v.value)
    if not ok {
        panic(fmt::sprintf("%v is not a ASTTransformer", v.value))
    }
    let (so, _tmp) = try_as<SetOptioner>(v.value)
    ok = _tmp
    if ok {
        for (oname, ovalue) in options {
            so.set_option(oname, ovalue)
        }
    }
    p.ast_transformers = p.ast_transformers.appending(at)
}

// A ParseConfig struct is a data structure that holds configuration of the Parser.Parse.
export struct ParseConfig {
    export context: Context `json:"Context" xml:"Context,xdefault"`,
}

// A ParseOption is a functional option type for the Parser.Parse.
export type ParseOption = (c: &ParseConfig) -> unit

// WithContext is a functional option that allow you to override
// a default context.
export function with_context(context: Context) -> ParseOption {
    return function(mutable c: &ParseConfig) {
        c.context = context
    }
}

export function (mutable p: &Parser_1).parse(reader: text::Reader, opts: [ParseOption]...) -> ast::Node {
    p.init_sync.do(function() {
        p.config.block_parsers.sort()
        for v in p.config.block_parsers {
            p.add_block_parser(v, p.config.options)
        }
        for i in 0..<p.block_parsers.length() {
            if p.block_parsers[i] != nil {
                p.block_parsers[i] = p.block_parsers[i].extend(p.free_block_parsers)
            }
        }
        p.config.inline_parsers.sort()
        for v_1 in p.config.inline_parsers {
            p.add_inline_parser(v_1, p.config.options)
        }
        p.config.paragraph_transformers.sort()
        for v_2 in p.config.paragraph_transformers {
            p.add_paragraph_transformer(v_2, p.config.options)
        }
        p.config.ast_transformers.sort()
        for v_3 in p.config.ast_transformers {
            p.add_ast_transformer(v_3, p.config.options)
        }
        p.escaped_space = p.config.escaped_space
        p.config = nil
    })
    let mutable c = &ParseConfig {}
    for opt in opts {
        opt(c)
    }
    if c.context == nil {
        c.context = new_context()
    }
    let pc = c.context
    let root = ast::new_document()
    p.parse_blocks(root, reader, pc)
    let block_reader = text::new_block_reader(reader.source(), nil)
    p.walk_block(root, function(node: ast::Node) {
        p.parse_block(block_reader, node, pc)
    })
    for at in p.ast_transformers {
        at.transform(root, reader, pc)
    }
    return root
}

function (p: &Parser_1).transform_paragraph(node: &ast::Paragraph, reader: text::Reader, pc: Context) -> boolean {
    for pt in p.paragraph_transformers {
        pt.transform(node, reader, pc)
        if node.parent() == nil {
            return true
        }
    }
    return false
}

function (p: &Parser_1).close_blocks(from: integer, to: integer, reader: text::Reader, pc: Context) {
    let mutable blocks = pc.opened_blocks()
    {
        let mutable i = from
        while i >= to {
            let node = blocks[i].node
            let (paragraph, ok) = try_as<&ast::Paragraph>(node)
            if ok and (node.parent() != nil) {
                p.transform_paragraph(paragraph, reader, pc)
            }
            if node.parent() != nil {
                blocks[i].parser.close(blocks[i].node, reader, pc)
            }
            i -= 1
        }
    }
    if from == (blocks.length() - 1) {
        blocks = blocks[0..<to]
    } else {
        blocks = blocks[0..<to].extend(blocks[from + 1..])
    }
    pc.set_opened_blocks(blocks)
}

type BlockOpenResult = integer

const PARAGRAPH_CONTINUATION: BlockOpenResult = 0 + 1
const NEW_BLOCKS_OPENED: BlockOpenResult = 1 + 1
const NO_BLOCKS_OPENED: BlockOpenResult = 2 + 1

function (p: &Parser_1).open_blocks(mutable parent: ast::Node, blank_line: boolean, reader: text::Reader, pc: Context) -> BlockOpenResult {
    let mutable result = (NO_BLOCKS_OPENED as BlockOpenResult)
    let mutable continuable = false
    let mutable last_block = pc.last_opened_block()
    if last_block.node != nil {
        continuable = ast::is_paragraph(last_block.node)
    }
    label 'retry:
    let mutable bps: [BlockParser] = nil
    let (line, _) = reader.peek_line()
    let (w, pos) = util::indent_width(line, reader.line_offset())
    if w >= line.length() {
        pc.set_block_offset(-1)
        pc.set_block_indent(-1)
    } else {
        pc.set_block_offset(pos)
        pc.set_block_indent(w)
    }
    if (line == nil) or (line[0] == '\n') {
        jump 'continuable
    }
    bps = p.free_block_parsers
    if pos < line.length() {
        bps = p.block_parsers[line[pos]]
        if bps == nil {
            bps = p.free_block_parsers
        }
    }
    if bps == nil {
        jump 'continuable
    }
    for bp in bps {
        if continuable and (result == NO_BLOCKS_OPENED) and not bp.can_interrupt_paragraph() {
            continue
        }
        if (w > 3) and not bp.can_accept_indented_line() {
            continue
        }
        last_block = pc.last_opened_block()
        let last = last_block.node
        let (node, state) = bp.open(parent, reader, pc)
        if node != nil {
            if (state & REQUIRE_PARAGRAPH) != 0 {
                if last == parent.last_child() {
                    last_block.parser.close(last, reader, pc)
                    let blocks = pc.opened_blocks()
                    pc.set_opened_blocks(blocks[0..<blocks.length() - 1])
                    if p.transform_paragraph(assert_as<&ast::Paragraph>(last), reader, pc) {
                        continuable = false
                        jump 'retry
                    }
                }
            }
            node.set_blank_previous_lines(blank_line)
            if (last != nil) and (last.parent() == nil) {
                let last_pos = pc.opened_blocks().length() - 1
                p.close_blocks(last_pos, last_pos, reader, pc)
            }
            parent.append_child(parent, node)
            result = NEW_BLOCKS_OPENED
            let be = Block { node: node, parser: bp }
            pc.set_opened_blocks(pc.opened_blocks().appending(be))
            if (state & HAS_CHILDREN) != 0 {
                parent = node
                jump 'retry
            }
            break
        }
    }
    label 'continuable:
    if (result == NO_BLOCKS_OPENED) and continuable {
        let state_1 = last_block.parser.continue(last_block.node, reader, pc)
        if (state_1 & CONTINUE) != 0 {
            result = PARAGRAPH_CONTINUATION
        }
    }
    return result
}

struct LineStat {
    line_num: integer,
    level: integer,
    is_blank: boolean,
}

function is_blank_line(line_num: integer, level: integer, stats: [LineStat]) -> boolean {
    let mutable ret = true
    {
        let mutable i = stats.length() - 1 - level
        while i >= 0 {
            ret = false
            let s = stats[i]
            if s.line_num == line_num {
                if (s.level < level) and s.is_blank {
                    return true
                } else if s.level == level {
                    return s.is_blank
                }
            }
            if s.line_num < line_num {
                return ret
            }
            i -= 1
        }
    }
    return ret
}

function (p: &Parser_1).parse_blocks(parent: ast::Node, reader: text::Reader, pc: Context) {
    pc.set_opened_blocks(([Block])::with_length(0))
    let mutable blank_lines = ([LineStat])::with_capacity(128)
    let mutable is_blank = false
    loop {
        let (_, lines, ok) = reader.skip_blank_lines()
        if not ok {
            return
        }
        let (line_num, _) = reader.position()
        if lines != 0 {
            blank_lines = blank_lines[0..<0]
            let l = pc.opened_blocks().length()
            {
                let mutable i = 0
                while i < l {
                    blank_lines = blank_lines.appending(LineStat { line_num: line_num - 1, level: i, is_blank: lines != 0 })
                    i += 1
                }
            }
        }
        is_blank = is_blank_line(line_num - 1, 0, blank_lines)
        if p.open_blocks(parent, is_blank, reader, pc) != NEW_BLOCKS_OPENED {
            return
        }
        reader.advance_line()
        loop {
            let opened_blocks = pc.opened_blocks()
            let l_1 = opened_blocks.length()
            if l_1 == 0 {
                break
            }
            let mutable last_index = l_1 - 1
            {
                let mutable i_1 = 0
                while i_1 < l_1 {
                    let be = opened_blocks[i_1]
                    let (line, _) = reader.peek_line()
                    if line == nil {
                        p.close_blocks(last_index, 0, reader, pc)
                        reader.advance_line()
                        return
                    }
                    let (line_num_1, _) = reader.position()
                    blank_lines = blank_lines.appending(LineStat { line_num: line_num_1, level: i_1, is_blank: util::is_blank(line) })
                    if not ast::is_paragraph(be.node) {
                        let state = be.parser.continue(be.node, reader, pc)
                        if (state & CONTINUE) != 0 {
                            if ((state & HAS_CHILDREN) != 0) and (i_1 == last_index) {
                                is_blank = is_blank_line(line_num_1 - 1, i_1, blank_lines)
                                p.open_blocks(be.node, is_blank, reader, pc)
                                break
                            }
                            i_1 += 1
                            continue
                        }
                    }
                    is_blank = is_blank_line(line_num_1 - 1, i_1, blank_lines)
                    let mutable this_parent = parent
                    if i_1 != 0 {
                        this_parent = opened_blocks[i_1 - 1].node
                    }
                    let last_node = opened_blocks[last_index].node
                    let result = p.open_blocks(this_parent, is_blank, reader, pc)
                    if result != PARAGRAPH_CONTINUATION {
                        if opened_blocks[last_index].node != last_node {
                            last_index -= 1
                        }
                        p.close_blocks(last_index, i_1, reader, pc)
                    }
                    break
                    i_1 += 1
                }
            }
            reader.advance_line()
        }
    }
}

function (p: &Parser_1).walk_block(block: ast::Node, cb: (node: ast::Node) -> unit) {
    {
        let mutable c = block.first_child()
        while c != nil {
            p.walk_block(c, cb)
            c = c.next_sibling()
        }
    }
    cb(block)
}

const LINE_BREAK_HARD: uint8 = 1 << 0
const LINE_BREAK_SOFT: uint8 = 1 << 1
const LINE_BREAK_VISIBLE: uint8 = 1 << 2

function (p: &Parser_1).parse_block(block: text::BlockReader, parent: ast::Node, pc: Context) {
    if parent.is_raw() {
        return
    }
    let mutable escaped = false
    let source = block.source()
    block.reset(parent.lines())
    loop {
        label 'retry:
        let (line, _) = block.peek_line()
        if line == nil {
            break
        }
        let mutable line_length = line.length()
        let mutable line_break_flags: uint8 = 0
        let has_new_line = line[line_length - 1] == '\n'
        if (((line_length >= 3) and (line[line_length - 2] == '\\') and (line[line_length - 3] != '\\')) or ((line_length == 2) and (line[line_length - 2] == '\\'))) and has_new_line {
            line_length -= 2
            line_break_flags |= LINE_BREAK_HARD | LINE_BREAK_VISIBLE
        } else if (((line_length >= 4) and (line[line_length - 3] == '\\') and (line[line_length - 2] == '\r') and (line[line_length - 4] != '\\')) or ((line_length == 3) and (line[line_length - 3] == '\\') and (line[line_length - 2] == '\r'))) and has_new_line {
            line_length -= 3
            line_break_flags |= LINE_BREAK_HARD | LINE_BREAK_VISIBLE
        } else if (line_length >= 3) and (line[line_length - 3] == ' ') and (line[line_length - 2] == ' ') and has_new_line {
            line_length -= 3
            line_break_flags |= LINE_BREAK_HARD
        } else if (line_length >= 4) and (line[line_length - 4] == ' ') and (line[line_length - 3] == ' ') and (line[line_length - 2] == '\r') and has_new_line {
            line_length -= 4
            line_break_flags |= LINE_BREAK_HARD
        } else if has_new_line {
            line_break_flags |= LINE_BREAK_SOFT
        }
        let (l, mutable start_position) = block.position()
        let mutable n = 0
        {
            let mutable i = 0
            while i < line_length {
                let c = line[i]
                if c == '\n' {
                    break
                }
                let is_space = util::is_space(c) and (c != '\r') and (c != '\n')
                let is_punct = util::is_punct(c)
                if (is_punct and not escaped) or (is_space and not (escaped and p.escaped_space)) or (i == 0) {
                    let mutable parser_char = c
                    if is_space or ((i == 0) and not is_punct) {
                        parser_char = ' '
                    }
                    let ips = p.inline_parsers[parser_char]
                    if ips != nil {
                        block.advance(n)
                        n = 0
                        let (saved_line, saved_position) = block.position()
                        if i != 0 {
                            let (_, current_position) = block.position()
                            ast::merge_or_append_text_segment(parent, start_position.between(current_position))
                            (_, start_position) = block.position()
                        }
                        let mutable inline_node: ast::Node = nil
                        for ip in ips {
                            inline_node = ip.parse(parent, block, pc)
                            if inline_node != nil {
                                break
                            }
                            block.set_position(saved_line, saved_position)
                        }
                        if inline_node != nil {
                            parent.append_child(parent, inline_node)
                            jump 'retry
                        }
                    }
                }
                if escaped {
                    escaped = false
                    n += 1
                    i += 1
                    continue
                }
                if c == '\\' {
                    escaped = true
                    n += 1
                    i += 1
                    continue
                }
                escaped = false
                n += 1
                i += 1
            }
        }
        if n != 0 {
            block.advance(n)
        }
        let (current_l, current_position_1) = block.position()
        if l != current_l {
            continue
        }
        let diff = start_position.between(current_position_1)
        let mutable text_1: &ast::Text = nil
        if (line_break_flags & (LINE_BREAK_HARD | LINE_BREAK_VISIBLE)) == (LINE_BREAK_HARD | LINE_BREAK_VISIBLE) {
            text_1 = ast::new_text_segment(diff)
        } else {
            text_1 = ast::new_text_segment(diff.trim_right_space(source))
        }
        text_1.set_soft_line_break((line_break_flags & LINE_BREAK_SOFT) != 0)
        text_1.set_hard_line_break((line_break_flags & LINE_BREAK_HARD) != 0)
        parent.append_child(parent, text_1)
        block.advance_line()
    }
    process_delimiters(nil, pc)
    for ip_1 in p.close_blockers {
        ip_1.close_block(parent, block, pc)
    }
}
