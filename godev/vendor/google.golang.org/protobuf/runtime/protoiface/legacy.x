// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoiface

export interface MessageV1 {
    function reset()
    function string() -> string
    function proto_message()
}

export struct ExtensionRangeV1 {
    export start: int32 `json:"Start" xml:"Start,xdefault"`,
    export end: int32 `json:"End" xml:"End,xdefault"`,
}
