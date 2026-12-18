module extension

import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast" as gast
import "github.com/yuin/goldmark/extension/ast"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer"
import "github.com/yuin/goldmark/renderer/html"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct DefinitionListParser {
}

let default_definition_list_parser = &DefinitionListParser {}

// NewDefinitionListParser return a new parser.BlockParser that
// can parse PHP Markdown Extra Definition lists.
export function new_definition_list_parser() -> parser::BlockParser {
    return default_definition_list_parser
}

export function (b: &DefinitionListParser).trigger() -> [byte] {
    return ([byte]) { ':' }
}

export function (b: &DefinitionListParser).open(parent: gast::Node, reader: text::Reader, pc: parser::Context) -> (gast::Node, parser::State) {
    {
        let (_, mutable ok) = try_as<&ast::DefinitionList>(parent)
        if ok {
            return (nil, parser::NO_CHILDREN)
        }
    }
    let (line, _) = reader.peek_line()
    let pos = pc.block_offset()
    let indent = pc.block_indent()
    if (pos < 0) or (line[pos] != ':') or (indent != 0) {
        return (nil, parser::NO_CHILDREN)
    }
    let last = parent.last_child()
    let (mutable w, _) = util::indent_width(line[pos + 1..], pos + 1)
    if w < 1 {
        return (nil, parser::NO_CHILDREN)
    }
    if w >= 8 {
        w = 5
    }
    w += pos + 1
    let (para, last_is_paragraph) = try_as<&gast::Paragraph>(last)
    let mutable list: &ast::DefinitionList = nil
    let mutable status = parser::HAS_CHILDREN
    let mutable ok_1: boolean = false
    if last_is_paragraph {
        (list, ok_1) = assert_as<&ast::DefinitionList>(last.previous_sibling())
        if ok_1 {
            list.offset = w
            list.temporary_paragraph = para
        } else {
            list = ast::new_definition_list(w, para)
            status |= parser::REQUIRE_PARAGRAPH
        }
    } else {
        {
            (list, ok_1) = assert_as<&ast::DefinitionList>(last)
            if ok_1 {
                list.offset = w
                list.temporary_paragraph = nil
            } else {
                return (nil, parser::NO_CHILDREN)
            }
        }
    }
    return (list, status)
}

export function (b: &DefinitionListParser).continue(node: gast::Node, reader: text::Reader, pc: parser::Context) -> parser::State {
    let (line, _) = reader.peek_line()
    if util::is_blank(line) {
        return parser::CONTINUE | parser::HAS_CHILDREN
    }
    let (list, _) = try_as<&ast::DefinitionList>(node)
    let (w, _) = util::indent_width(line, reader.line_offset())
    if w < list.offset {
        return parser::CLOSE
    }
    let (pos, padding) = util::indent_position(line, reader.line_offset(), list.offset)
    reader.advance_and_set_padding(pos, padding)
    return parser::CONTINUE | parser::HAS_CHILDREN
}

export function (b: &DefinitionListParser).close(node: gast::Node, reader: text::Reader, pc: parser::Context) {
}

export function (b: &DefinitionListParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &DefinitionListParser).can_accept_indented_line() -> boolean {
    return false
}

struct DefinitionDescriptionParser {
}

let default_definition_description_parser = &DefinitionDescriptionParser {}

// NewDefinitionDescriptionParser return a new parser.BlockParser that
// can parse definition description starts with ':'.
export function new_definition_description_parser() -> parser::BlockParser {
    return default_definition_description_parser
}

export function (b: &DefinitionDescriptionParser).trigger() -> [byte] {
    return ([byte]) { ':' }
}

export function (b: &DefinitionDescriptionParser).open(parent: gast::Node, reader: text::Reader, pc: parser::Context) -> (gast::Node, parser::State) {
    let (line, _) = reader.peek_line()
    let pos = pc.block_offset()
    let indent = pc.block_indent()
    if (pos < 0) or (line[pos] != ':') or (indent != 0) {
        return (nil, parser::NO_CHILDREN)
    }
    let (mutable list, _) = try_as<&ast::DefinitionList>(parent)
    if list == nil {
        return (nil, parser::NO_CHILDREN)
    }
    let para = list.temporary_paragraph
    list.temporary_paragraph = nil
    if para != nil {
        let lines = para.lines()
        let l = lines.len()
        {
            let mutable i = 0
            while i < l {
                let term = ast::new_definition_term()
                let segment = lines.at(i)
                term.lines().append(segment.trim_right_space(reader.source()))
                list.append_child(list, term)
                i += 1
            }
        }
        para.parent().remove_child(para.parent(), para)
    }
    let (cpos, padding) = util::indent_position(line[pos + 1..], pos + 1, list.offset - pos - 1)
    reader.advance_and_set_padding(cpos + 1, padding)
    return (ast::new_definition_description(), parser::HAS_CHILDREN)
}

