// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module genid

import "google.golang.org/protobuf/reflect/protoreflect"

// Generic field name and number for messages in wrappers.proto.
export const WRAPPER_VALUE_VALUE_FIELD_NAME: protoreflect::Name = "value"
export const WRAPPER_VALUE_VALUE_FIELD_NUMBER: protoreflect::FieldNumber = 1
