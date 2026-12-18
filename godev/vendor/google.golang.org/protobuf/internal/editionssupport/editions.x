// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package editionssupport defines constants for editions that are supported.

module editionssupport

import "google.golang.org/protobuf/types/descriptorpb"

export const MINIMUM = descriptorpb::EDITION_EDITION_PROTO2
export const MAXIMUM = descriptorpb::EDITION_EDITION2024
// MaximumKnown is the maximum edition that is known to Go Protobuf, but not
// declared as supported. In other words: end users cannot use it, but
// testprotos inside Go Protobuf can.
export const MAXIMUM_KNOWN = descriptorpb::EDITION_EDITION2024
