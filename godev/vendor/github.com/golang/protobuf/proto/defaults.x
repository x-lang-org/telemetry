// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import "google.golang.org/protobuf/reflect/protoreflect"

// SetDefaults sets unpopulated scalar fields to their default values.
// Fields within a oneof are not set even if they have a default value.
// SetDefaults is recursively called upon any populated message fields.
export function set_defaults(m: Message) {
    if m != nil {
        set_defaults_1(message_reflect(m))
    }
}

function set_defaults_1(m: protoreflect::Message) {
    let fds = m.descriptor().fields()
    {
        let mutable i = 0
        while i < fds.len() {
            let fd = fds.get(i)
            if not m.has(fd) {
                if fd.has_default() and (fd.containing_oneof() == nil) {
                    let mutable v = fd.default()
                    if fd.kind() == protoreflect::BYTES_KIND {
                        v = protoreflect::value_of((nil as [byte]).extend(v.bytes()))
                    }
                    m.set(fd, v)
                }
                i += 1
                continue
            }
            i += 1
        }
    }
    m.range(function(fd_1: protoreflect::FieldDescriptor, v_1: protoreflect::Value) -> boolean {
        when {
            (fd_1.cardinality() != protoreflect::REPEATED) => {
                if fd_1.message() != nil {
                    set_defaults_1(m.get(fd_1).message())
                }
            }
            fd_1.is_list() => {
                if fd_1.message() != nil {
                    let ls = m.get(fd_1).list()
                    {
                        let mutable i_1 = 0
                        while i_1 < ls.len() {
                            set_defaults_1(ls.get(i_1).message())
                            i_1 += 1
                        }
                    }
                }
            }
            fd_1.is_map() => {
                if fd_1.map_value().message() != nil {
                    let ms = m.get(fd_1).map()
                    ms.range(function(_: protoreflect::MapKey, v_2: protoreflect::Value) -> boolean {
                        set_defaults_1(v_2.message())
                        return true
                    })
                }
            }
        }
        return true
    })
}
