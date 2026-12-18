// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// CheckInitialized returns an error if any required fields in m are not set.
export function check_initialized(m: Message) -> Error {
    if m == nil {
        return nil
    }
    return check_initialized_1(m.proto_reflect())
}

// CheckInitialized returns an error if any required fields in m are not set.
function check_initialized_1(m: protoreflect::Message) -> Error {
    {
        let methods = proto_methods(m)
        if (methods != nil) and (methods.check_initialized != nil) {
            let (_, err) = methods.check_initialized(protoiface::CheckInitializedInput { message: m })
            return err
        }
    }
    return check_initialized_slow(m)
}

function check_initialized_slow(m: protoreflect::Message) -> Error {
    let md = m.descriptor()
    let fds = md.fields()
    {
        let (mutable i, nums) = (0, md.required_numbers())
        while i < nums.len() {
            let fd = fds.by_number(nums.get(i))
            if not m.has(fd) {
                return errors::required_not_set((fd.full_name() as string))
            }
            i += 1
        }
    }
    let mutable err: Error = nil
    m.range(function(fd_1: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        when {
            fd_1.is_list() => {
                if fd_1.message() == nil {
                    return true
                }
                {
                    let (mutable i_1, list) = (0, v.list())
                    while (i_1 < list.len()) and (err == nil) {
                        err = check_initialized_1(list.get(i_1).message())
                        i_1 += 1
                    }
                }
            }
            fd_1.is_map() => {
                if fd_1.map_value().message() == nil {
                    return true
                }
                v.map().range(function(key: protoreflect::MapKey, v_1: protoreflect::Value) -> boolean {
                    err = check_initialized_1(v_1.message())
                    return err == nil
                })
            }
            _ => {
                if fd_1.message() == nil {
                    return true
                }
                err = check_initialized_1(v.message())
            }
        }
        return err == nil
    })
    return err
}
