// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoreflect

import "google.golang.org/protobuf/internal/pragma"

// The following types are used by the fast-path Message.ProtoMethods method.
//
// To avoid polluting the public protoreflect API with types used only by
// low-level implementations, the canonical definitions of these types are
// in the runtime/protoiface package. The definitions here and in protoiface
// must be kept in sync.
alias Methods = struct { export pragma::NoUnkeyedLiterals, export flags: SupportFlags `json:"Flags" xml:"Flags,xdefault"`, export size: (SizeInput) -> SizeOutput `json:"Size" xml:"Size,xdefault"`, export marshal: (MarshalInput) -> (MarshalOutput, Error) `json:"Marshal" xml:"Marshal,xdefault"`, export unmarshal: (UnmarshalInput) -> (UnmarshalOutput, Error) `json:"Unmarshal" xml:"Unmarshal,xdefault"`, export merge: (MergeInput) -> MergeOutput `json:"Merge" xml:"Merge,xdefault"`, export check_initialized: (CheckInitializedInput) -> (CheckInitializedOutput, Error) `json:"CheckInitialized" xml:"CheckInitialized,xdefault"`, export equal: (EqualInput) -> EqualOutput `json:"Equal" xml:"Equal,xdefault"` }
alias SupportFlags = uint64
alias SizeInput = struct { export pragma::NoUnkeyedLiterals, export message: Message `json:"Message" xml:"Message,xdefault"`, export flags: uint8 `json:"Flags" xml:"Flags,xdefault"` }
alias SizeOutput = struct { export pragma::NoUnkeyedLiterals, export size: integer `json:"Size" xml:"Size,xdefault"` }
alias MarshalInput = struct { export pragma::NoUnkeyedLiterals, export message: Message `json:"Message" xml:"Message,xdefault"`, export buf: [byte] `json:"Buf" xml:"Buf,xdefault"`, export flags: uint8 `json:"Flags" xml:"Flags,xdefault"` }
alias MarshalOutput = struct { export pragma::NoUnkeyedLiterals, export buf: [byte] `json:"Buf" xml:"Buf,xdefault"` }
alias UnmarshalInput = struct { export pragma::NoUnkeyedLiterals, export message: Message `json:"Message" xml:"Message,xdefault"`, export buf: [byte] `json:"Buf" xml:"Buf,xdefault"`, export flags: uint8 `json:"Flags" xml:"Flags,xdefault"`, export resolver: interface { function find_extension_by_name(field: FullName) -> (ExtensionType, Error); function find_extension_by_number(message: FullName, field: FieldNumber) -> (ExtensionType, Error) } `json:"Resolver" xml:"Resolver,xdefault"`, export depth: integer `json:"Depth" xml:"Depth,xdefault"` }
alias UnmarshalOutput = struct { export pragma::NoUnkeyedLiterals, export flags: uint8 `json:"Flags" xml:"Flags,xdefault"` }
alias MergeInput = struct { export pragma::NoUnkeyedLiterals, export source: Message `json:"Source" xml:"Source,xdefault"`, export destination: Message `json:"Destination" xml:"Destination,xdefault"` }
alias MergeOutput = struct { export pragma::NoUnkeyedLiterals, export flags: uint8 `json:"Flags" xml:"Flags,xdefault"` }
alias CheckInitializedInput = struct { export pragma::NoUnkeyedLiterals, export message: Message `json:"Message" xml:"Message,xdefault"` }
alias CheckInitializedOutput = struct { export pragma::NoUnkeyedLiterals }
alias EqualInput = struct { export pragma::NoUnkeyedLiterals, export message_a: Message `json:"MessageA" xml:"MessageA,xdefault"`, export message_b: Message `json:"MessageB" xml:"MessageB,xdefault"` }
alias EqualOutput = struct { export pragma::NoUnkeyedLiterals, export equal: boolean `json:"Equal" xml:"Equal,xdefault"` }
