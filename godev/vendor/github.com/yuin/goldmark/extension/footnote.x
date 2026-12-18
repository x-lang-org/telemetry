module extension

import bytes
import fmt
import strconv
import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast" as gast
import "github.com/yuin/goldmark/extension/ast"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer"
import "github.com/yuin/goldmark/renderer/html"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let footnote_list_key = parser::new_context_key()

let footnote_link_list_key = parser::new_context_key()

struct FootnoteBlockParser {
}

let default_footnote_block_parser = &FootnoteBlockParser {}

// NewFootnoteBlockParser returns a new parser.BlockParser that can parse
// footnotes of the Markdown(PHP Markdown Extra) text.
export function new_footnote_block_parser() -> parser::BlockParser {
    return default_footnote_block_parser
}

export function (b: &FootnoteBlockParser).trigger() -> [byte] {
    return ([byte]) { '[' }
}

export function (b: &FootnoteBlockParser).open(parent: gast::Node, reader: text::Reader, pc: parser::Context) -> (gast::Node, parser::State) {
    let (line, segment) = reader.peek_line()
    let mutable pos = pc.block_offset()
    if (pos < 0) or (line[pos] != '[') {
        return (nil, parser::NO_CHILDREN)
    }
    pos += 1
    if (pos > (line.length() - 1)) or (line[pos] != '^') {
        return (nil, parser::NO_CHILDREN)
    }
    let open = pos + 1
    let mutable closes = 0
    let closure = util::find_closure(line[pos + 1..], '[', ']', false, false)
    closes = pos + 1 + closure
    let next = closes + 1
    if closure > -1 {
        if (next >= line.length()) or (line[next] != ':') {
            return (nil, parser::NO_CHILDREN)
        }
    } else {
        return (nil, parser::NO_CHILDREN)
    }
    let padding = segment.padding
    let label_ = reader.value(text::new_segment((segment.start + open) - padding, (segment.start + closes) - padding))
    if util::is_blank(label_) {
        return (nil, parser::NO_CHILDREN)
    }
    let item = ast::new_footnote(label_)
    pos = (next + 1) - padding
    if pos >= line.length() {
        reader.advance(pos)
        return (item, parser::NO_CHILDREN)
    }
    reader.advance_and_set_padding(pos, padding)
    return (item, parser::HAS_CHILDREN)
}

export function (b: &FootnoteBlockParser).continue(node: gast::Node, reader: text::Reader, pc: parser::Context) -> parser::State {
    let (line, _) = reader.peek_line()
    if util::is_blank(line) {
        return parser::CONTINUE | parser::HAS_CHILDREN
    }
    let (childpos, padding) = util::indent_position(line, reader.line_offset(), 4)
    if childpos < 0 {
        return parser::CLOSE
    }
    reader.advance_and_set_padding(childpos, padding)
    return parser::CONTINUE | parser::HAS_CHILDREN
}

export function (b: &FootnoteBlockParser).close(node: gast::Node, reader: text::Reader, pc: parser::Context) {
    let mutable list: &ast::FootnoteList = nil
    {
        let tlist = pc.get(footnote_list_key)
        if tlist != nil {
            list = assert_as<&ast::FootnoteList>(tlist)
        } else {
            list = ast::new_footnote_list()
            pc.set(footnote_list_key, list)
            node.parent().insert_before(node.parent(), node, list)
        }
    }
    node.parent().remove_child(node.parent(), node)
    list.append_child(list, node)
}

export function (b: &FootnoteBlockParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &FootnoteBlockParser).can_accept_indented_line() -> boolean {
    return false
}

struct FootnoteParser {
}

let default_footnote_parser = &FootnoteParser {}

// NewFootnoteParser returns a new parser.InlineParser that can parse
// footnote links of the Markdown(PHP Markdown Extra) text.
export function new_footnote_parser() -> parser::InlineParser {
    return default_footnote_parser
}

export function (s: &FootnoteParser).trigger() -> [byte] {
    return ([byte]) { '!', '[' }
}

