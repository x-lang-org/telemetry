// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import fmt
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// Merge merges src into dst, which must be a message with the same descriptor.
//
// Populated scalar fields in src are copied to dst, while populated
// singular messages in src are merged into dst by recursively calling Merge.
// The elements of every list field in src is appended to the corresponded
// list fields in dst. The entries of every map field in src is copied into
// the corresponding map field in dst, possibly replacing existing entries.
// The unknown fields of src are appended to the unknown fields of dst.
//
// It is semantically equivalent to unmarshaling the encoded form of src
// into dst with the [UnmarshalOptions.Merge] option specified.
export function merge(dst: Message, src: Message) {
    let (dst_msg, src_msg) = (dst.proto_reflect(), src.proto_reflect())
    if dst_msg.descriptor() != src_msg.descriptor() {
        {
            let (got, want) = (dst_msg.descriptor().full_name(), src_msg.descriptor().full_name())
            if got != want {
                panic(fmt::sprintf("descriptor mismatch: %v != %v", got, want))
            }
        }
        panic("descriptor mismatch")
    }
    MergeOptions {}.merge_message(dst_msg, src_msg)
}

// Clone returns a deep copy of m.
// If the top-level message is invalid, it returns an invalid message as well.
export function clone(m: Message) -> Message {
    if m == nil {
        return nil
    }
    let src = m.proto_reflect()
    if not src.is_valid() {
        return src.type().zero().interface()
    }
    let dst = src.new()
    MergeOptions {}.merge_message(dst, src)
    return dst.interface()
}

// CloneOf returns a deep copy of m. If the top-level message is invalid,
// it returns an invalid message as well.
export function clone_of<M: Message>(m: M) -> M {
    return assert_as<M>(clone(m))
}

// mergeOptions provides a namespace for merge functions, and can be
// exported in the future if we add user-visible merge options.
struct MergeOptions {
}

function (o: MergeOptions).merge_message(dst: protoreflect::Message, src: protoreflect::Message) {
    let methods = proto_methods(dst)
    if (methods != nil) and (methods.merge != nil) {
        let in = protoiface::MergeInput { destination: dst, source: src }
        let out = methods.merge(in)
        if (out.flags & protoiface::MERGE_COMPLETE) != 0 {
            return
        }
    }
    if not dst.is_valid() {
        panic(fmt::sprintf("cannot merge into invalid %v message", dst.descriptor().full_name()))
    }
    src.range(function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        when {
            fd.is_list() => {
                o.merge_list(dst.mutable(fd).list(), v.list(), fd)
            }
            fd.is_map() => {
                o.merge_map(dst.mutable(fd).map(), v.map(), fd.map_value())
            }
            (fd.message() != nil) => {
                o.merge_message(dst.mutable(fd).message(), v.message())
            }
            (fd.kind() == protoreflect::BYTES_KIND) => {
                dst.set(fd, o.clone_bytes(v))
            }
            _ => {
                dst.set(fd, v)
            }
        }
        return true
    })
    if src.get_unknown().length() > 0 {
        dst.set_unknown(dst.get_unknown().extend(src.get_unknown()))
    }
}

function (o: MergeOptions).merge_list(dst: protoreflect::List, src: protoreflect::List, fd: protoreflect::FieldDescriptor) {
    {
        let (mutable i, n) = (0, src.len())
        while i < n {
            {
                let v = src.get(i)
                when {
                    (fd.message() != nil) => {
                        let dstv = dst.new_element()
                        o.merge_message(dstv.message(), v.message())
                        dst.append(dstv)
                    }
                    (fd.kind() == protoreflect::BYTES_KIND) => {
                        dst.append(o.clone_bytes(v))
                    }
                    _ => {
                        dst.append(v)
                    }
                }
            }
            i += 1
        }
    }
}

function (o: MergeOptions).merge_map(dst: protoreflect::Map, src: protoreflect::Map, fd: protoreflect::FieldDescriptor) {
    src.range(function(k: protoreflect::MapKey, v: protoreflect::Value) -> boolean {
        when {
            (fd.message() != nil) => {
                let dstv = dst.new_value()
                o.merge_message(dstv.message(), v.message())
                dst.set(k, dstv)
            }
            (fd.kind() == protoreflect::BYTES_KIND) => {
                dst.set(k, o.clone_bytes(v))
            }
            _ => {
                dst.set(k, v)
            }
        }
        return true
    })
}

function (o: MergeOptions).clone_bytes(v: protoreflect::Value) -> protoreflect::Value {
    return protoreflect::value_of_bytes(([byte])::with_length(0).extend(v.bytes()))
}
