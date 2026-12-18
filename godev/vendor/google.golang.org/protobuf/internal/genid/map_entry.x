// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module genid

import "google.golang.org/protobuf/reflect/protoreflect"

// Generic field names and numbers for synthetic map entry messages.
export const MAP_ENTRY_KEY_FIELD_NAME: protoreflect::Name = "key"
export const MAP_ENTRY_VALUE_FIELD_NAME: protoreflect::Name = "value"
export const MAP_ENTRY_KEY_FIELD_NUMBER: protoreflect::FieldNumber = 1
export const MAP_ENTRY_VALUE_FIELD_NUMBER: protoreflect::FieldNumber = 2
