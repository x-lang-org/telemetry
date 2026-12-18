// Package ast defines AST nodes that represent markdown elements.

module ast

import bytes
import fmt
import strings
import "github.com/yuin/goldmark/text" as textm
import "github.com/yuin/goldmark/util"

// A NodeType indicates what type a node belongs to.
export type NodeType = integer

// TypeBlock indicates that a node is kind of block nodes.
export const TYPE_BLOCK: NodeType = 0 + 1
// TypeInline indicates that a node is kind of inline nodes.
export const TYPE_INLINE: NodeType = 1 + 1
// TypeDocument indicates that a node is kind of document nodes.
export const TYPE_DOCUMENT: NodeType = 2 + 1

// NodeKind indicates more specific type than NodeType.
export type NodeKind = integer

export function (k: NodeKind).string() -> string {
    return kind_names[k]
}

let mutable kind_max: NodeKind

let mutable kind_names = ([string]) { "" }

// NewNodeKind returns a new Kind value.
export function new_node_kind(name: string) -> NodeKind {
    kind_max += 1
    kind_names = kind_names.appending(name)
    return kind_max
}

// An Attribute is an attribute of the Node
export struct Attribute {
    export name: [byte] `json:"Name" xml:"Name,xdefault"`,
    export value: any `json:"Value" xml:"Value,xdefault"`,
}

// A Node interface defines basic AST node functionalities.
export interface Node {
    function type() -> NodeType
    function kind() -> NodeKind
    function next_sibling() -> Node
    function previous_sibling() -> Node
    function parent() -> Node
    function set_parent(Node)
    function set_previous_sibling(Node)
    function set_next_sibling(Node)
    function has_children() -> boolean
    function child_count() -> integer
    function first_child() -> Node
    function last_child() -> Node
    function append_child(self: Node, child: Node)
    function remove_child(self: Node, child: Node)
    function remove_children(self: Node)
    function sort_children(comparator: (n1: Node, n2: Node) -> integer)
    function replace_child(self: Node, v1: Node, insertee: Node)
    function insert_before(self: Node, v1: Node, insertee: Node)
    function insert_after(self: Node, v1: Node, insertee: Node)
    function owner_document() -> &Document
    function dump(source: [byte], level: integer)
    function text(source: [byte]) -> [byte]
    function has_blank_previous_lines() -> boolean
    function set_blank_previous_lines(v: boolean)
    function lines() -> &textm::Segments
    function set_lines(&textm::Segments)
    function is_raw() -> boolean
    function set_attribute(name: [byte], value: any)
    function set_attribute_string(name: string, value: any)
    function attribute(name: [byte]) -> (any, boolean)
    function attribute_string(name: string) -> (any, boolean)
    function attributes() -> [Attribute]
    function remove_attributes()
}

// A BaseNode struct implements the Node interface partialliy.
export struct BaseNode {
    first_child_field: Node,
    last_child_field: Node,
    parent_field: Node,
    next: Node,
    prev: Node,
    child_count_field: integer,
    attributes_field: [Attribute],
}

function ensure_isolated(v: Node) {
    {
        let p = v.parent()
        if p != nil {
            p.remove_child(p, v)
        }
    }
}

// HasChildren implements Node.HasChildren .
export function (n: &BaseNode).has_children() -> boolean {
    return n.first_child_field != nil
}

// SetPreviousSibling implements Node.SetPreviousSibling .
export function (mutable n: &BaseNode).set_previous_sibling(v: Node) {
    n.prev = v
}

// SetNextSibling implements Node.SetNextSibling .
export function (mutable n: &BaseNode).set_next_sibling(v: Node) {
    n.next = v
}

// PreviousSibling implements Node.PreviousSibling .
export function (n: &BaseNode).previous_sibling() -> Node {
    return n.prev
}

// NextSibling implements Node.NextSibling .
export function (n: &BaseNode).next_sibling() -> Node {
    return n.next
}

// RemoveChild implements Node.RemoveChild .
export function (mutable n: &BaseNode).remove_child(self: Node, v: Node) {
    if v.parent() != self {
        return
    }
    n.child_count_field -= 1
    let prev = v.previous_sibling()
    let next = v.next_sibling()
    if prev != nil {
        prev.set_next_sibling(next)
    } else {
        n.first_child_field = next
    }
    if next != nil {
        next.set_previous_sibling(prev)
    } else {
        n.last_child_field = prev
    }
    v.set_parent(nil)
    v.set_previous_sibling(nil)
    v.set_next_sibling(nil)
}

