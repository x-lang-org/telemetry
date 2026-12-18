module ast

import fmt
import "github.com/yuin/goldmark/ast" as gast
import strings

// Alignment is a text alignment of table cells.
export type Alignment = integer

// AlignLeft indicates text should be left justified.
export const ALIGN_LEFT: Alignment = 0 + 1
// AlignRight indicates text should be right justified.
export const ALIGN_RIGHT: Alignment = 1 + 1
// AlignCenter indicates text should be centered.
export const ALIGN_CENTER: Alignment = 2 + 1
// AlignNone indicates text should be aligned by default manner.
export const ALIGN_NONE: Alignment = 3 + 1

export function (a: Alignment).string() -> string {
    when a is {
        ALIGN_LEFT => {
            return "left"
        }
        ALIGN_RIGHT => {
            return "right"
        }
        ALIGN_CENTER => {
            return "center"
        }
        ALIGN_NONE => {
            return "none"
        }
    }
    return ""
}

// A Table struct represents a table of Markdown(GFM) text.
export struct Table {
    export gast::BaseBlock,
    export alignments: [Alignment] `json:"Alignments" xml:"Alignments,xdefault"`,
}

// Dump implements Node.Dump
export function (n: &Table).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, function(level_1: integer) {
        let indent = strings::repeat("    ", level_1)
        fmt::printf("%sAlignments {\n", indent)
        for (i, alignment) in n.alignments {
            let indent2 = strings::repeat("    ", level_1 + 1)
            fmt::printf("%s%s", indent2, alignment.string())
            if i != (n.alignments.length() - 1) {
                fmt::println("")
            }
        }
        fmt::printf("\n%s}\n", indent)
    })
}

// KindTable is a NodeKind of the Table node.
export let kind_table = gast::new_node_kind("Table")

// Kind implements Node.Kind.
export function (n: &Table).kind() -> gast::NodeKind {
    return kind_table
}

// NewTable returns a new Table node.
export function new_table() -> &Table {
    return &Table { alignments: ([Alignment])::with_length(0) }
}

// A TableRow struct represents a table row of Markdown(GFM) text.
export struct TableRow {
    export gast::BaseBlock,
    export alignments: [Alignment] `json:"Alignments" xml:"Alignments,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &TableRow).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, nil)
}

// KindTableRow is a NodeKind of the TableRow node.
export let kind_table_row = gast::new_node_kind("TableRow")

// Kind implements Node.Kind.
export function (n: &TableRow).kind() -> gast::NodeKind {
    return kind_table_row
}

// NewTableRow returns a new TableRow node.
export function new_table_row(alignments: [Alignment]) -> &TableRow {
    return &TableRow { alignments: alignments }
}

// A TableHeader struct represents a table header of Markdown(GFM) text.
export struct TableHeader {
    export gast::BaseBlock,
    export alignments: [Alignment] `json:"Alignments" xml:"Alignments,xdefault"`,
}

// KindTableHeader is a NodeKind of the TableHeader node.
export let kind_table_header = gast::new_node_kind("TableHeader")

// Kind implements Node.Kind.
export function (n: &TableHeader).kind() -> gast::NodeKind {
    return kind_table_header
}

// Dump implements Node.Dump.
export function (n: &TableHeader).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, nil)
}

// NewTableHeader returns a new TableHeader node.
export function new_table_header(row: &TableRow) -> &TableHeader {
    let n = &TableHeader {}
    {
        let mutable c = row.first_child()
        while c != nil {
            let next = c.next_sibling()
            n.append_child(n, c)
            c = next
        }
    }
    return n
}

// A TableCell struct represents a table cell of a Markdown(GFM) text.
export struct TableCell {
    export gast::BaseBlock,
    export alignment: Alignment `json:"Alignment" xml:"Alignment,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &TableCell).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, nil)
}

// KindTableCell is a NodeKind of the TableCell node.
export let kind_table_cell = gast::new_node_kind("TableCell")

// Kind implements Node.Kind.
export function (n: &TableCell).kind() -> gast::NodeKind {
    return kind_table_cell
}

// NewTableCell returns a new TableCell node.
export function new_table_cell() -> &TableCell {
    return &TableCell { alignment: ALIGN_NONE }
}
