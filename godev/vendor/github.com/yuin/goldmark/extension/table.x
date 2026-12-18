module extension

import bytes
import fmt
import regexp
import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast" as gast
import "github.com/yuin/goldmark/extension/ast"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer"
import "github.com/yuin/goldmark/renderer/html"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let escaped_pipe_cell_list_key = parser::new_context_key()

struct EscapedPipeCell {
    export cell: &ast::TableCell `json:"Cell" xml:"Cell,xdefault"`,
    export pos: [integer] `json:"Pos" xml:"Pos,xdefault"`,
    export transformed: boolean `json:"Transformed" xml:"Transformed,xdefault"`,
}

// TableCellAlignMethod indicates how are table cells aligned in HTML format.indicates how are table cells aligned in HTML format.
export type TableCellAlignMethod = integer

// TableCellAlignDefault renders alignments by default method.
// With XHTML, alignments are rendered as an align attribute.
// With HTML5, alignments are rendered as a style attribute.
export const TABLE_CELL_ALIGN_DEFAULT: TableCellAlignMethod = 0
// TableCellAlignAttribute renders alignments as an align attribute.
export const TABLE_CELL_ALIGN_ATTRIBUTE: TableCellAlignMethod = 1
// TableCellAlignStyle renders alignments as a style attribute.
export const TABLE_CELL_ALIGN_STYLE: TableCellAlignMethod = 2
// TableCellAlignNone does not care about alignments.
// If you using classes or other styles, you can add these attributes
// in an ASTTransformer.
export const TABLE_CELL_ALIGN_NONE: TableCellAlignMethod = 3

// TableConfig struct holds options for the extension.
export struct TableConfig {
    export html::Config,
    export table_cell_align_method: TableCellAlignMethod `json:"TableCellAlignMethod" xml:"TableCellAlignMethod,xdefault"`,
}

// TableOption interface is a functional option interface for the extension.
export interface TableOption extends renderer::Option {
    function set_table_option(&TableConfig)
}

// NewTableConfig returns a new Config with defaults.
export function new_table_config() -> TableConfig {
    return TableConfig { Config: html::new_config(), table_cell_align_method: TABLE_CELL_ALIGN_DEFAULT }
}

// SetOption implements renderer.SetOptioner.
export function (mutable c: &TableConfig).set_option(name: renderer::OptionName, value: any) {
    when name is {
        OPT_TABLE_CELL_ALIGN_METHOD => {
            c.table_cell_align_method = assert_as<TableCellAlignMethod>(value)
        }
        _ => {
            c.Config.set_option(name, value)
        }
    }
}

struct WithTableHTMLOptions {
    value: [html::Option],
}

export function (o: &WithTableHTMLOptions).set_config(c: &renderer::Config) {
    if o.value != nil {
        for v in o.value {
            assert_as<renderer::Option>(v).set_config(c)
        }
    }
}

export function (o: &WithTableHTMLOptions).set_table_option(c: &TableConfig) {
    if o.value != nil {
        for v in o.value {
            v.set_html_option(&c.Config)
        }
    }
}

// WithTableHTMLOptions is functional option that wraps goldmark HTMLRenderer options.
export function with_table_html_options(opts: [html::Option]...) -> TableOption {
    return &WithTableHTMLOptions { value: opts }
}

const OPT_TABLE_CELL_ALIGN_METHOD: renderer::OptionName = "TableTableCellAlignMethod"

struct WithTableCellAlignMethod {
    value: TableCellAlignMethod,
}

export function (o: &WithTableCellAlignMethod).set_config(mutable c: &renderer::Config) {
    c.options[OPT_TABLE_CELL_ALIGN_METHOD] = o.value
}

export function (o: &WithTableCellAlignMethod).set_table_option(mutable c: &TableConfig) {
    c.table_cell_align_method = o.value
}

// WithTableCellAlignMethod is a functional option that indicates how are table cells aligned in HTML format.
export function with_table_cell_align_method(a: TableCellAlignMethod) -> TableOption {
    return &WithTableCellAlignMethod { value: a }
}

function is_table_delim(bs: [byte]) -> boolean {
    {
        let (w, _) = util::indent_width(bs, 0)
        if w > 3 {
            return false
        }
    }
    for b in bs {
        if not (util::is_space(b) or (b == '-') or (b == '|') or (b == ':')) {
            return false
        }
    }
    return true
}

let table_delim_left = regexp::must_compile("^\\s*\\:\\-+\\s*$")

let table_delim_right = regexp::must_compile("^\\s*\\-+\\:\\s*$")

let table_delim_center = regexp::must_compile("^\\s*\\:\\-+\\:\\s*$")

let table_delim_none = regexp::must_compile("^\\s*\\-+\\s*$")

struct TableParagraphTransformer {
}