// RemoveChildren implements Node.RemoveChildren .
export function (mutable n: &BaseNode).remove_children(self: Node) {
    {
        let mutable c = n.first_child_field
        while c != nil {
            c.set_parent(nil)
            c.set_previous_sibling(nil)
            let next = c.next_sibling()
            c.set_next_sibling(nil)
            c = next
        }
    }
    n.first_child_field = nil
    n.last_child_field = nil
    n.child_count_field = 0
}

// SortChildren implements Node.SortChildren
export function (mutable n: &BaseNode).sort_children(comparator: (n1: Node, n2: Node) -> integer) {
    let mutable sorted: Node = nil
    let mutable current = n.first_child_field
    while current != nil {
        let next = current.next_sibling()
        if (sorted == nil) or (comparator(sorted, current) >= 0) {
            current.set_next_sibling(sorted)
            if sorted != nil {
                sorted.set_previous_sibling(current)
            }
            sorted = current
            sorted.set_previous_sibling(nil)
        } else {
            let mutable c = sorted
            while (c.next_sibling() != nil) and (comparator(c.next_sibling(), current) < 0) {
                c = c.next_sibling()
            }
            current.set_next_sibling(c.next_sibling())
            current.set_previous_sibling(c)
            if c.next_sibling() != nil {
                c.next_sibling().set_previous_sibling(current)
            }
            c.set_next_sibling(current)
        }
        current = next
    }
    n.first_child_field = sorted
    {
        let mutable c_1 = n.first_child_field
        while c_1 != nil {
            n.last_child_field = c_1
            c_1 = c_1.next_sibling()
        }
    }
}

// FirstChild implements Node.FirstChild .
export function (n: &BaseNode).first_child() -> Node {
    return n.first_child_field
}

// LastChild implements Node.LastChild .
export function (n: &BaseNode).last_child() -> Node {
    return n.last_child_field
}

// ChildCount implements Node.ChildCount .
export function (n: &BaseNode).child_count() -> integer {
    return n.child_count_field
}

// Parent implements Node.Parent .
export function (n: &BaseNode).parent() -> Node {
    return n.parent_field
}

// SetParent implements Node.SetParent .
export function (mutable n: &BaseNode).set_parent(v: Node) {
    n.parent_field = v
}

// AppendChild implements Node.AppendChild .
export function (mutable n: &BaseNode).append_child(self: Node, v: Node) {
    ensure_isolated(v)
    if n.first_child_field == nil {
        n.first_child_field = v
        v.set_next_sibling(nil)
        v.set_previous_sibling(nil)
    } else {
        let last = n.last_child_field
        last.set_next_sibling(v)
        v.set_previous_sibling(last)
    }
    v.set_parent(self)
    n.last_child_field = v
    n.child_count_field += 1
}

// ReplaceChild implements Node.ReplaceChild .
export function (n: &BaseNode).replace_child(self: Node, v1: Node, insertee: Node) {
    n.insert_before(self, v1, insertee)
    n.remove_child(self, v1)
}

// InsertAfter implements Node.InsertAfter .
export function (n: &BaseNode).insert_after(self: Node, v1: Node, insertee: Node) {
    n.insert_before(self, v1.next_sibling(), insertee)
}

// InsertBefore implements Node.InsertBefore .
export function (mutable n: &BaseNode).insert_before(self: Node, v1: Node, insertee: Node) {
    n.child_count_field += 1
    if v1 == nil {
        n.append_child(self, insertee)
        return
    }
    ensure_isolated(insertee)
    if v1.parent() == self {
        let c = v1
        let prev = c.previous_sibling()
        if prev != nil {
            prev.set_next_sibling(insertee)
            insertee.set_previous_sibling(prev)
        } else {
            n.first_child_field = insertee
            insertee.set_previous_sibling(nil)
        }
        insertee.set_next_sibling(c)
        c.set_previous_sibling(insertee)
        insertee.set_parent(self)
    }
}

// OwnerDocument implements Node.OwnerDocument
export function (n: &BaseNode).owner_document() -> &Document {
    let mutable d = n.parent()
    loop {
        let p = d.parent()
        if p == nil {
            {
                let (v, ok) = try_as<&Document>(d)
                if ok {
                    return v
                }
            }
            break
        }
        d = p
    }
    return nil
}

// Text implements Node.Text  .
export function (n: &BaseNode).text(source: [byte]) -> [byte] {
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable c = n.first_child_field
        while c != nil {
            buf.write(c.text(source))
            c = c.next_sibling()
        }
    }
    return buf.bytes()
}

