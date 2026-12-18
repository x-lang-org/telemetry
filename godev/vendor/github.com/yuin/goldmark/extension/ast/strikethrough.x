// Package ast defines AST nodes that represents extension's elements

module ast

import "github.com/yuin/goldmark/ast" as gast

// A Strikethrough struct represents a strikethrough of GFM text.
export struct Strikethrough {
    export gast::BaseInline,
}

// Dump implements Node.Dump.
export function (n: &Strikethrough).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, nil)
}

// KindStrikethrough is a NodeKind of the Strikethrough node.
export let kind_strikethrough = gast::new_node_kind("Strikethrough")

// Kind implements Node.Kind.
export function (n: &Strikethrough).kind() -> gast::NodeKind {
    return kind_strikethrough
}

// NewStrikethrough returns a new Strikethrough node.
export function new_strikethrough() -> &Strikethrough {
    return &Strikethrough {}
}
