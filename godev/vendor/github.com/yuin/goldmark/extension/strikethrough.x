module extension

import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast" as gast
import "github.com/yuin/goldmark/extension/ast"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer"
import "github.com/yuin/goldmark/renderer/html"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct StrikethroughDelimiterProcessor {
}

export function (p: &StrikethroughDelimiterProcessor).is_delimiter(b: byte) -> boolean {
    return b == '~'
}

export function (p: &StrikethroughDelimiterProcessor).can_open_closer(opener: &parser::Delimiter, closer: &parser::Delimiter) -> boolean {
    return opener.char == closer.char
}

export function (p: &StrikethroughDelimiterProcessor).on_match(consumes: integer) -> gast::Node {
    return ast::new_strikethrough()
}

let default_strikethrough_delimiter_processor = &StrikethroughDelimiterProcessor {}

struct StrikethroughParser {
}

let default_strikethrough_parser = &StrikethroughParser {}

// NewStrikethroughParser return a new InlineParser that parses
// strikethrough expressions.
export function new_strikethrough_parser() -> parser::InlineParser {
    return default_strikethrough_parser
}

export function (s: &StrikethroughParser).trigger() -> [byte] {
    return ([byte]) { '~' }
}

export function (s: &StrikethroughParser).parse(parent: gast::Node, block: text::Reader, pc: parser::Context) -> gast::Node {
    let before = block.precending_character()
    let (line, segment) = block.peek_line()
    let mutable node = parser::scan_delimiter(line, before, 2, default_strikethrough_delimiter_processor)
    if node == nil {
        return nil
    }
    node.segment = segment.with_stop(segment.start + node.original_length)
    block.advance(node.original_length)
    pc.push_delimiter(node)
    return node
}

export function (s: &StrikethroughParser).close_block(parent: gast::Node, pc: parser::Context) {
}

// StrikethroughHTMLRenderer is a renderer.NodeRenderer implementation that
// renders Strikethrough nodes.
export struct StrikethroughHTMLRenderer {
    export html::Config,
}

// NewStrikethroughHTMLRenderer returns a new StrikethroughHTMLRenderer.
export function new_strikethrough_html_renderer(opts: [html::Option]...) -> renderer::NodeRenderer {
    let r = &StrikethroughHTMLRenderer { Config: html::new_config() }
    for opt in opts {
        opt.set_html_option(&r.Config)
    }
    return r
}

// RegisterFuncs implements renderer.NodeRenderer.RegisterFuncs.
export function (r: &StrikethroughHTMLRenderer).register_funcs(reg: renderer::NodeRendererFuncRegisterer) {
    reg.register(ast::kind_strikethrough, r.render_strikethrough)
}

// StrikethroughAttributeFilter defines attribute names which dd elements can have.
export let strikethrough_attribute_filter = html::global_attribute_filter

function (r: &StrikethroughHTMLRenderer).render_strikethrough(w: util::BufWriter, source: [byte], n: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        if n.attributes() != nil {
            (_, _) = w.write_string("<del")
            html::render_attributes(w, n, strikethrough_attribute_filter)
            _ = w.write_byte('>')
        } else {
            (_, _) = w.write_string("<del>")
        }
    } else {
        (_, _) = w.write_string("</del>")
    }
    return (gast::WALK_CONTINUE, nil)
}

struct Strikethrough {
}

// Strikethrough is an extension that allow you to use strikethrough expression like '~~text~~' .
export let strikethrough = &Strikethrough {}

export function (e: &Strikethrough).extend(m: goldmark::Markdown) {
    m.parser().add_options(parser::with_inline_parsers(util::prioritized(new_strikethrough_parser(), 500)))
    m.renderer().add_options(renderer::with_node_renderers(util::prioritized(new_strikethrough_html_renderer(), 500)))
}
