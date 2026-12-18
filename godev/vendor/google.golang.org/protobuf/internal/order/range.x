// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package order provides ordered access to messages and maps.

module order

import sort
import sync
import "google.golang.org/protobuf/reflect/protoreflect"

struct MessageField {
    fd: protoreflect::FieldDescriptor,
    v: protoreflect::Value,
}

let message_field_pool = sync::Pool { new: function() -> any {
    return (function() -> &[MessageField] { let mutable v: [MessageField] = nil; return &v })()
} }

export interface FieldRanger {
    function range(VisitField)
}
// VisitField is called every time a message field is visited.
export alias VisitField = (protoreflect::FieldDescriptor, protoreflect::Value) -> boolean

// RangeFields iterates over the fields of fs according to the specified order.
export function range_fields(fs: FieldRanger, less: FieldOrder, fn: VisitField) {
    if less == nil {
        fs.range(fn)
        return
    }
    let p = assert_as<&[MessageField]>(message_field_pool.get())
    let mutable fields = (*p)[..<0]
    defer function() {
        if fields.capacity() < 1024 {
            *p = fields
            message_field_pool.put(p)
        }
    }()
    fs.range(function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        fields = fields.appending(MessageField { fd: fd, v: v })
        return true
    })
    sort::slice(fields, function(i: integer, j: integer) -> boolean {
        return less(fields[i].fd, fields[j].fd)
    })
    for f in fields {
        if not fn(f.fd, f.v) {
            return
        }
    }
}

struct MapEntry {
    k: protoreflect::MapKey,
    v: protoreflect::Value,
}

let map_entry_pool = sync::Pool { new: function() -> any {
    return (function() -> &[MapEntry] { let mutable v: [MapEntry] = nil; return &v })()
} }

export interface EntryRanger {
    function range(VisitEntry)
}
// VisitEntry is called every time a map entry is visited.
export alias VisitEntry = (protoreflect::MapKey, protoreflect::Value) -> boolean

// RangeEntries iterates over the entries of es according to the specified order.
export function range_entries(es: EntryRanger, less: KeyOrder, fn: VisitEntry) {
    if less == nil {
        es.range(fn)
        return
    }
    let p = assert_as<&[MapEntry]>(map_entry_pool.get())
    let mutable entries = (*p)[..<0]
    defer function() {
        if entries.capacity() < 1024 {
            *p = entries
            map_entry_pool.put(p)
        }
    }()
    es.range(function(k: protoreflect::MapKey, v: protoreflect::Value) -> boolean {
        entries = entries.appending(MapEntry { k: k, v: v })
        return true
    })
    sort::slice(entries, function(i: integer, j: integer) -> boolean {
        return less(entries[i].k, entries[j].k)
    })
    for e in entries {
        if not fn(e.k, e.v) {
            return
        }
    }
}
