// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// The protoreflect build tag disables use of fast-path methods.
//x:build !protoreflect

module proto

import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

const HAS_PROTO_METHODS = true

function proto_methods(m: protoreflect::Message) -> &protoiface::Methods {
    return m.proto_methods()
}
