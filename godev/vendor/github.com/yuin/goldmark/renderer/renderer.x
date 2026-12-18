// Package renderer renders the given AST to certain formats.

module renderer

import bufio
import io
import sync
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/util"

// A Config struct is a data structure that holds configuration of the Renderer.
export struct Config {
    export options: {OptionName: any} `json:"Options" xml:"Options,xdefault"`,
    export node_renderers: util::PrioritizedSlice `json:"NodeRenderers" xml:"NodeRenderers,xdefault"`,
}

// NewConfig returns a new Config
export function new_config() -> &Config {
    return &Config { options: ({OptionName: any})::new(), node_renderers: util::PrioritizedSlice::with_length(0) }
}

// An OptionName is a name of the option.
export type OptionName = string

// An Option interface is a functional option type for the Renderer.
export interface Option {
    function set_config(&Config)
}

struct WithNodeRenderers {
    value: [util::PrioritizedValue],
}

export function (o: &WithNodeRenderers).set_config(mutable c: &Config) {
    c.node_renderers = c.node_renderers.extend(o.value)
}

// WithNodeRenderers is a functional option that allow you to add
// NodeRenderers to the renderer.
export function with_node_renderers(ps: [util::PrioritizedValue]...) -> Option {
    return &WithNodeRenderers { value: ps }
}

struct WithOption {
    name: OptionName,
    value: any,
}

export function (o: &WithOption).set_config(mutable c: &Config) {
    c.options[o.name] = o.value
}

// WithOption is a functional option that allow you to set
// an arbitrary option to the parser.
export function with_option(name: OptionName, value: any) -> Option {
    return &WithOption { name: name, value: value }
}

// A SetOptioner interface sets given option to the object.
export interface SetOptioner {
    function set_option(name: OptionName, value: any)
}

// NodeRendererFunc is a function that renders a given node.
export type NodeRendererFunc = (writer: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error)

// A NodeRenderer interface offers NodeRendererFuncs.
export interface NodeRenderer {
    function register_funcs(NodeRendererFuncRegisterer)
}

// A NodeRendererFuncRegisterer registers
export interface NodeRendererFuncRegisterer {
    function register(ast::NodeKind, NodeRendererFunc)
}

// A Renderer interface renders given AST node to given
// writer with given Renderer.
export interface Renderer {
    function render(w: io::Writer, source: [byte], n: ast::Node) -> Error
    function add_options([Option]...)
}

struct Renderer_1 {
    config: &Config,
    options: {OptionName: any},
    node_renderer_funcs_tmp: {ast::NodeKind: NodeRendererFunc},
    max_kind: integer,
    node_renderer_funcs: [NodeRendererFunc],
    init_sync: sync::Once,
}

// NewRenderer returns a new Renderer with given options.
export function new_renderer(options: [Option]...) -> Renderer {
    let config = new_config()
    for opt in options {
        opt.set_config(config)
    }
    let r = &Renderer_1 { options: ({OptionName: any})::new(), config: config, node_renderer_funcs_tmp: ({ast::NodeKind: NodeRendererFunc})::new() }
    return r
}

export function (r: &Renderer_1).add_options(opts: [Option]...) {
    for opt in opts {
        opt.set_config(r.config)
    }
}

export function (mutable r: &Renderer_1).register(kind: ast::NodeKind, v: NodeRendererFunc) {
    r.node_renderer_funcs_tmp[kind] = v
    if (kind as integer) > r.max_kind {
        r.max_kind = (kind as integer)
    }
}

// Render renders the given AST node to the given writer with the given Renderer.
export function (mutable r: &Renderer_1).render(w: io::Writer, source: [byte], n: ast::Node) -> Error {
    r.init_sync.do(function() {
        r.options = r.config.options
        r.config.node_renderers.sort()
        let l = r.config.node_renderers.length()
        {
            let mutable i = l - 1
            while i >= 0 {
                let v = r.config.node_renderers[i]
                let (nr, _) = try_as<NodeRenderer>(v.value)
                {
                    let (se, ok) = try_as<SetOptioner>(v.value)
                    if ok {
                        for (oname, ovalue) in r.options {
                            se.set_option(oname, ovalue)
                        }
                    }
                }
                nr.register_funcs(r)
                i -= 1
            }
        }
        r.node_renderer_funcs = ([NodeRendererFunc])::with_length(r.max_kind + 1)
        for (kind, nr_1) in r.node_renderer_funcs_tmp {
            r.node_renderer_funcs[kind] = nr_1
        }
        r.config = nil
        r.node_renderer_funcs_tmp = nil
    })
    let (mutable writer, ok_1) = try_as<util::BufWriter>(w)
    if not ok_1 {
        writer = bufio::new_writer(w)
    }
    let mutable err_1 = ast::walk(n, function(n_1: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
        let mutable s = (ast::WALK_CONTINUE as ast::WalkStatus)
        let mutable err: Error = nil
        let f = r.node_renderer_funcs[n_1.kind()]
        if f != nil {
            (s, err) = f(writer, source, n_1, entering)
        }
        return (s, err)
    })
    if err_1 != nil {
        return err_1
    }
    return writer.flush()
}