let default_table_paragraph_transformer = &TableParagraphTransformer {}

// NewTableParagraphTransformer returns  a new ParagraphTransformer
// that can transform paragraphs into tables.
export function new_table_paragraph_transformer() -> parser::ParagraphTransformer {
    return default_table_paragraph_transformer
}

export function (b: &TableParagraphTransformer).transform(node: &gast::Paragraph, reader: text::Reader, pc: parser::Context) {
    let lines = node.lines()
    if lines.len() < 2 {
        return
    }
    {
        let mutable i = 1
        while i < lines.len() {
            let alignments = b.parse_delimiter(lines.at(i), reader)
            if alignments == nil {
                i += 1
                continue
            }
            let header = b.parse_row(lines.at(i - 1), alignments, true, reader, pc)
            if (header == nil) or (alignments.length() != header.child_count()) {
                return
            }
            let mutable table_1 = ast::new_table()
            table_1.alignments = alignments
            table_1.append_child(table_1, ast::new_table_header(header))
            {
                let mutable j = i + 1
                while j < lines.len() {
                    table_1.append_child(table_1, b.parse_row(lines.at(j), alignments, false, reader, pc))
                    j += 1
                }
            }
            node.lines().set_sliced(0, i - 1)
            node.parent().insert_after(node.parent(), node, table_1)
            if node.lines().len() == 0 {
                node.parent().remove_child(node.parent(), node)
            } else {
                let mutable last = node.lines().at(i - 2)
                last.stop = last.stop - 1
                node.lines().set(i - 2, last)
            }
            i += 1
        }
    }
}

function (b: &TableParagraphTransformer).parse_row(segment: text::Segment, alignments: [ast::Alignment], is_header: boolean, reader: text::Reader, pc: parser::Context) -> &ast::TableRow {
    let source = reader.source()
    let line = segment.value(source)
    let mutable pos = 0
    pos += util::trim_left_space_length(line)
    let mutable limit = line.length()
    limit -= util::trim_right_space_length(line)
    let row = ast::new_table_row(alignments)
    if (line.length() > 0) and (line[pos] == '|') {
        pos += 1
    }
    if (line.length() > 0) and (line[limit - 1] == '|') {
        limit -= 1
    }
    let mutable i = 0
    while pos < limit {
        let mutable alignment = ast::ALIGN_NONE
        if i >= alignments.length() {
            if not is_header {
                return row
            }
        } else {
            alignment = alignments[i]
        }
        let mutable escaped_cell: &EscapedPipeCell = nil
        let mutable node = ast::new_table_cell()
        node.alignment = alignment
        let mutable has_backtick = false
        let mutable closure = pos
        while closure < limit {
            if line[closure] == '`' {
                has_backtick = true
            }
            if line[closure] == '|' {
                if (closure == 0) or (line[closure - 1] != '\\') {
                    break
                } else if has_backtick {
                    if escaped_cell == nil {
                        escaped_cell = &EscapedPipeCell { cell: node, pos: ([integer])::with_length(0), transformed: false }
                        let mutable escaped_list = assert_as<[&EscapedPipeCell]>(pc.compute_if_absent(escaped_pipe_cell_list_key, function() -> any {
                            return ([&EscapedPipeCell])::with_length(0)
                        }))
                        escaped_list = escaped_list.appending(escaped_cell)
                        pc.set(escaped_pipe_cell_list_key, escaped_list)
                    }
                    escaped_cell.pos = escaped_cell.pos.appending((segment.start + closure) - 1)
                }
            }
            closure += 1
        }
        let mutable seg = text::new_segment(segment.start + pos, segment.start + closure)
        seg = seg.trim_left_space(source)
        seg = seg.trim_right_space(source)
        node.lines().append(seg)
        row.append_child(row, node)
        pos = closure + 1
        i += 1
    }
    while i < alignments.length() {
        row.append_child(row, ast::new_table_cell())
        i += 1
    }
    return row
}

function (b: &TableParagraphTransformer).parse_delimiter(segment: text::Segment, reader: text::Reader) -> [ast::Alignment] {
    let line = segment.value(reader.source())
    if not is_table_delim(line) {
        return nil
    }
    let mutable cols = bytes::split(line, ([byte]) { '|' })
    if util::is_blank(cols[0]) {
        cols = cols[1..]
    }
    if (cols.length() > 0) and util::is_blank(cols[cols.length() - 1]) {
        cols = cols[..<cols.length() - 1]
    }
    let mutable alignments: [ast::Alignment] = nil
    for col in cols {
        if table_delim_left.match(col) {
            alignments = alignments.appending(ast::ALIGN_LEFT)
        } else if table_delim_right.match(col) {
            alignments = alignments.appending(ast::ALIGN_RIGHT)
        } else if table_delim_center.match(col) {
            alignments = alignments.appending(ast::ALIGN_CENTER)
        } else if table_delim_none.match(col) {
            alignments = alignments.appending(ast::ALIGN_NONE)
        } else {
            return nil
        }
    }
    return alignments
}

