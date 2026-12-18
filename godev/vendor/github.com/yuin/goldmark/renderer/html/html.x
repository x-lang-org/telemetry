module html

import bytes
import fmt
import strconv
import unicode.utf8
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/renderer"
import "github.com/yuin/goldmark/util"

// A Config struct has configurations for the HTML based renderers.
export struct Config {
    export writer: Writer `json:"Writer" xml:"Writer,xdefault"`,
    export hard_wraps: boolean `json:"HardWraps" xml:"HardWraps,xdefault"`,
    export east_asian_line_breaks: boolean `json:"EastAsianLineBreaks" xml:"EastAsianLineBreaks,xdefault"`,
    export xhtml: boolean `json:"XHTML" xml:"XHTML,xdefault"`,
    export unsafe: boolean `json:"Unsafe" xml:"Unsafe,xdefault"`,
}

// NewConfig returns a new Config with defaults.
export function new_config() -> Config {
    return Config { writer: default_writer, hard_wraps: false, east_asian_line_breaks: false, xhtml: false, unsafe: false }
}

// SetOption implements renderer.NodeRenderer.SetOption.
export function (mutable c: &Config).set_option(name: renderer::OptionName, value: any) {
    when name is {
        OPT_HARD_WRAPS => {
            c.hard_wraps = assert_as<boolean>(value)
        }
        OPT_EAST_ASIAN_LINE_BREAKS => {
            c.east_asian_line_breaks = assert_as<boolean>(value)
        }
        OPT_XHTML => {
            c.xhtml = assert_as<boolean>(value)
        }
        OPT_UNSAFE => {
            c.unsafe = assert_as<boolean>(value)
        }
        OPT_TEXT_WRITER => {
            c.writer = assert_as<Writer>(value)
        }
    }
}

// An Option interface sets options for HTML based renderers.
export interface Option {
    function set_html_option(&Config)
}

// TextWriter is an option name used in WithWriter.
const OPT_TEXT_WRITER: renderer::OptionName = "Writer"

struct WithWriter {
    value: Writer,
}

export function (o: &WithWriter).set_config(mutable c: &renderer::Config) {
    c.options[OPT_TEXT_WRITER] = o.value
}

export function (o: &WithWriter).set_html_option(mutable c: &Config) {
    c.writer = o.value
}

// WithWriter is a functional option that allow you to set the given writer to
// the renderer.
export function with_writer(writer: Writer) -> interface { renderer::Option; Option } {
    return &WithWriter { value: writer }
}

// HardWraps is an option name used in WithHardWraps.
const OPT_HARD_WRAPS: renderer::OptionName = "HardWraps"

struct WithHardWraps {
}

export function (o: &WithHardWraps).set_config(mutable c: &renderer::Config) {
    c.options[OPT_HARD_WRAPS] = true
}

export function (o: &WithHardWraps).set_html_option(mutable c: &Config) {
    c.hard_wraps = true
}

// WithHardWraps is a functional option that indicates whether softline breaks
// should be rendered as '<br>'.
export function with_hard_wraps() -> interface { renderer::Option; Option } {
    return &WithHardWraps {}
}

// EastAsianLineBreaks is an option name used in WithEastAsianLineBreaks.
const OPT_EAST_ASIAN_LINE_BREAKS: renderer::OptionName = "EastAsianLineBreaks"

struct WithEastAsianLineBreaks {
}

export function (o: &WithEastAsianLineBreaks).set_config(mutable c: &renderer::Config) {
    c.options[OPT_EAST_ASIAN_LINE_BREAKS] = true
}

export function (o: &WithEastAsianLineBreaks).set_html_option(mutable c: &Config) {
    c.east_asian_line_breaks = true
}

// WithEastAsianLineBreaks is a functional option that indicates whether softline breaks
// between east asian wide characters should be ignored.
export function with_east_asian_line_breaks() -> interface { renderer::Option; Option } {
    return &WithEastAsianLineBreaks {}
}

// XHTML is an option name used in WithXHTML.
const OPT_XHTML: renderer::OptionName = "XHTML"

struct WithXHTML {
}

export function (o: &WithXHTML).set_config(mutable c: &renderer::Config) {
    c.options[OPT_XHTML] = true
}

export function (o: &WithXHTML).set_html_option(mutable c: &Config) {
    c.xhtml = true
}