export function (b: &DefinitionDescriptionParser).continue(node: gast::Node, reader: text::Reader, pc: parser::Context) -> parser::State {
    return parser::CONTINUE | parser::HAS_CHILDREN
}

export function (b: &DefinitionDescriptionParser).close(node: gast::Node, reader: text::Reader, pc: parser::Context) {
    let mutable desc = assert_as<&ast::DefinitionDescription>(node)
    desc.is_tight = not desc.has_blank_previous_lines()
    if desc.is_tight {
        {
            let mutable gc = desc.first_child()
            while gc != nil {
                let (paragraph, ok) = try_as<&gast::Paragraph>(gc)
                if ok {
                    let text_block = gast::new_text_block()
                    text_block.set_lines(paragraph.lines())
                    desc.replace_child(desc, paragraph, text_block)
                }
                gc = gc.next_sibling()
            }
        }
    }
}

export function (b: &DefinitionDescriptionParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &DefinitionDescriptionParser).can_accept_indented_line() -> boolean {
    return false
}

// DefinitionListHTMLRenderer is a renderer.NodeRenderer implementation that
// renders DefinitionList nodes.
export struct DefinitionListHTMLRenderer {
    export html::Config,
}

// NewDefinitionListHTMLRenderer returns a new DefinitionListHTMLRenderer.
export function new_definition_list_html_renderer(opts: [html::Option]...) -> renderer::NodeRenderer {
    let r = &DefinitionListHTMLRenderer { Config: html::new_config() }
    for opt in opts {
        opt.set_html_option(&r.Config)
    }
    return r
}

// RegisterFuncs implements renderer.NodeRenderer.RegisterFuncs.
export function (r: &DefinitionListHTMLRenderer).register_funcs(reg: renderer::NodeRendererFuncRegisterer) {
    reg.register(ast::kind_definition_list, r.render_definition_list)
    reg.register(ast::kind_definition_term, r.render_definition_term)
    reg.register(ast::kind_definition_description, r.render_definition_description)
}

// DefinitionListAttributeFilter defines attribute names which dl elements can have.
export let definition_list_attribute_filter = html::global_attribute_filter

function (r: &DefinitionListHTMLRenderer).render_definition_list(w: util::BufWriter, source: [byte], n: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        if n.attributes() != nil {
            (_, _) = w.write_string("<dl")
            html::render_attributes(w, n, definition_list_attribute_filter)
            (_, _) = w.write_string(">\n")
        } else {
            (_, _) = w.write_string("<dl>\n")
        }
    } else {
        (_, _) = w.write_string("</dl>\n")
    }
    return (gast::WALK_CONTINUE, nil)
}

// DefinitionTermAttributeFilter defines attribute names which dd elements can have.
export let definition_term_attribute_filter = html::global_attribute_filter

function (r: &DefinitionListHTMLRenderer).render_definition_term(w: util::BufWriter, source: [byte], n: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        if n.attributes() != nil {
            (_, _) = w.write_string("<dt")
            html::render_attributes(w, n, definition_term_attribute_filter)
            _ = w.write_byte('>')
        } else {
            (_, _) = w.write_string("<dt>")
        }
    } else {
        (_, _) = w.write_string("</dt>\n")
    }
    return (gast::WALK_CONTINUE, nil)
}

// DefinitionDescriptionAttributeFilter defines attribute names which dd elements can have.
export let definition_description_attribute_filter = html::global_attribute_filter

function (r: &DefinitionListHTMLRenderer).render_definition_description(w: util::BufWriter, source: [byte], node: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        let n = assert_as<&ast::DefinitionDescription>(node)
        (_, _) = w.write_string("<dd")
        if n.attributes() != nil {
            html::render_attributes(w, n, definition_description_attribute_filter)
        }
        if n.is_tight {
            (_, _) = w.write_string(">")
        } else {
            (_, _) = w.write_string(">\n")
        }
    } else {
        (_, _) = w.write_string("</dd>\n")
    }
    return (gast::WALK_CONTINUE, nil)
}

struct DefinitionList {
}

// DefinitionList is an extension that allow you to use PHP Markdown Extra Definition lists.
export let definition_list = &DefinitionList {}

export function (e: &DefinitionList).extend(m: goldmark::Markdown) {
    m.parser().add_options(parser::with_block_parsers(util::prioritized(new_definition_list_parser(), 101), util::prioritized(new_definition_description_parser(), 102)))
    m.renderer().add_options(renderer::with_node_renderers(util::prioritized(new_definition_list_html_renderer(), 500)))
}
