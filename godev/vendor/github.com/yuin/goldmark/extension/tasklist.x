module extension

import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast" as gast
import "github.com/yuin/goldmark/extension/ast"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer"
import "github.com/yuin/goldmark/renderer/html"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"
import regexp

let task_list_regexp = regexp::must_compile("^\\[([\\sxX])\\]\\s*")

struct TaskCheckBoxParser {
}

let default_task_check_box_parser = &TaskCheckBoxParser {}

// NewTaskCheckBoxParser returns a new  InlineParser that can parse
// checkboxes in list items.
// This parser must take precedence over the parser.LinkParser.
export function new_task_check_box_parser() -> parser::InlineParser {
    return default_task_check_box_parser
}

export function (s: &TaskCheckBoxParser).trigger() -> [byte] {
    return ([byte]) { '[' }
}

export function (s: &TaskCheckBoxParser).parse(parent: gast::Node, block: text::Reader, pc: parser::Context) -> gast::Node {
    if (parent.parent() == nil) or (parent.parent().first_child() != parent) {
        return nil
    }
    {
        let (_, ok) = try_as<&gast::ListItem>(parent.parent())
        if not ok {
            return nil
        }
    }
    let (line, _) = block.peek_line()
    let m = task_list_regexp.find_submatch_index(line)
    if m == nil {
        return nil
    }
    let value = line[m[2]..<m[3]][0]
    block.advance(m[1])
    let checked = (value == 'x') or (value == 'X')
    return ast::new_task_check_box(checked)
}

export function (s: &TaskCheckBoxParser).close_block(parent: gast::Node, pc: parser::Context) {
}

// TaskCheckBoxHTMLRenderer is a renderer.NodeRenderer implementation that
// renders checkboxes in list items.
export struct TaskCheckBoxHTMLRenderer {
    export html::Config,
}

// NewTaskCheckBoxHTMLRenderer returns a new TaskCheckBoxHTMLRenderer.
export function new_task_check_box_html_renderer(opts: [html::Option]...) -> renderer::NodeRenderer {
    let r = &TaskCheckBoxHTMLRenderer { Config: html::new_config() }
    for opt in opts {
        opt.set_html_option(&r.Config)
    }
    return r
}

// RegisterFuncs implements renderer.NodeRenderer.RegisterFuncs.
export function (r: &TaskCheckBoxHTMLRenderer).register_funcs(reg: renderer::NodeRendererFuncRegisterer) {
    reg.register(ast::kind_task_check_box, r.render_task_check_box)
}

function (r: &TaskCheckBoxHTMLRenderer).render_task_check_box(w: util::BufWriter, source: [byte], node: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if not entering {
        return (gast::WALK_CONTINUE, nil)
    }
    let n = assert_as<&ast::TaskCheckBox>(node)
    if n.is_checked {
        w.write_string("<input checked=\"\" disabled=\"\" type=\"checkbox\"")
    } else {
        w.write_string("<input disabled=\"\" type=\"checkbox\"")
    }
    if r.xhtml {
        w.write_string(" /> ")
    } else {
        w.write_string("> ")
    }
    return (gast::WALK_CONTINUE, nil)
}

struct TaskList {
}

// TaskList is an extension that allow you to use GFM task lists.
export let task_list = &TaskList {}

export function (e: &TaskList).extend(m: goldmark::Markdown) {
    m.parser().add_options(parser::with_inline_parsers(util::prioritized(new_task_check_box_parser(), 0)))
    m.renderer().add_options(renderer::with_node_renderers(util::prioritized(new_task_check_box_html_renderer(), 500)))
}