// WithXHTML is a functional option indicates that nodes should be rendered in
// xhtml instead of HTML5.
export function with_xhtml() -> interface { Option; renderer::Option } {
    return &WithXHTML {}
}

// Unsafe is an option name used in WithUnsafe.
const OPT_UNSAFE: renderer::OptionName = "Unsafe"

struct WithUnsafe {
}

export function (o: &WithUnsafe).set_config(mutable c: &renderer::Config) {
    c.options[OPT_UNSAFE] = true
}

export function (o: &WithUnsafe).set_html_option(mutable c: &Config) {
    c.unsafe = true
}

// WithUnsafe is a functional option that renders dangerous contents
// (raw htmls and potentially dangerous links) as it is.
export function with_unsafe() -> interface { renderer::Option; Option } {
    return &WithUnsafe {}
}

// A Renderer struct is an implementation of renderer.NodeRenderer that renders
// nodes as (X)HTML.
export struct Renderer {
    export Config,
}

// NewRenderer returns a new Renderer with given options.
export function new_renderer(opts: [Option]...) -> renderer::NodeRenderer {
    let r = &Renderer { Config: new_config() }
    for opt in opts {
        opt.set_html_option(&r.Config)
    }
    return r
}

// RegisterFuncs implements NodeRenderer.RegisterFuncs .
export function (r: &Renderer).register_funcs(reg: renderer::NodeRendererFuncRegisterer) {
    reg.register(ast::kind_document, r.render_document)
    reg.register(ast::kind_heading, r.render_heading)
    reg.register(ast::kind_blockquote, r.render_blockquote)
    reg.register(ast::kind_code_block, r.render_code_block)
    reg.register(ast::kind_fenced_code_block, r.render_fenced_code_block)
    reg.register(ast::kind_html_block, r.render_html_block)
    reg.register(ast::kind_list, r.render_list)
    reg.register(ast::kind_list_item, r.render_list_item)
    reg.register(ast::kind_paragraph, r.render_paragraph)
    reg.register(ast::kind_text_block, r.render_text_block)
    reg.register(ast::kind_thematic_break, r.render_thematic_break)
    reg.register(ast::kind_auto_link, r.render_auto_link)
    reg.register(ast::kind_code_span, r.render_code_span)
    reg.register(ast::kind_emphasis, r.render_emphasis)
    reg.register(ast::kind_image, r.render_image)
    reg.register(ast::kind_link, r.render_link)
    reg.register(ast::kind_raw_html, r.render_raw_html)
    reg.register(ast::kind_text, r.render_text)
    reg.register(ast::kind_string, r.render_string)
}

function (r: &Renderer).write_lines(w: util::BufWriter, source: [byte], n: ast::Node) {
    let l = n.lines().len()
    {
        let mutable i = 0
        while i < l {
            let line = n.lines().at(i)
            r.writer.raw_write(w, line.value(source))
            i += 1
        }
    }
}

// GlobalAttributeFilter defines attribute names which any elements can have.
export let global_attribute_filter = util::new_bytes_filter(("accesskey" as [byte]), ("autocapitalize" as [byte]), ("autofocus" as [byte]), ("class" as [byte]), ("contenteditable" as [byte]), ("dir" as [byte]), ("draggable" as [byte]), ("enterkeyhint" as [byte]), ("hidden" as [byte]), ("id" as [byte]), ("inert" as [byte]), ("inputmode" as [byte]), ("is" as [byte]), ("itemid" as [byte]), ("itemprop" as [byte]), ("itemref" as [byte]), ("itemscope" as [byte]), ("itemtype" as [byte]), ("lang" as [byte]), ("part" as [byte]), ("role" as [byte]), ("slot" as [byte]), ("spellcheck" as [byte]), ("style" as [byte]), ("tabindex" as [byte]), ("title" as [byte]), ("translate" as [byte]))

function (r: &Renderer).render_document(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    return (ast::WALK_CONTINUE, nil)
}

// HeadingAttributeFilter defines attribute names which heading elements can have
export let heading_attribute_filter = global_attribute_filter