export function (s: &FootnoteParser).parse(parent: gast::Node, block: text::Reader, pc: parser::Context) -> gast::Node {
    let (line, segment) = block.peek_line()
    let mutable pos = 1
    if (line.length() > 0) and (line[0] == '!') {
        pos += 1
    }
    if (pos >= line.length()) or (line[pos] != '^') {
        return nil
    }
    pos += 1
    if pos >= line.length() {
        return nil
    }
    let open = pos
    let closure = util::find_closure(line[pos..], '[', ']', false, false)
    if closure < 0 {
        return nil
    }
    let closes = pos + closure
    let value = block.value(text::new_segment(segment.start + open, segment.start + closes))
    block.advance(closes + 1)
    let mutable list: &ast::FootnoteList = nil
    {
        let tlist = pc.get(footnote_list_key)
        if tlist != nil {
            list = assert_as<&ast::FootnoteList>(tlist)
        }
    }
    if list == nil {
        return nil
    }
    let mutable index = 0
    {
        let mutable def = list.first_child()
        while def != nil {
            let mutable d = assert_as<&ast::Footnote>(def)
            if bytes::equal(d.ref, value) {
                if d.index < 0 {
                    list.count += 1
                    d.index = list.count
                }
                index = d.index
                break
            }
            def = def.next_sibling()
        }
    }
    if index == 0 {
        return nil
    }
    let fnlink = ast::new_footnote_link(index)
    let mutable fnlist: [&ast::FootnoteLink] = nil
    {
        let tmp = pc.get(footnote_link_list_key)
        if tmp != nil {
            fnlist = assert_as<[&ast::FootnoteLink]>(tmp)
        } else {
            fnlist = ([&ast::FootnoteLink])::with_length(0)
            pc.set(footnote_link_list_key, fnlist)
        }
    }
    pc.set(footnote_link_list_key, fnlist.appending(fnlink))
    if line[0] == '!' {
        parent.append_child(parent, gast::new_text_segment(text::new_segment(segment.start, segment.start + 1)))
    }
    return fnlink
}

struct FootnoteASTTransformer {
}

let default_footnote_ast_transformer = &FootnoteASTTransformer {}

// NewFootnoteASTTransformer returns a new parser.ASTTransformer that
// insert a footnote list to the last of the document.
export function new_footnote_ast_transformer() -> parser::ASTTransformer {
    return default_footnote_ast_transformer
}

export function (a: &FootnoteASTTransformer).transform(node: &gast::Document, reader: text::Reader, pc: parser::Context) {
    let mutable list: &ast::FootnoteList = nil
    let mutable fnlist: [&ast::FootnoteLink] = nil
    {
        let tmp = pc.get(footnote_list_key)
        if tmp != nil {
            list = assert_as<&ast::FootnoteList>(tmp)
        }
    }
    {
        let tmp_1 = pc.get(footnote_link_list_key)
        if tmp_1 != nil {
            fnlist = assert_as<[&ast::FootnoteLink]>(tmp_1)
        }
    }
    pc.set(footnote_list_key, nil)
    pc.set(footnote_link_list_key, nil)
    if list == nil {
        return
    }
    let mutable counter = ({integer: integer})::new()
    if fnlist != nil {
        for fnlink in fnlist {
            if fnlink.index >= 0 {
                counter[fnlink.index] += 1
            }
        }
        let mutable ref_counter = ({integer: integer})::new()
        for fnlink_1 in fnlist {
            fnlink_1.ref_count = counter[fnlink_1.index]
            {
                let (_, ok) = ref_counter[fnlink_1.index]
                if not ok {
                    ref_counter[fnlink_1.index] = 0
                }
            }
            fnlink_1.ref_index = ref_counter[fnlink_1.index]
            ref_counter[fnlink_1.index] += 1
        }
    }
    {
        let mutable footnote_1 = list.first_child()
        while footnote_1 != nil {
            let mutable container: gast::Node = footnote_1
            let next = footnote_1.next_sibling()
            {
                let fc = container.last_child()
                if (fc != nil) and gast::is_paragraph(fc) {
                    container = fc
                }
            }
            let fn = assert_as<&ast::Footnote>(footnote_1)
            let index = fn.index
            if index < 0 {
                list.remove_child(list, footnote_1)
            } else {
                let ref_count = counter[index]
                let mutable back_link = ast::new_footnote_backlink(index)
                back_link.ref_count = ref_count
                back_link.ref_index = 0
                container.append_child(container, back_link)
                if ref_count > 1 {
                    {
                        let mutable i = 1
                        while i < ref_count {
                            let mutable back_link_1 = ast::new_footnote_backlink(index)
                            back_link_1.ref_count = ref_count
                            back_link_1.ref_index = i
                            container.append_child(container, back_link_1)
                            i += 1
                        }
                    }
                }
            }
            footnote_1 = next
        }
    }
    list.sort_children(function(n1: gast::Node, n2: gast::Node) -> integer {
        if assert_as<&ast::Footnote>(n1).index < assert_as<&ast::Footnote>(n2).index {
            return -1
        }
        return 1
    })
    if list.count <= 0 {
        list.parent().remove_child(list.parent(), list)
        return
    }
    node.append_child(node, list)
}

