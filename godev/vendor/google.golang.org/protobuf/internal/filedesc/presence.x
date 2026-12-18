// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module filedesc

import "google.golang.org/protobuf/reflect/protoreflect"

// UsePresenceForField reports whether the presence bitmap should be used for
// the specified field.
export function use_presence_for_field(fd: protoreflect::FieldDescriptor) -> (boolean, boolean) {
    when {
        ((fd.containing_oneof() != nil) and not fd.containing_oneof().is_synthetic()) => {
            return (false, false)
        }
        fd.is_map() => {
            return (false, false)
        }
        ((fd.kind() == protoreflect::MESSAGE_KIND) or (fd.kind() == protoreflect::GROUP_KIND)) => {
            let is_lazy = assert_as<interface { function is_lazy() -> boolean }>(fd).is_lazy()
            return (is_lazy, is_lazy)
        }
        _ => {
            return (fd.has_presence(), false)
        }
    }
}