function (r: &Renderer).render_heading(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    let n = assert_as<&ast::Heading>(node)
    if entering {
        (_, _) = w.write_string("<h")
        _ = w.write_byte("0123456"[n.level])
        if n.attributes() != nil {
            render_attributes(w, node, heading_attribute_filter)
        }
        _ = w.write_byte('>')
    } else {
        (_, _) = w.write_string("</h")
        _ = w.write_byte("0123456"[n.level])
        (_, _) = w.write_string(">\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

// BlockquoteAttributeFilter defines attribute names which blockquote elements can have
export let blockquote_attribute_filter = global_attribute_filter.extend(("cite" as [byte]))

function (r: &Renderer).render_blockquote(w: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if entering {
        if n.attributes() != nil {
            (_, _) = w.write_string("<blockquote")
            render_attributes(w, n, blockquote_attribute_filter)
            _ = w.write_byte('>')
        } else {
            (_, _) = w.write_string("<blockquote>\n")
        }
    } else {
        (_, _) = w.write_string("</blockquote>\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

function (r: &Renderer).render_code_block(w: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if entering {
        (_, _) = w.write_string("<pre><code>")
        r.write_lines(w, source, n)
    } else {
        (_, _) = w.write_string("</code></pre>\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

function (r: &Renderer).render_fenced_code_block(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    let n = assert_as<&ast::FencedCodeBlock>(node)
    if entering {
        (_, _) = w.write_string("<pre><code")
        let language = n.language(source)
        if language != nil {
            (_, _) = w.write_string(" class=\"language-")
            r.writer.write(w, language)
            (_, _) = w.write_string("\"")
        }
        _ = w.write_byte('>')
        r.write_lines(w, source, n)
    } else {
        (_, _) = w.write_string("</code></pre>\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

function (r: &Renderer).render_html_block(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    let n = assert_as<&ast::HTMLBlock>(node)
    if entering {
        if r.unsafe {
            let l = n.lines().len()
            {
                let mutable i = 0
                while i < l {
                    let line = n.lines().at(i)
                    r.writer.secure_write(w, line.value(source))
                    i += 1
                }
            }
        } else {
            (_, _) = w.write_string("<!-- raw HTML omitted -->\n")
        }
    } else {
        if n.has_closure() {
            if r.unsafe {
                let closure = n.closure_line
                r.writer.secure_write(w, closure.value(source))
            } else {
                (_, _) = w.write_string("<!-- raw HTML omitted -->\n")
            }
        }
    }
    return (ast::WALK_CONTINUE, nil)
}

// ListAttributeFilter defines attribute names which list elements can have.
export let list_attribute_filter = global_attribute_filter.extend(("start" as [byte]), ("reversed" as [byte]), ("type" as [byte]))

function (r: &Renderer).render_list(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    let n = assert_as<&ast::List>(node)
    let mutable tag = "ul"
    if n.is_ordered() {
        tag = "ol"
    }
    if entering {
        _ = w.write_byte('<')
        (_, _) = w.write_string(tag)
        if n.is_ordered() and (n.start != 1) {
            fmt::fprintf(w, " start=\"%d\"", n.start)
        }
        if n.attributes() != nil {
            render_attributes(w, n, list_attribute_filter)
        }
        (_, _) = w.write_string(">\n")
    } else {
        (_, _) = w.write_string("</")
        (_, _) = w.write_string(tag)
        (_, _) = w.write_string(">\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

// ListItemAttributeFilter defines attribute names which list item elements can have.
export let list_item_attribute_filter = global_attribute_filter.extend(("value" as [byte]))

function (r: &Renderer).render_list_item(w: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if entering {
        if n.attributes() != nil {
            (_, _) = w.write_string("<li")
            render_attributes(w, n, list_item_attribute_filter)
            _ = w.write_byte('>')
        } else {
            (_, _) = w.write_string("<li>")
        }
        let fc = n.first_child()
        if fc != nil {
            {
                let (_, ok) = try_as<&ast::TextBlock>(fc)
                if not ok {
                    _ = w.write_byte('\n')
                }
            }
        }
    } else {
        (_, _) = w.write_string("</li>\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

// ParagraphAttributeFilter defines attribute names which paragraph elements can have.
export let paragraph_attribute_filter = global_attribute_filter

function (r: &Renderer).render_paragraph(w: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if entering {
        if n.attributes() != nil {
            (_, _) = w.write_string("<p")
            render_attributes(w, n, paragraph_attribute_filter)
            _ = w.write_byte('>')
        } else {
            (_, _) = w.write_string("<p>")
        }
    } else {
        (_, _) = w.write_string("</p>\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

function (r: &Renderer).render_text_block(w: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if not entering {
        {
            let (_, ok) = try_as<ast::Node>(n.next_sibling())
            if ok and (n.first_child() != nil) {
                _ = w.write_byte('\n')
            }
        }
    }
    return (ast::WALK_CONTINUE, nil)
}

// ThematicAttributeFilter defines attribute names which hr elements can have.
export let thematic_attribute_filter = global_attribute_filter.extend(("align" as [byte]), ("color" as [byte]), ("noshade" as [byte]), ("size" as [byte]), ("width" as [byte]))

function (r: &Renderer).render_thematic_break(w: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if not entering {
        return (ast::WALK_CONTINUE, nil)
    }
    (_, _) = w.write_string("<hr")
    if n.attributes() != nil {
        render_attributes(w, n, thematic_attribute_filter)
    }
    if r.xhtml {
        (_, _) = w.write_string(" />\n")
    } else {
        (_, _) = w.write_string(">\n")
    }
    return (ast::WALK_CONTINUE, nil)
}

// LinkAttributeFilter defines attribute names which link elements can have.
export let link_attribute_filter = global_attribute_filter.extend(("download" as [byte]), ("hreflang" as [byte]), ("media" as [byte]), ("ping" as [byte]), ("referrerpolicy" as [byte]), ("rel" as [byte]), ("shape" as [byte]), ("target" as [byte]))

function (r: &Renderer).render_auto_link(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    let n = assert_as<&ast::AutoLink>(node)
    if not entering {
        return (ast::WALK_CONTINUE, nil)
    }
    (_, _) = w.write_string("<a href=\"")
    let url = n.url(source)
    let label_ = n.label(source)
    if (n.auto_link_type == ast::AUTO_LINK_EMAIL) and not bytes::has_prefix(bytes::to_lower(url), ("mailto:" as [byte])) {
        (_, _) = w.write_string("mailto:")
    }
    (_, _) = w.write(util::escape_html(util::url_escape(url, false)))
    if n.attributes() != nil {
        _ = w.write_byte('"')
        render_attributes(w, n, link_attribute_filter)
        _ = w.write_byte('>')
    } else {
        (_, _) = w.write_string("\">")
    }
    (_, _) = w.write(util::escape_html(label_))
    (_, _) = w.write_string("</a>")
    return (ast::WALK_CONTINUE, nil)
}

// CodeAttributeFilter defines attribute names which code elements can have.
export let code_attribute_filter = global_attribute_filter

function (r: &Renderer).render_code_span(w: util::BufWriter, source: [byte], n: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if entering {
        if n.attributes() != nil {
            (_, _) = w.write_string("<code")
            render_attributes(w, n, code_attribute_filter)
            _ = w.write_byte('>')
        } else {
            (_, _) = w.write_string("<code>")
        }
        {
            let mutable c = n.first_child()
            while c != nil {
                let segment = assert_as<&ast::Text>(c).segment
                let value = segment.value(source)
                if bytes::has_suffix(value, ("\n" as [byte])) {
                    r.writer.raw_write(w, value[..<value.length() - 1])
                    r.writer.raw_write(w, (" " as [byte]))
                } else {
                    r.writer.raw_write(w, value)
                }
                c = c.next_sibling()
            }
        }
        return (ast::WALK_SKIP_CHILDREN, nil)
    }
    (_, _) = w.write_string("</code>")
    return (ast::WALK_CONTINUE, nil)
}

// EmphasisAttributeFilter defines attribute names which emphasis elements can have.
export let emphasis_attribute_filter = global_attribute_filter

function (r: &Renderer).render_emphasis(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    let n = assert_as<&ast::Emphasis>(node)
    let mutable tag = "em"
    if n.level == 2 {
        tag = "strong"
    }
    if entering {
        _ = w.write_byte('<')
        (_, _) = w.write_string(tag)
        if n.attributes() != nil {
            render_attributes(w, n, emphasis_attribute_filter)
        }
        _ = w.write_byte('>')
    } else {
        (_, _) = w.write_string("</")
        (_, _) = w.write_string(tag)
        _ = w.write_byte('>')
    }
    return (ast::WALK_CONTINUE, nil)
}

function (r: &Renderer).render_link(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    let n = assert_as<&ast::Link>(node)
    if entering {
        (_, _) = w.write_string("<a href=\"")
        if r.unsafe or not is_dangerous_url(n.destination) {
            (_, _) = w.write(util::escape_html(util::url_escape(n.destination, true)))
        }
        _ = w.write_byte('"')
        if n.title != nil {
            (_, _) = w.write_string(" title=\"")
            r.writer.write(w, n.title)
            _ = w.write_byte('"')
        }
        if n.attributes() != nil {
            render_attributes(w, n, link_attribute_filter)
        }
        _ = w.write_byte('>')
    } else {
        (_, _) = w.write_string("</a>")
    }
    return (ast::WALK_CONTINUE, nil)
}

// ImageAttributeFilter defines attribute names which image elements can have.
export let image_attribute_filter = global_attribute_filter.extend(("align" as [byte]), ("border" as [byte]), ("crossorigin" as [byte]), ("decoding" as [byte]), ("height" as [byte]), ("importance" as [byte]), ("intrinsicsize" as [byte]), ("ismap" as [byte]), ("loading" as [byte]), ("referrerpolicy" as [byte]), ("sizes" as [byte]), ("srcset" as [byte]), ("usemap" as [byte]), ("width" as [byte]))

function (r: &Renderer).render_image(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if not entering {
        return (ast::WALK_CONTINUE, nil)
    }
    let n = assert_as<&ast::Image>(node)
    (_, _) = w.write_string("<img src=\"")
    if r.unsafe or not is_dangerous_url(n.destination) {
        (_, _) = w.write(util::escape_html(util::url_escape(n.destination, true)))
    }
    (_, _) = w.write_string("\" alt=\"")
    (_, _) = w.write(node_to_html_text(n, source))
    _ = w.write_byte('"')
    if n.title != nil {
        (_, _) = w.write_string(" title=\"")
        r.writer.write(w, n.title)
        _ = w.write_byte('"')
    }
    if n.attributes() != nil {
        render_attributes(w, n, image_attribute_filter)
    }
    if r.xhtml {
        (_, _) = w.write_string(" />")
    } else {
        (_, _) = w.write_string(">")
    }
    return (ast::WALK_SKIP_CHILDREN, nil)
}

function (r: &Renderer).render_raw_html(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if not entering {
        return (ast::WALK_SKIP_CHILDREN, nil)
    }
    if r.unsafe {
        let n = assert_as<&ast::RawHTML>(node)
        let l = n.segments.len()
        {
            let mutable i = 0
            while i < l {
                let segment = n.segments.at(i)
                (_, _) = w.write(segment.value(source))
                i += 1
            }
        }
        return (ast::WALK_SKIP_CHILDREN, nil)
    }
    (_, _) = w.write_string("<!-- raw HTML omitted -->")
    return (ast::WALK_SKIP_CHILDREN, nil)
}

function (r: &Renderer).render_text(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if not entering {
        return (ast::WALK_CONTINUE, nil)
    }
    let n = assert_as<&ast::Text>(node)
    let segment = n.segment
    if n.is_raw() {
        r.writer.raw_write(w, segment.value(source))
    } else {
        let value = segment.value(source)
        r.writer.write(w, value)
        if n.hard_line_break() or (n.soft_line_break() and r.hard_wraps) {
            if r.xhtml {
                (_, _) = w.write_string("<br />\n")
            } else {
                (_, _) = w.write_string("<br>\n")
            }
        } else if n.soft_line_break() {
            if r.east_asian_line_breaks and (value.length() != 0) {
                let sibling = node.next_sibling()
                if (sibling != nil) and (sibling.kind() == ast::kind_text) {
                    {
                        let sibling_text = assert_as<&ast::Text>(sibling).text(source)
                        if sibling_text.length() != 0 {
                            let this_last_rune = util::to_rune(value, value.length() - 1)
                            let (sibling_first_rune, _) = utf8::decode_rune(sibling_text)
                            if not (util::is_east_asian_wide_rune(this_last_rune) and util::is_east_asian_wide_rune(sibling_first_rune)) {
                                _ = w.write_byte('\n')
                            }
                        }
                    }
                }
            } else {
                _ = w.write_byte('\n')
            }
        }
    }
    return (ast::WALK_CONTINUE, nil)
}

function (r: &Renderer).render_string(w: util::BufWriter, source: [byte], node: ast::Node, entering: boolean) -> (ast::WalkStatus, Error) {
    if not entering {
        return (ast::WALK_CONTINUE, nil)
    }
    let n = assert_as<&ast::StringValue>(node)
    if n.is_code() {
        (_, _) = w.write(n.value)
    } else {
        if n.is_raw() {
            r.writer.raw_write(w, n.value)
        } else {
            r.writer.write(w, n.value)
        }
    }
    return (ast::WALK_CONTINUE, nil)
}

let data_prefix = ("data-" as [byte])

// RenderAttributes renders given node's attributes.
// You can specify attribute names to render by the filter.
// If filter is nil, RenderAttributes renders all attributes.
export function render_attributes(w: util::BufWriter, node: ast::Node, filter: util::BytesFilter) {
    for attr in node.attributes() {
        if (filter != nil) and not filter.contains(attr.name) {
            if not bytes::has_prefix(attr.name, data_prefix) {
                continue
            }
        }
        (_, _) = w.write_string(" ")
        (_, _) = w.write(attr.name)
        (_, _) = w.write_string("=\"")
        (_, _) = w.write(util::escape_html(assert_as<[byte]>(attr.value)))
        _ = w.write_byte('"')
    }
}

// A Writer interface writes textual contents to a writer.
export interface Writer {
    function write(writer: util::BufWriter, source: [byte])
    function raw_write(writer: util::BufWriter, source: [byte])
    function secure_write(writer: util::BufWriter, source: [byte])
}

let replacement_character = ("\ufffd" as [byte])

// A WriterConfig struct has configurations for the HTML based writers.
export struct WriterConfig {
    export escaped_space: boolean `json:"EscapedSpace" xml:"EscapedSpace,xdefault"`,
}

// A WriterOption interface sets options for HTML based writers.
export type WriterOption = (&WriterConfig) -> unit

// WithEscapedSpace is a WriterOption indicates that a '\' escaped half-space(0x20) should not be rendered.
export function with_escaped_space() -> WriterOption {
    return function(mutable c: &WriterConfig) {
        c.escaped_space = true
    }
}

struct DefaultWriter {
    export WriterConfig,
}

// NewWriter returns a new Writer.
export function new_writer(opts: [WriterOption]...) -> Writer {
    let w = &DefaultWriter {}
    for opt in opts {
        opt(&w.WriterConfig)
    }
    return w
}

function escape_rune(writer: util::BufWriter, r: character) {
    if r < 256 {
        let v = util::escape_html_byte((r as byte))
        if v != nil {
            (_, _) = writer.write(v)
            return
        }
    }
    (_, _) = writer.write_rune(util::to_valid_rune(r))
}

export function (d: &DefaultWriter).secure_write(writer: util::BufWriter, source: [byte]) {
    let mutable n = 0
    let l = source.length()
    {
        let mutable i = 0
        while i < l {
            if source[i] == '\u0000' {
                (_, _) = writer.write(source[i - n..<i])
                n = 0
                (_, _) = writer.write(replacement_character)
                i += 1
                continue
            }
            n += 1
            i += 1
        }
    }
    if n != 0 {
        (_, _) = writer.write(source[l - n..])
    }
}

export function (d: &DefaultWriter).raw_write(writer: util::BufWriter, source: [byte]) {
    let mutable n = 0
    let l = source.length()
    {
        let mutable i = 0
        while i < l {
            let v = util::escape_html_byte(source[i])
            if v != nil {
                (_, _) = writer.write(source[i - n..<i])
                n = 0
                (_, _) = writer.write(v)
                i += 1
                continue
            }
            n += 1
            i += 1
        }
    }
    if n != 0 {
        (_, _) = writer.write(source[l - n..])
    }
}

export function (d: &DefaultWriter).write(writer: util::BufWriter, source: [byte]) {
    let mutable escaped = false
    let mutable ok: boolean = false
    let limit = source.length()
    let mutable n = 0
    {
        let mutable i = 0
        while i < limit {
            let c = source[i]
            if escaped {
                if util::is_punct(c) {
                    d.raw_write(writer, source[n..<i - 1])
                    n = i
                    escaped = false
                    i += 1
                    continue
                }
                if d.escaped_space and (c == ' ') {
                    d.raw_write(writer, source[n..<i - 1])
                    n = i + 1
                    escaped = false
                    i += 1
                    continue
                }
            }
            if c == '\x00' {
                d.raw_write(writer, source[n..<i])
                d.raw_write(writer, replacement_character)
                n = i + 1
                escaped = false
                i += 1
                continue
            }
            if c == '&' {
                let pos = i
                let next = i + 1
                if (next < limit) and (source[next] == '#') {
                    let nnext = next + 1
                    if nnext < limit {
                        let nc = source[nnext]
                        if ((nnext < limit) and (nc == 'x')) or (nc == 'X') {
                            let start = nnext + 1
                            (i, ok) = util::read_while(source, ([integer; 2]) { start, limit }, util::is_hex_decimal)
                            if ok and (i < limit) and (source[i] == ';') and ((i - start) < 7) {
                                let (v, _) = strconv::parse_uint(util::bytes_to_read_only_string(source[start..<i]), 16, 32)
                                d.raw_write(writer, source[n..<pos])
                                n = i + 1
                                escape_rune(writer, (v as character))
                                i += 1
                                continue
                            }
                        } else if (nc >= '0') and (nc <= '9') {
                            let start_1 = nnext
                            (i, ok) = util::read_while(source, ([integer; 2]) { start_1, limit }, util::is_numeric)
                            if ok and (i < limit) and ((i - start_1) < 8) and (source[i] == ';') {
                                let (v_1, _) = strconv::parse_uint(util::bytes_to_read_only_string(source[start_1..<i]), 10, 32)
                                d.raw_write(writer, source[n..<pos])
                                n = i + 1
                                escape_rune(writer, (v_1 as character))
                                i += 1
                                continue
                            }
                        }
                    }
                } else {
                    let start_2 = next
                    (i, ok) = util::read_while(source, ([integer; 2]) { start_2, limit }, util::is_alpha_numeric)
                    if ok and (i < limit) and (source[i] == ';') {
                        let name = util::bytes_to_read_only_string(source[start_2..<i])
                        let (entity, mutable ok_1) = util::look_up_html5_entity_by_name(name)
                        if ok_1 {
                            d.raw_write(writer, source[n..<pos])
                            n = i + 1
                            d.raw_write(writer, entity.characters)
                            i += 1
                            continue
                        }
                    }
                }
                i = next - 1
            }
            if c == '\\' {
                escaped = true
                i += 1
                continue
            }
            escaped = false
            i += 1
        }
    }
    d.raw_write(writer, source[n..])
}

// DefaultWriter is a default instance of the Writer.
export let default_writer = new_writer()

let b_data_image = ("data:image/" as [byte])

let b_png = ("png;" as [byte])

let b_gif = ("gif;" as [byte])

let b_jpeg = ("jpeg;" as [byte])

let b_webp = ("webp;" as [byte])

let b_svg = ("svg+xml;" as [byte])

let b_js = ("javascript:" as [byte])

let b_vb = ("vbscript:" as [byte])

let b_file = ("file:" as [byte])

let b_data = ("data:" as [byte])

// IsDangerousURL returns true if the given url seems a potentially dangerous url,
// otherwise false.
export function is_dangerous_url(url: [byte]) -> boolean {
    if bytes::has_prefix(url, b_data_image) and (url.length() >= 11) {
        let v = url[11..]
        if bytes::has_prefix(v, b_png) or bytes::has_prefix(v, b_gif) or bytes::has_prefix(v, b_jpeg) or bytes::has_prefix(v, b_webp) or bytes::has_prefix(v, b_svg) {
            return false
        }
        return true
    }
    return bytes::has_prefix(url, b_js) or bytes::has_prefix(url, b_vb) or bytes::has_prefix(url, b_file) or bytes::has_prefix(url, b_data)
}

function node_to_html_text(n: ast::Node, source: [byte]) -> [byte] {
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable c = n.first_child()
        while c != nil {
            {
                let (s, ok) = try_as<&ast::StringValue>(c)
                if ok and s.is_code() {
                    buf.write(s.text(source))
                } else if not c.has_children() {
                    buf.write(util::escape_html(c.text(source)))
                } else {
                    buf.write(node_to_html_text(c, source))
                }
            }
            c = c.next_sibling()
        }
    }
    return buf.bytes()
}