// FootnoteConfig holds configuration values for the footnote extension.
//
// Link* and Backlink* configurations have some variables:
// Occurrances of “^^” in the string will be replaced by the
// corresponding footnote number in the HTML output.
// Occurrances of “%%” will be replaced by a number for the
// reference (footnotes can have multiple references).
export struct FootnoteConfig {
    export html::Config,
    export id_prefix: [byte] `json:"IDPrefix" xml:"IDPrefix,xdefault"`,
    export id_prefix_function: (gast::Node) -> [byte] `json:"IDPrefixFunction" xml:"IDPrefixFunction,xdefault"`,
    export link_title: [byte] `json:"LinkTitle" xml:"LinkTitle,xdefault"`,
    export backlink_title: [byte] `json:"BacklinkTitle" xml:"BacklinkTitle,xdefault"`,
    export link_class: [byte] `json:"LinkClass" xml:"LinkClass,xdefault"`,
    export backlink_class: [byte] `json:"BacklinkClass" xml:"BacklinkClass,xdefault"`,
    export backlink_html: [byte] `json:"BacklinkHTML" xml:"BacklinkHTML,xdefault"`,
}

// FootnoteOption interface is a functional option interface for the extension.
export interface FootnoteOption extends renderer::Option {
    function set_footnote_option(&FootnoteConfig)
}

// NewFootnoteConfig returns a new Config with defaults.
export function new_footnote_config() -> FootnoteConfig {
    return FootnoteConfig { Config: html::new_config(), link_title: ("" as [byte]), backlink_title: ("" as [byte]), link_class: ("footnote-ref" as [byte]), backlink_class: ("footnote-backref" as [byte]), backlink_html: ("&#x21a9;&#xfe0e;" as [byte]) }
}

// SetOption implements renderer.SetOptioner.
export function (mutable c: &FootnoteConfig).set_option(name: renderer::OptionName, value: any) {
    when name is {
        OPT_FOOTNOTE_ID_PREFIX_FUNCTION => {
            c.id_prefix_function = assert_as<(gast::Node) -> [byte]>(value)
        }
        OPT_FOOTNOTE_ID_PREFIX => {
            c.id_prefix = assert_as<[byte]>(value)
        }
        OPT_FOOTNOTE_LINK_TITLE => {
            c.link_title = assert_as<[byte]>(value)
        }
        OPT_FOOTNOTE_BACKLINK_TITLE => {
            c.backlink_title = assert_as<[byte]>(value)
        }
        OPT_FOOTNOTE_LINK_CLASS => {
            c.link_class = assert_as<[byte]>(value)
        }
        OPT_FOOTNOTE_BACKLINK_CLASS => {
            c.backlink_class = assert_as<[byte]>(value)
        }
        OPT_FOOTNOTE_BACKLINK_HTML => {
            c.backlink_html = assert_as<[byte]>(value)
        }
        _ => {
            c.Config.set_option(name, value)
        }
    }
}

struct WithFootnoteHTMLOptions {
    value: [html::Option],
}

export function (o: &WithFootnoteHTMLOptions).set_config(c: &renderer::Config) {
    if o.value != nil {
        for v in o.value {
            assert_as<renderer::Option>(v).set_config(c)
        }
    }
}

export function (o: &WithFootnoteHTMLOptions).set_footnote_option(c: &FootnoteConfig) {
    if o.value != nil {
        for v in o.value {
            v.set_html_option(&c.Config)
        }
    }
}

// WithFootnoteHTMLOptions is functional option that wraps goldmark HTMLRenderer options.
export function with_footnote_html_options(opts: [html::Option]...) -> FootnoteOption {
    return &WithFootnoteHTMLOptions { value: opts }
}

