// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package protoadapt bridges the original and new proto APIs.

module protoadapt

import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/runtime/protoiface"
import "google.golang.org/protobuf/runtime/protoimpl"

// MessageV1 is the original [github.com/golang/protobuf/proto.Message] type.
export alias MessageV1 = protoiface::MessageV1

// MessageV2 is the [google.golang.org/protobuf/proto.Message] type used by the
// current [google.golang.org/protobuf] module, adding support for reflection.
export alias MessageV2 = proto::Message

// MessageV1Of converts a v2 message to a v1 message.
// It returns nil if m is nil.
export function message_v1_of(m: MessageV2) -> MessageV1 {
    return protoimpl::x.proto_message_v1_of(m)
}

// MessageV2Of converts a v1 message to a v2 message.
// It returns nil if m is nil.
export function message_v2_of(m: MessageV1) -> MessageV2 {
    return protoimpl::x.proto_message_v2_of(m)
}