struct TableASTTransformer {
}

let default_table_ast_transformer = &TableASTTransformer {}

// NewTableASTTransformer returns a parser.ASTTransformer for tables.
export function new_table_ast_transformer() -> parser::ASTTransformer {
    return default_table_ast_transformer
}

export function (a: &TableASTTransformer).transform(node: &gast::Document, reader: text::Reader, pc: parser::Context) {
    let lst = pc.get(escaped_pipe_cell_list_key)
    if lst == nil {
        return
    }
    pc.set(escaped_pipe_cell_list_key, nil)
    for v in assert_as<[&EscapedPipeCell]>(lst) {
        if v.transformed {
            continue
        }
        _ = gast::walk(v.cell, function(mutable n: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
            if not entering or (n.kind() != gast::kind_code_span) {
                return (gast::WALK_CONTINUE, nil)
            }
            {
                let mutable c = n.first_child()
                while c != nil {
                    let next = c.next_sibling()
                    if c.kind() != gast::kind_text {
                        c = next
                        continue
                    }
                    let parent = c.parent()
                    let ts = &assert_as<&gast::Text>(c).segment
                    let mutable n_1 = c
                    for v_1 in assert_as<[&EscapedPipeCell]>(lst) {
                        for pos in v_1.pos {
                            if (ts.start <= pos) and (pos < ts.stop) {
                                let segment = assert_as<&gast::Text>(n_1).segment
                                let n1 = gast::new_raw_text_segment(segment.with_stop(pos))
                                let n2 = gast::new_raw_text_segment(segment.with_start(pos + 1))
                                parent.insert_after(parent, n_1, n1)
                                parent.insert_after(parent, n1, n2)
                                parent.remove_child(parent, n_1)
                                n_1 = n2
                                v_1.transformed = true
                            }
                        }
                    }
                    c = next
                }
            }
            return (gast::WALK_CONTINUE, nil)
        })
    }
}

// TableHTMLRenderer is a renderer.NodeRenderer implementation that
// renders Table nodes.
export struct TableHTMLRenderer {
    export TableConfig,
}

// NewTableHTMLRenderer returns a new TableHTMLRenderer.
export function new_table_html_renderer(opts: [TableOption]...) -> renderer::NodeRenderer {
    let r = &TableHTMLRenderer { TableConfig: new_table_config() }
    for opt in opts {
        opt.set_table_option(&r.TableConfig)
    }
    return r
}

// RegisterFuncs implements renderer.NodeRenderer.RegisterFuncs.
export function (r: &TableHTMLRenderer).register_funcs(reg: renderer::NodeRendererFuncRegisterer) {
    reg.register(ast::kind_table, r.render_table)
    reg.register(ast::kind_table_header, r.render_table_header)
    reg.register(ast::kind_table_row, r.render_table_row)
    reg.register(ast::kind_table_cell, r.render_table_cell)
}

// TableAttributeFilter defines attribute names which table elements can have.
export let table_attribute_filter = html::global_attribute_filter.extend(("align" as [byte]), ("bgcolor" as [byte]), ("border" as [byte]), ("cellpadding" as [byte]), ("cellspacing" as [byte]), ("frame" as [byte]), ("rules" as [byte]), ("summary" as [byte]), ("width" as [byte]))

function (r: &TableHTMLRenderer).render_table(w: util::BufWriter, source: [byte], n: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        (_, _) = w.write_string("<table")
        if n.attributes() != nil {
            html::render_attributes(w, n, table_attribute_filter)
        }
        (_, _) = w.write_string(">\n")
    } else {
        (_, _) = w.write_string("</table>\n")
    }
    return (gast::WALK_CONTINUE, nil)
}

// TableHeaderAttributeFilter defines attribute names which <thead> elements can have.
export let table_header_attribute_filter = html::global_attribute_filter.extend(("align" as [byte]), ("bgcolor" as [byte]), ("char" as [byte]), ("charoff" as [byte]), ("valign" as [byte]))

function (r: &TableHTMLRenderer).render_table_header(w: util::BufWriter, source: [byte], n: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        (_, _) = w.write_string("<thead")
        if n.attributes() != nil {
            html::render_attributes(w, n, table_header_attribute_filter)
        }
        (_, _) = w.write_string(">\n")
        (_, _) = w.write_string("<tr>\n")
    } else {
        (_, _) = w.write_string("</tr>\n")
        (_, _) = w.write_string("</thead>\n")
        if n.next_sibling() != nil {
            (_, _) = w.write_string("<tbody>\n")
        }
    }
    return (gast::WALK_CONTINUE, nil)
}