const OPT_FOOTNOTE_ID_PREFIX: renderer::OptionName = "FootnoteIDPrefix"

struct WithFootnoteIDPrefix {
    value: [byte],
}

export function (o: &WithFootnoteIDPrefix).set_config(mutable c: &renderer::Config) {
    c.options[OPT_FOOTNOTE_ID_PREFIX] = o.value
}

export function (o: &WithFootnoteIDPrefix).set_footnote_option(mutable c: &FootnoteConfig) {
    c.id_prefix = o.value
}

// WithFootnoteIDPrefix is a functional option that is a prefix for the id attributes generated by footnotes.
export function with_footnote_id_prefix(a: [byte]) -> FootnoteOption {
    return &WithFootnoteIDPrefix { value: a }
}

const OPT_FOOTNOTE_ID_PREFIX_FUNCTION: renderer::OptionName = "FootnoteIDPrefixFunction"

struct WithFootnoteIDPrefixFunction {
    value: (gast::Node) -> [byte],
}

export function (o: &WithFootnoteIDPrefixFunction).set_config(mutable c: &renderer::Config) {
    c.options[OPT_FOOTNOTE_ID_PREFIX_FUNCTION] = o.value
}

export function (o: &WithFootnoteIDPrefixFunction).set_footnote_option(mutable c: &FootnoteConfig) {
    c.id_prefix_function = o.value
}

// WithFootnoteIDPrefixFunction is a functional option that is a prefix for the id attributes generated by footnotes.
export function with_footnote_id_prefix_function(a: (gast::Node) -> [byte]) -> FootnoteOption {
    return &WithFootnoteIDPrefixFunction { value: a }
}

const OPT_FOOTNOTE_LINK_TITLE: renderer::OptionName = "FootnoteLinkTitle"

struct WithFootnoteLinkTitle {
    value: [byte],
}

export function (o: &WithFootnoteLinkTitle).set_config(mutable c: &renderer::Config) {
    c.options[OPT_FOOTNOTE_LINK_TITLE] = o.value
}

export function (o: &WithFootnoteLinkTitle).set_footnote_option(mutable c: &FootnoteConfig) {
    c.link_title = o.value
}

// WithFootnoteLinkTitle is a functional option that is an optional title attribute for footnote links.
export function with_footnote_link_title(a: [byte]) -> FootnoteOption {
    return &WithFootnoteLinkTitle { value: a }
}

const OPT_FOOTNOTE_BACKLINK_TITLE: renderer::OptionName = "FootnoteBacklinkTitle"

struct WithFootnoteBacklinkTitle {
    value: [byte],
}

export function (o: &WithFootnoteBacklinkTitle).set_config(mutable c: &renderer::Config) {
    c.options[OPT_FOOTNOTE_BACKLINK_TITLE] = o.value
}

export function (o: &WithFootnoteBacklinkTitle).set_footnote_option(mutable c: &FootnoteConfig) {
    c.backlink_title = o.value
}

// WithFootnoteBacklinkTitle is a functional option that is an optional title attribute for footnote backlinks.
export function with_footnote_backlink_title(a: [byte]) -> FootnoteOption {
    return &WithFootnoteBacklinkTitle { value: a }
}

const OPT_FOOTNOTE_LINK_CLASS: renderer::OptionName = "FootnoteLinkClass"

struct WithFootnoteLinkClass {
    value: [byte],
}

export function (o: &WithFootnoteLinkClass).set_config(mutable c: &renderer::Config) {
    c.options[OPT_FOOTNOTE_LINK_CLASS] = o.value
}

export function (o: &WithFootnoteLinkClass).set_footnote_option(mutable c: &FootnoteConfig) {
    c.link_class = o.value
}

// WithFootnoteLinkClass is a functional option that is a class for footnote links.
export function with_footnote_link_class(a: [byte]) -> FootnoteOption {
    return &WithFootnoteLinkClass { value: a }
}

const OPT_FOOTNOTE_BACKLINK_CLASS: renderer::OptionName = "FootnoteBacklinkClass"

struct WithFootnoteBacklinkClass {
    value: [byte],
}

export function (o: &WithFootnoteBacklinkClass).set_config(mutable c: &renderer::Config) {
    c.options[OPT_FOOTNOTE_BACKLINK_CLASS] = o.value
}

