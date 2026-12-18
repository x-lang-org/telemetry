// package meta is a extension for the goldmark(http://github.com/yuin/goldmark).
//
// This extension parses YAML metadata blocks and store metadata to a
// parser.Context.

module meta

import bytes
import fmt
import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast" as gast
import "github.com/yuin/goldmark/extension/ast" as east
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"
import "gopkg.in/yaml.v2"

struct Data {
    export map: {string: any} `json:"Map" xml:"Map,xdefault"`,
    export items: yaml::MapSlice `json:"Items" xml:"Items,xdefault"`,
    export error: Error `json:"Error" xml:"Error,xdefault"`,
    export node: gast::Node `json:"Node" xml:"Node,xdefault"`,
}

let context_key = parser::new_context_key()

// Option interface sets options for this extension.
export interface Option {
    private function meta_option()
}

// Get returns a YAML metadata.
export function get(pc: parser::Context) -> {string: any} {
    let v = pc.get(context_key)
    if v == nil {
        return nil
    }
    let d = assert_as<&Data>(v)
    return d.map
}

// TryGet tries to get a YAML metadata.
// If there are YAML parsing errors, then nil and error are returned
export function try_get(pc: parser::Context) -> ({string: any}, Error) {
    let dtmp = pc.get(context_key)
    if dtmp == nil {
        return (nil, nil)
    }
    let d = assert_as<&Data>(dtmp)
    if d.error != nil {
        return (nil, d.error)
    }
    return (d.map, nil)
}

// GetItems returns a YAML metadata.
// GetItems preserves defined key order.
export function get_items(pc: parser::Context) -> yaml::MapSlice {
    let v = pc.get(context_key)
    if v == nil {
        return nil
    }
    let d = assert_as<&Data>(v)
    return d.items
}

// TryGetItems returns a YAML metadata.
// TryGetItems preserves defined key order.
// If there are YAML parsing errors, then nil and erro are returned.
export function try_get_items(pc: parser::Context) -> (yaml::MapSlice, Error) {
    let dtmp = pc.get(context_key)
    if dtmp == nil {
        return (nil, nil)
    }
    let d = assert_as<&Data>(dtmp)
    if d.error != nil {
        return (nil, d.error)
    }
    return (d.items, nil)
}

struct MetaParser {
}

let default_parser = &MetaParser {}

// NewParser returns a BlockParser that can parse YAML metadata blocks.
export function new_parser() -> parser::BlockParser {
    return default_parser
}

function is_separator(mutable line: [byte]) -> boolean {
    line = util::trim_right_space(util::trim_left_space(line))
    {
        let mutable i = 0
        while i < line.length() {
            if line[i] != '-' {
                return false
            }
            i += 1
        }
    }
    return true
}

export function (b: &MetaParser).trigger() -> [byte] {
    return ([byte]) { '-' }
}

export function (b: &MetaParser).open(parent: gast::Node, reader: text::Reader, pc: parser::Context) -> (gast::Node, parser::State) {
    let (linenum, _) = reader.position()
    if linenum != 0 {
        return (nil, parser::NO_CHILDREN)
    }
    let (line, _) = reader.peek_line()
    if is_separator(line) {
        return (gast::new_text_block(), parser::NO_CHILDREN)
    }
    return (nil, parser::NO_CHILDREN)
}

export function (b: &MetaParser).continue(node: gast::Node, reader: text::Reader, pc: parser::Context) -> parser::State {
    let (line, segment) = reader.peek_line()
    if is_separator(line) and not util::is_blank(line) {
        reader.advance(segment.len())
        return parser::CLOSE
    }
    node.lines().append(segment)
    return parser::CONTINUE | parser::NO_CHILDREN
}

export function (b: &MetaParser).close(node: gast::Node, reader: text::Reader, pc: parser::Context) {
    let lines = node.lines()
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable i = 0
        while i < lines.len() {
            let segment = lines.at(i)
            buf.write(segment.value(reader.source()))
            i += 1
        }
    }
    let mutable d = &Data {}
    d.node = node
    let meta_1 = ({string: any})::new()
    {
        let err = yaml::unmarshal(buf.bytes(), &meta_1)
        if err != nil {
            d.error = err
        } else {
            d.map = meta_1
        }
    }
    let meta_map_slice = yaml::MapSlice::with_length(0)
    {
        let err_1 = yaml::unmarshal(buf.bytes(), &meta_map_slice)
        if err_1 != nil {
            d.error = err_1
        } else {
            d.items = meta_map_slice
        }
    }
    pc.set(context_key, d)
    if d.error == nil {
        node.parent().remove_child(node.parent(), node)
    }
}

