// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import fmt
import "google.golang.org/protobuf/reflect/protoreflect"

// Reset clears every field in the message.
// The resulting message shares no observable memory with its previous state
// other than the memory for the message itself.
export function reset(m: Message) {
    {
        let (mr, ok) = try_as<interface { function reset() }>(m)
        if ok and HAS_PROTO_METHODS {
            mr.reset()
            return
        }
    }
    reset_message(m.proto_reflect())
}

function reset_message(m: protoreflect::Message) {
    if not m.is_valid() {
        panic(fmt::sprintf("cannot reset invalid %v message", m.descriptor().full_name()))
    }
    let fds = m.descriptor().fields()
    {
        let mutable i = 0
        while i < fds.len() {
            m.clear(fds.get(i))
            i += 1
        }
    }
    m.range(function(fd: protoreflect::FieldDescriptor, _: protoreflect::Value) -> boolean {
        m.clear(fd)
        return true
    })
    m.set_unknown(nil)
}