export function (o: &WithFootnoteBacklinkClass).set_footnote_option(mutable c: &FootnoteConfig) {
    c.backlink_class = o.value
}

// WithFootnoteBacklinkClass is a functional option that is a class for footnote backlinks.
export function with_footnote_backlink_class(a: [byte]) -> FootnoteOption {
    return &WithFootnoteBacklinkClass { value: a }
}

const OPT_FOOTNOTE_BACKLINK_HTML: renderer::OptionName = "FootnoteBacklinkHTML"

struct WithFootnoteBacklinkHTML {
    value: [byte],
}

export function (o: &WithFootnoteBacklinkHTML).set_config(mutable c: &renderer::Config) {
    c.options[OPT_FOOTNOTE_BACKLINK_HTML] = o.value
}

export function (o: &WithFootnoteBacklinkHTML).set_footnote_option(mutable c: &FootnoteConfig) {
    c.backlink_html = o.value
}

// WithFootnoteBacklinkHTML is an HTML content for footnote backlinks.
export function with_footnote_backlink_html(a: [byte]) -> FootnoteOption {
    return &WithFootnoteBacklinkHTML { value: a }
}

// FootnoteHTMLRenderer is a renderer.NodeRenderer implementation that
// renders FootnoteLink nodes.
export struct FootnoteHTMLRenderer {
    export FootnoteConfig,
}

// NewFootnoteHTMLRenderer returns a new FootnoteHTMLRenderer.
export function new_footnote_html_renderer(opts: [FootnoteOption]...) -> renderer::NodeRenderer {
    let r = &FootnoteHTMLRenderer { FootnoteConfig: new_footnote_config() }
    for opt in opts {
        opt.set_footnote_option(&r.FootnoteConfig)
    }
    return r
}

// RegisterFuncs implements renderer.NodeRenderer.RegisterFuncs.
export function (r: &FootnoteHTMLRenderer).register_funcs(reg: renderer::NodeRendererFuncRegisterer) {
    reg.register(ast::kind_footnote_link, r.render_footnote_link)
    reg.register(ast::kind_footnote_backlink, r.render_footnote_backlink)
    reg.register(ast::kind_footnote, r.render_footnote)
    reg.register(ast::kind_footnote_list, r.render_footnote_list)
}

function (r: &FootnoteHTMLRenderer).render_footnote_link(w: util::BufWriter, source: [byte], node: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        let n = assert_as<&ast::FootnoteLink>(node)
        let is_ = strconv::itoa(n.index)
        (_, _) = w.write_string("<sup id=\"")
        (_, _) = w.write(r.id_prefix(node))
        (_, _) = w.write_string("fnref")
        if n.ref_index > 0 {
            (_, _) = w.write_string(fmt::sprintf("%v", n.ref_index))
        }
        _ = w.write_byte(':')
        (_, _) = w.write_string(is_)
        (_, _) = w.write_string("\"><a href=\"#")
        (_, _) = w.write(r.id_prefix(node))
        (_, _) = w.write_string("fn:")
        (_, _) = w.write_string(is_)
        (_, _) = w.write_string("\" class=\"")
        (_, _) = w.write(apply_footnote_template(r.FootnoteConfig.link_class, n.index, n.ref_count))
        if r.FootnoteConfig.link_title.length() > 0 {
            (_, _) = w.write_string("\" title=\"")
            (_, _) = w.write(util::escape_html(apply_footnote_template(r.FootnoteConfig.link_title, n.index, n.ref_count)))
        }
        (_, _) = w.write_string("\" role=\"doc-noteref\">")
        (_, _) = w.write_string(is_)
        (_, _) = w.write_string("</a></sup>")
    }
    return (gast::WALK_CONTINUE, nil)
}

