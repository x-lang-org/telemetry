// Package goldmark implements functions to convert markdown text to a desired format.

module goldmark

import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer"
import "github.com/yuin/goldmark/renderer/html"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"
import io

// DefaultParser returns a new Parser that is configured by default values.
export function default_parser() -> parser::Parser {
    return parser::new_parser(parser::with_block_parsers(parser::default_block_parsers()...), parser::with_inline_parsers(parser::default_inline_parsers()...), parser::with_paragraph_transformers(parser::default_paragraph_transformers()...))
}

// DefaultRenderer returns a new Renderer that is configured by default values.
export function default_renderer() -> renderer::Renderer {
    return renderer::new_renderer(renderer::with_node_renderers(util::prioritized(html::new_renderer(), 1000)))
}

let default_markdown = new()

// Convert interprets a UTF-8 bytes source in Markdown and
// write rendered contents to a writer w.
export function convert(source: [byte], w: io::Writer, opts: [parser::ParseOption]...) -> Error {
    return default_markdown.convert(source, w, opts...)
}

// A Markdown interface offers functions to convert Markdown text to
// a desired format.
export interface Markdown {
    function convert(source: [byte], writer: io::Writer, opts: [parser::ParseOption]...) -> Error
    function parser() -> parser::Parser
    function set_parser(parser::Parser)
    function renderer() -> renderer::Renderer
    function set_renderer(renderer::Renderer)
}

// Option is a functional option type for Markdown objects.
export type Option = (&Markdown_1) -> unit

// WithExtensions adds extensions.
export function with_extensions(ext: [Extender]...) -> Option {
    return function(mutable m: &Markdown_1) {
        m.extensions = m.extensions.extend(ext)
    }
}

// WithParser allows you to override the default parser.
export function with_parser(p: parser::Parser) -> Option {
    return function(mutable m: &Markdown_1) {
        m.parser_field = p
    }
}

// WithParserOptions applies options for the parser.
export function with_parser_options(opts: [parser::Option]...) -> Option {
    return function(m: &Markdown_1) {
        m.parser_field.add_options(opts...)
    }
}

// WithRenderer allows you to override the default renderer.
export function with_renderer(r: renderer::Renderer) -> Option {
    return function(mutable m: &Markdown_1) {
        m.renderer_field = r
    }
}

// WithRendererOptions applies options for the renderer.
export function with_renderer_options(opts: [renderer::Option]...) -> Option {
    return function(m: &Markdown_1) {
        m.renderer_field.add_options(opts...)
    }
}

struct Markdown_1 {
    parser_field: parser::Parser,
    renderer_field: renderer::Renderer,
    extensions: [Extender],
}

// New returns a new Markdown with given options.
export function new(options: [Option]...) -> Markdown {
    let md = &Markdown_1 { parser_field: default_parser(), renderer_field: default_renderer(), extensions: ([Extender])::with_length(0) }
    for opt in options {
        opt(md)
    }
    for e in md.extensions {
        e.extend(md)
    }
    return md
}

export function (m: &Markdown_1).convert(source: [byte], writer: io::Writer, opts: [parser::ParseOption]...) -> Error {
    let reader = text::new_reader(source)
    let doc = m.parser_field.parse(reader, opts...)
    return m.renderer_field.render(writer, source, doc)
}

export function (m: &Markdown_1).parser() -> parser::Parser {
    return m.parser_field
}

export function (mutable m: &Markdown_1).set_parser(v: parser::Parser) {
    m.parser_field = v
}

export function (m: &Markdown_1).renderer() -> renderer::Renderer {
    return m.renderer_field
}

export function (mutable m: &Markdown_1).set_renderer(v: renderer::Renderer) {
    m.renderer_field = v
}

// An Extender interface is used for extending Markdown.
export interface Extender {
    function extend(Markdown)
}