export function (b: &MetaParser).can_interrupt_paragraph() -> boolean {
    return false
}

export function (b: &MetaParser).can_accept_indented_line() -> boolean {
    return false
}

struct AstTransformer {
    private TransformerConfig,
}

struct TransformerConfig {
    export table: boolean `json:"Table" xml:"Table,xdefault"`,
    export stores_in_document: boolean `json:"StoresInDocument" xml:"StoresInDocument,xdefault"`,
}

interface TransformerOption extends Option {
    function set_meta_option(&TransformerConfig)
}

let _: TransformerOption = &WithTable {}

struct WithTable {
    value: boolean,
}

function (o: &WithTable).meta_option() {
}

export function (o: &WithTable).set_meta_option(mutable m: &TransformerConfig) {
    m.table = o.value
}

// WithTable is a functional option that renders a YAML metadata as a table.
export function with_table() -> Option {
    return &WithTable { value: true }
}

let _: TransformerOption = &WithStoresInDocument {}

struct WithStoresInDocument {
    value: boolean,
}

function (o: &WithStoresInDocument).meta_option() {
}

export function (o: &WithStoresInDocument).set_meta_option(mutable c: &TransformerConfig) {
    c.stores_in_document = o.value
}

// WithStoresInDocument is a functional option that parser will store YAML meta in ast.Document.Meta().
export function with_stores_in_document() -> Option {
    return &WithStoresInDocument { value: true }
}

function new_transformer(opts: [TransformerOption]...) -> parser::ASTTransformer {
    let p = &AstTransformer { TransformerConfig: TransformerConfig { table: false, stores_in_document: false } }
    for o in opts {
        o.set_meta_option(&p.TransformerConfig)
    }
    return p
}

export function (a: &AstTransformer).transform(node: &gast::Document, reader: text::Reader, pc: parser::Context) {
    let dtmp = pc.get(context_key)
    if dtmp == nil {
        return
    }
    let d = assert_as<&Data>(dtmp)
    if d.error != nil {
        let msg = gast::new_string((fmt::sprintf("<!-- %s -->", d.error) as [byte]))
        msg.set_code(true)
        d.node.append_child(d.node, msg)
        return
    }
    if a.table {
        let meta_1 = get_items(pc)
        if meta_1 == nil {
            return
        }
        let table = east::new_table()
        let mutable alignments = ([east::Alignment])::with_length(0)
        for _ in meta_1 {
            alignments = alignments.appending(east::ALIGN_NONE)
        }
        let mutable row = east::new_table_row(alignments)
        for item in meta_1 {
            let cell = east::new_table_cell()
            cell.append_child(cell, gast::new_string((fmt::sprintf("%v", item.key) as [byte])))
            row.append_child(row, cell)
        }
        table.append_child(table, east::new_table_header(row))
        row = east::new_table_row(alignments)
        for item_1 in meta_1 {
            let cell_1 = east::new_table_cell()
            cell_1.append_child(cell_1, gast::new_string((fmt::sprintf("%v", item_1.value) as [byte])))
            row.append_child(row, cell_1)
        }
        table.append_child(table, row)
        node.insert_before(node, node.first_child(), table)
    }
    if a.stores_in_document {
        for (k, v) in d.map {
            node.add_meta(k, v)
        }
    }
}

struct Meta {
    options: [Option],
}

// Meta is a extension for the goldmark.
export let meta = &Meta {}

// New returns a new Meta extension.
export function new(opts: [Option]...) -> goldmark::Extender {
    let e = &Meta { options: opts }
    return e
}

// Extend implements goldmark.Extender.
export function (e: &Meta).extend(m: goldmark::Markdown) {
    let mutable topts = ([TransformerOption])::with_length(0)
    for opt in e.options {
        {
            let (topt, ok) = try_as<TransformerOption>(opt)
            if ok {
                topts = topts.appending(topt)
            }
        }
    }
    m.parser().add_options(parser::with_block_parsers(util::prioritized(new_parser(), 0)))
    m.parser().add_options(parser::with_ast_transformers(util::prioritized(new_transformer(topts...), 0)))
}