// SetAttribute implements Node.SetAttribute.
export function (mutable n: &BaseNode).set_attribute(name: [byte], value: any) {
    if n.attributes_field == nil {
        n.attributes_field = ([Attribute])::with_capacity(10)
    } else {
        for (i, a) in n.attributes_field {
            if bytes::equal(a.name, name) {
                n.attributes_field[i].name = name
                n.attributes_field[i].value = value
                return
            }
        }
    }
    n.attributes_field = n.attributes_field.appending(Attribute { name: name, value: value })
}

// SetAttributeString implements Node.SetAttributeString
export function (n: &BaseNode).set_attribute_string(name: string, value: any) {
    n.set_attribute(util::string_to_read_only_bytes(name), value)
}

// Attribute implements Node.Attribute.
export function (n: &BaseNode).attribute(name: [byte]) -> (any, boolean) {
    if n.attributes_field == nil {
        return (nil, false)
    }
    for (i, a) in n.attributes_field {
        if bytes::equal(a.name, name) {
            return (n.attributes_field[i].value, true)
        }
    }
    return (nil, false)
}

// AttributeString implements Node.AttributeString.
export function (n: &BaseNode).attribute_string(s: string) -> (any, boolean) {
    return n.attribute(util::string_to_read_only_bytes(s))
}

// Attributes implements Node.Attributes
export function (n: &BaseNode).attributes() -> [Attribute] {
    return n.attributes_field
}

// RemoveAttributes implements Node.RemoveAttributes
export function (mutable n: &BaseNode).remove_attributes() {
    n.attributes_field = nil
}

// DumpHelper is a helper function to implement Node.Dump.
// kv is pairs of an attribute name and an attribute value.
// cb is a function called after wrote a name and attributes.
export function dump_helper(v: Node, source: [byte], level: integer, kv: {string: string}, cb: (integer) -> unit) {
    let name = v.kind().string()
    let indent = strings::repeat("    ", level)
    fmt::printf("%s%s {\n", indent, name)
    let indent2 = strings::repeat("    ", level + 1)
    if v.type() == TYPE_BLOCK {
        fmt::printf("%sRawText: \"", indent2)
        {
            let mutable i = 0
            while i < v.lines().len() {
                let line = v.lines().at(i)
                fmt::printf("%s", line.value(source))
                i += 1
            }
        }
        fmt::printf("\"\n")
        fmt::printf("%sHasBlankPreviousLines: %v\n", indent2, v.has_blank_previous_lines())
    }
    for (name_1, value) in kv {
        fmt::printf("%s%s: %s\n", indent2, name_1, value)
    }
    if cb != nil {
        cb(level + 1)
    }
    {
        let mutable c = v.first_child()
        while c != nil {
            c.dump(source, level + 1)
            c = c.next_sibling()
        }
    }
    fmt::printf("%s}\n", indent)
}

// WalkStatus represents a current status of the Walk function.
export type WalkStatus = integer

// WalkStop indicates no more walking needed.
export const WALK_STOP: WalkStatus = 0 + 1
// WalkSkipChildren indicates that Walk wont walk on children of current
// node.
export const WALK_SKIP_CHILDREN: WalkStatus = 1 + 1
// WalkContinue indicates that Walk can continue to walk.
export const WALK_CONTINUE: WalkStatus = 2 + 1

// Walker is a function that will be called when Walk find a
// new node.
// entering is set true before walks children, false after walked children.
// If Walker returns error, Walk function immediately stop walking.
export type Walker = (n: Node, entering: boolean) -> (WalkStatus, Error)

// Walk walks a AST tree by the depth first search algorithm.
export function walk(n: Node, walker: Walker) -> Error {
    let (_, err) = walk_helper(n, walker)
    return err
}

function walk_helper(n: Node, walker: Walker) -> (WalkStatus, Error) {
    let (mutable status, mutable err) = walker(n, true)
    if (err != nil) or (status == WALK_STOP) {
        return (status, err)
    }
    if status != WALK_SKIP_CHILDREN {
        {
            let mutable c = n.first_child()
            while c != nil {
                {
                    let (st, mutable err_1) = walk_helper(c, walker)
                    if (err_1 != nil) or (st == WALK_STOP) {
                        return (WALK_STOP, err_1)
                    }
                }
                c = c.next_sibling()
            }
        }
    }
    (status, err) = walker(n, false)
    if (err != nil) or (status == WALK_STOP) {
        return (WALK_STOP, err)
    }
    return (WALK_CONTINUE, nil)
}
