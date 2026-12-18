module ast

import "github.com/yuin/goldmark/ast" as gast

// A DefinitionList struct represents a definition list of Markdown
// (PHPMarkdownExtra) text.
export struct DefinitionList {
    export gast::BaseBlock,
    export offset: integer `json:"Offset" xml:"Offset,xdefault"`,
    export temporary_paragraph: &gast::Paragraph `json:"TemporaryParagraph" xml:"TemporaryParagraph,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &DefinitionList).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, nil)
}

// KindDefinitionList is a NodeKind of the DefinitionList node.
export let kind_definition_list = gast::new_node_kind("DefinitionList")

// Kind implements Node.Kind.
export function (n: &DefinitionList).kind() -> gast::NodeKind {
    return kind_definition_list
}

// NewDefinitionList returns a new DefinitionList node.
export function new_definition_list(offset: integer, para: &gast::Paragraph) -> &DefinitionList {
    return &DefinitionList { offset: offset, temporary_paragraph: para }
}

// A DefinitionTerm struct represents a definition list term of Markdown
// (PHPMarkdownExtra) text.
export struct DefinitionTerm {
    export gast::BaseBlock,
}

// Dump implements Node.Dump.
export function (n: &DefinitionTerm).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, nil)
}

// KindDefinitionTerm is a NodeKind of the DefinitionTerm node.
export let kind_definition_term = gast::new_node_kind("DefinitionTerm")

// Kind implements Node.Kind.
export function (n: &DefinitionTerm).kind() -> gast::NodeKind {
    return kind_definition_term
}

// NewDefinitionTerm returns a new DefinitionTerm node.
export function new_definition_term() -> &DefinitionTerm {
    return &DefinitionTerm {}
}

// A DefinitionDescription struct represents a definition list description of Markdown
// (PHPMarkdownExtra) text.
export struct DefinitionDescription {
    export gast::BaseBlock,
    export is_tight: boolean `json:"IsTight" xml:"IsTight,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &DefinitionDescription).dump(source: [byte], level: integer) {
    gast::dump_helper(n, source, level, nil, nil)
}

// KindDefinitionDescription is a NodeKind of the DefinitionDescription node.
export let kind_definition_description = gast::new_node_kind("DefinitionDescription")

// Kind implements Node.Kind.
export function (n: &DefinitionDescription).kind() -> gast::NodeKind {
    return kind_definition_description
}

// NewDefinitionDescription returns a new DefinitionDescription node.
export function new_definition_description() -> &DefinitionDescription {
    return &DefinitionDescription {}
}
