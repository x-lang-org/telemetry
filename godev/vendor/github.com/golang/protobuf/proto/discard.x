// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import "google.golang.org/protobuf/reflect/protoreflect"

// DiscardUnknown recursively discards all unknown fields from this message
// and all embedded messages.
//
// When unmarshaling a message with unrecognized fields, the tags and values
// of such fields are preserved in the Message. This allows a later call to
// marshal to be able to produce a message that continues to have those
// unrecognized fields. To avoid this, DiscardUnknown is used to
// explicitly clear the unknown fields after unmarshaling.
export function discard_unknown(m: Message) {
    if m != nil {
        discard_unknown_1(message_reflect(m))
    }
}

function discard_unknown_1(m: protoreflect::Message) {
    m.range(function(fd: protoreflect::FieldDescriptor, val: protoreflect::Value) -> boolean {
        when {
            (fd.cardinality() != protoreflect::REPEATED) => {
                if fd.message() != nil {
                    discard_unknown_1(m.get(fd).message())
                }
            }
            fd.is_list() => {
                if fd.message() != nil {
                    let ls = m.get(fd).list()
                    {
                        let mutable i = 0
                        while i < ls.len() {
                            discard_unknown_1(ls.get(i).message())
                            i += 1
                        }
                    }
                }
            }
            fd.is_map() => {
                if fd.map_value().message() != nil {
                    let ms = m.get(fd).map()
                    ms.range(function(_: protoreflect::MapKey, v: protoreflect::Value) -> boolean {
                        discard_unknown_1(v.message())
                        return true
                    })
                }
            }
        }
        return true
    })
    if m.get_unknown().length() > 0 {
        m.set_unknown(nil)
    }
}
