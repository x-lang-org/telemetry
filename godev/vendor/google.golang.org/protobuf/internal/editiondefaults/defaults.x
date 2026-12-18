// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package editiondefaults contains the binary representation of the editions
// defaults.

module editiondefaults

import embed as _

//x:embed editions_defaults.binpb
export let mutable defaults: [byte]