// TableRowAttributeFilter defines attribute names which <tr> elements can have.
export let table_row_attribute_filter = html::global_attribute_filter.extend(("align" as [byte]), ("bgcolor" as [byte]), ("char" as [byte]), ("charoff" as [byte]), ("valign" as [byte]))

function (r: &TableHTMLRenderer).render_table_row(w: util::BufWriter, source: [byte], n: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    if entering {
        (_, _) = w.write_string("<tr")
        if n.attributes() != nil {
            html::render_attributes(w, n, table_row_attribute_filter)
        }
        (_, _) = w.write_string(">\n")
    } else {
        (_, _) = w.write_string("</tr>\n")
        if n.parent().last_child() == n {
            (_, _) = w.write_string("</tbody>\n")
        }
    }
    return (gast::WALK_CONTINUE, nil)
}

// TableThCellAttributeFilter defines attribute names which table <th> cells can have.
export let table_th_cell_attribute_filter = html::global_attribute_filter.extend(("abbr" as [byte]), ("align" as [byte]), ("axis" as [byte]), ("bgcolor" as [byte]), ("char" as [byte]), ("charoff" as [byte]), ("colspan" as [byte]), ("headers" as [byte]), ("height" as [byte]), ("rowspan" as [byte]), ("scope" as [byte]), ("valign" as [byte]), ("width" as [byte]))

// TableTdCellAttributeFilter defines attribute names which table <td> cells can have.
export let table_td_cell_attribute_filter = html::global_attribute_filter.extend(("abbr" as [byte]), ("align" as [byte]), ("axis" as [byte]), ("bgcolor" as [byte]), ("char" as [byte]), ("charoff" as [byte]), ("colspan" as [byte]), ("headers" as [byte]), ("height" as [byte]), ("rowspan" as [byte]), ("scope" as [byte]), ("valign" as [byte]), ("width" as [byte]))

function (r: &TableHTMLRenderer).render_table_cell(w: util::BufWriter, source: [byte], node: gast::Node, entering: boolean) -> (gast::WalkStatus, Error) {
    let n = assert_as<&ast::TableCell>(node)
    let mutable tag = "td"
    if n.parent().kind() == ast::kind_table_header {
        tag = "th"
    }
    if entering {
        fmt::fprintf(w, "<%s", tag)
        if n.alignment != ast::ALIGN_NONE {
            let mutable amethod = r.TableConfig.table_cell_align_method
            if amethod == TABLE_CELL_ALIGN_DEFAULT {
                if r.Config.xhtml {
                    amethod = TABLE_CELL_ALIGN_ATTRIBUTE
                } else {
                    amethod = TABLE_CELL_ALIGN_STYLE
                }
            }
            when amethod is {
                TABLE_CELL_ALIGN_ATTRIBUTE => {
                    {
                        let (_, ok) = n.attribute_string("align")
                        if not ok {
                            fmt::fprintf(w, " align=\"%s\"", n.alignment.string())
                        }
                    }
                }
                TABLE_CELL_ALIGN_STYLE => {
                    let (v, ok_1) = n.attribute_string("style")
                    let mutable cob: util::CopyOnWriteBuffer = util::CopyOnWriteBuffer {}
                    if ok_1 {
                        cob = util::new_copy_on_write_buffer(assert_as<[byte]>(v))
                        cob.append_byte(';')
                    }
                    let style = fmt::sprintf("text-align:%s", n.alignment.string())
                    cob.append_string(style)
                    n.set_attribute_string("style", cob.bytes())
                }
            }
        }
        if n.attributes() != nil {
            if tag == "td" {
                html::render_attributes(w, n, table_td_cell_attribute_filter)
            } else {
                html::render_attributes(w, n, table_th_cell_attribute_filter)
            }
        }
        _ = w.write_byte('>')
    } else {
        fmt::fprintf(w, "</%s>\n", tag)
    }
    return (gast::WALK_CONTINUE, nil)
}

struct Table {
    options: [TableOption],
}

// Table is an extension that allow you to use GFM tables .
export let table = &Table { options: ([TableOption])::with_length(0) }

// NewTable returns a new extension with given options.
export function new_table(opts: [TableOption]...) -> goldmark::Extender {
    return &Table { options: opts }
}

export function (e: &Table).extend(m: goldmark::Markdown) {
    m.parser().add_options(parser::with_paragraph_transformers(util::prioritized(new_table_paragraph_transformer(), 200)), parser::with_ast_transformers(util::prioritized(default_table_ast_transformer, 0)))
    m.renderer().add_options(renderer::with_node_renderers(util::prioritized(new_table_html_renderer(e.options...), 500)))
}