function (r: &FootnoteHTMLRenderer).render_footnote_backlink(w: util::BufWriter, source: [byte], node: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        let n = assert_as<&ast::FootnoteBacklink>(node)
        let is_ = strconv::itoa(n.index)
        (_, _) = w.write_string("&#160;<a href=\"#")
        (_, _) = w.write(r.id_prefix(node))
        (_, _) = w.write_string("fnref")
        if n.ref_index > 0 {
            (_, _) = w.write_string(fmt::sprintf("%v", n.ref_index))
        }
        _ = w.write_byte(':')
        (_, _) = w.write_string(is_)
        (_, _) = w.write_string("\" class=\"")
        (_, _) = w.write(apply_footnote_template(r.FootnoteConfig.backlink_class, n.index, n.ref_count))
        if r.FootnoteConfig.backlink_title.length() > 0 {
            (_, _) = w.write_string("\" title=\"")
            (_, _) = w.write(util::escape_html(apply_footnote_template(r.FootnoteConfig.backlink_title, n.index, n.ref_count)))
        }
        (_, _) = w.write_string("\" role=\"doc-backlink\">")
        (_, _) = w.write(apply_footnote_template(r.FootnoteConfig.backlink_html, n.index, n.ref_count))
        (_, _) = w.write_string("</a>")
    }
    return (gast::WALK_CONTINUE, nil)
}

function (r: &FootnoteHTMLRenderer).render_footnote(w: util::BufWriter, source: [byte], node: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    let n = assert_as<&ast::Footnote>(node)
    let is_ = strconv::itoa(n.index)
    if entering {
        (_, _) = w.write_string("<li id=\"")
        (_, _) = w.write(r.id_prefix(node))
        (_, _) = w.write_string("fn:")
        (_, _) = w.write_string(is_)
        (_, _) = w.write_string("\"")
        if node.attributes() != nil {
            html::render_attributes(w, node, html::list_item_attribute_filter)
        }
        (_, _) = w.write_string(">\n")
    } else {
        (_, _) = w.write_string("</li>\n")
    }
    return (gast::WALK_CONTINUE, nil)
}

function (r: &FootnoteHTMLRenderer).render_footnote_list(w: util::BufWriter, source: [byte], node: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        (_, _) = w.write_string("<div class=\"footnotes\" role=\"doc-endnotes\"")
        if node.attributes() != nil {
            html::render_attributes(w, node, html::global_attribute_filter)
        }
        _ = w.write_byte('>')
        if r.Config.xhtml {
            (_, _) = w.write_string("\n<hr />\n")
        } else {
            (_, _) = w.write_string("\n<hr>\n")
        }
        (_, _) = w.write_string("<ol>\n")
    } else {
        (_, _) = w.write_string("</ol>\n")
        (_, _) = w.write_string("</div>\n")
    }
    return (gast::WALK_CONTINUE, nil)
}

function (r: &FootnoteHTMLRenderer).id_prefix(node: gast::Node) -> [byte] {
    if r.FootnoteConfig.id_prefix != nil {
        return r.FootnoteConfig.id_prefix
    }
    if r.FootnoteConfig.id_prefix_function != nil {
        return r.FootnoteConfig.id_prefix_function(node)
    }
    return ("" as [byte])
}

function apply_footnote_template(b: [byte], index: integer, ref_count: integer) -> [byte] {
    let mutable fast = true
    for (i, c) in b {
        if i != 0 {
            if (b[i - 1] == '^') and (c == '^') {
                fast = false
                break
            }
            if (b[i - 1] == '%') and (c == '%') {
                fast = false
                break
            }
        }
    }
    if fast {
        return b
    }
    let is_ = (strconv::itoa(index) as [byte])
    let rs = (strconv::itoa(ref_count) as [byte])
    let ret = bytes::replace(b, ("^^" as [byte]), is_, -1)
    return bytes::replace(ret, ("%%" as [byte]), rs, -1)
}

struct Footnote {
    options: [FootnoteOption],
}

// Footnote is an extension that allow you to use PHP Markdown Extra Footnotes.
export let footnote = &Footnote { options: ([FootnoteOption])::with_length(0) }

// NewFootnote returns a new extension with given options.
export function new_footnote(opts: [FootnoteOption]...) -> goldmark::Extender {
    return &Footnote { options: opts }
}

export function (e: &Footnote).extend(m: goldmark::Markdown) {
    m.parser().add_options(parser::with_block_parsers(util::prioritized(new_footnote_block_parser(), 999)), parser::with_inline_parsers(util::prioritized(new_footnote_parser(), 101)), parser::with_ast_transformers(util::prioritized(new_footnote_ast_transformer(), 999)))
    m.renderer().add_options(renderer::with_node_renderers(util::prioritized(new_footnote_html_renderer(e.options...), 500)))
}
