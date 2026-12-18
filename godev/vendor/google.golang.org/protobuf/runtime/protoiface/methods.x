// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package protoiface contains types referenced or implemented by messages.
//
// WARNING: This package should only be imported by message implementations.
// The functionality found in this package should be accessed through
// higher-level abstractions provided by the proto package.

module protoiface

import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"

// Methods is a set of optional fast-path implementations of various operations.
export alias Methods = struct { export pragma::NoUnkeyedLiterals, export flags: SupportFlags `json:"Flags" xml:"Flags,xdefault"`, export size: (SizeInput) -> SizeOutput `json:"Size" xml:"Size,xdefault"`, export marshal: (MarshalInput) -> (MarshalOutput, Error) `json:"Marshal" xml:"Marshal,xdefault"`, export unmarshal: (UnmarshalInput) -> (UnmarshalOutput, Error) `json:"Unmarshal" xml:"Unmarshal,xdefault"`, export merge: (MergeInput) -> MergeOutput `json:"Merge" xml:"Merge,xdefault"`, export check_initialized: (CheckInitializedInput) -> (CheckInitializedOutput, Error) `json:"CheckInitialized" xml:"CheckInitialized,xdefault"`, export equal: (EqualInput) -> EqualOutput `json:"Equal" xml:"Equal,xdefault"` }

// SupportFlags indicate support for optional features.
export alias SupportFlags = uint64

// SupportMarshalDeterministic reports whether MarshalOptions.Deterministic is supported.
export const SUPPORT_MARSHAL_DETERMINISTIC: SupportFlags = 1 << 0
// SupportUnmarshalDiscardUnknown reports whether UnmarshalOptions.DiscardUnknown is supported.
export const SUPPORT_UNMARSHAL_DISCARD_UNKNOWN: SupportFlags = 1 << 1

// SizeInput is input to the Size method.
export alias SizeInput = struct { export pragma::NoUnkeyedLiterals, export message: protoreflect::Message `json:"Message" xml:"Message,xdefault"`, export flags: MarshalInputFlags `json:"Flags" xml:"Flags,xdefault"` }

// SizeOutput is output from the Size method.
export alias SizeOutput = struct { export pragma::NoUnkeyedLiterals, export size: integer `json:"Size" xml:"Size,xdefault"` }

// MarshalInput is input to the Marshal method.
export alias MarshalInput = struct { export pragma::NoUnkeyedLiterals, export message: protoreflect::Message `json:"Message" xml:"Message,xdefault"`, export buf: [byte] `json:"Buf" xml:"Buf,xdefault"`, export flags: MarshalInputFlags `json:"Flags" xml:"Flags,xdefault"` }

// MarshalOutput is output from the Marshal method.
export alias MarshalOutput = struct { export pragma::NoUnkeyedLiterals, export buf: [byte] `json:"Buf" xml:"Buf,xdefault"` }

// MarshalInputFlags configure the marshaler.
// Most flags correspond to fields in proto.MarshalOptions.
export alias MarshalInputFlags = uint8

export const MARSHAL_DETERMINISTIC: MarshalInputFlags = 1 << 0
export const MARSHAL_USE_CACHED_SIZE: MarshalInputFlags = 1 << 1

// UnmarshalInput is input to the Unmarshal method.
export alias UnmarshalInput = struct { export pragma::NoUnkeyedLiterals, export message: protoreflect::Message `json:"Message" xml:"Message,xdefault"`, export buf: [byte] `json:"Buf" xml:"Buf,xdefault"`, export flags: UnmarshalInputFlags `json:"Flags" xml:"Flags,xdefault"`, export resolver: interface { function find_extension_by_name(field: protoreflect::FullName) -> (protoreflect::ExtensionType, Error); function find_extension_by_number(message: protoreflect::FullName, field: protoreflect::FieldNumber) -> (protoreflect::ExtensionType, Error) } `json:"Resolver" xml:"Resolver,xdefault"`, export depth: integer `json:"Depth" xml:"Depth,xdefault"` }

// UnmarshalOutput is output from the Unmarshal method.
export alias UnmarshalOutput = struct { export pragma::NoUnkeyedLiterals, export flags: UnmarshalOutputFlags `json:"Flags" xml:"Flags,xdefault"` }

// UnmarshalInputFlags configure the unmarshaler.
// Most flags correspond to fields in proto.UnmarshalOptions.
export alias UnmarshalInputFlags = uint8

export const UNMARSHAL_DISCARD_UNKNOWN: UnmarshalInputFlags = 1 << 0
// UnmarshalAliasBuffer permits unmarshal operations to alias the input buffer.
// The unmarshaller must not modify the contents of the buffer.
export const UNMARSHAL_ALIAS_BUFFER: UnmarshalInputFlags = 1 << 1
// UnmarshalValidated indicates that validation has already been
// performed on the input buffer.
export const UNMARSHAL_VALIDATED: UnmarshalInputFlags = 1 << 2
// UnmarshalCheckRequired is set if this unmarshal operation ultimately will care if required fields are
// initialized.
export const UNMARSHAL_CHECK_REQUIRED: UnmarshalInputFlags = 1 << 3
// UnmarshalNoLazyDecoding is set if this unmarshal operation should not use
// lazy decoding, even when otherwise available.
export const UNMARSHAL_NO_LAZY_DECODING: UnmarshalInputFlags = 1 << 4

// UnmarshalOutputFlags are output from the Unmarshal method.
export alias UnmarshalOutputFlags = uint8

// UnmarshalInitialized may be set on return if all required fields are known to be set.
// If unset, then it does not necessarily indicate that the message is uninitialized,
// only that its status could not be confirmed.
export const UNMARSHAL_INITIALIZED: UnmarshalOutputFlags = 1 << 0

// MergeInput is input to the Merge method.
export alias MergeInput = struct { export pragma::NoUnkeyedLiterals, export source: protoreflect::Message `json:"Source" xml:"Source,xdefault"`, export destination: protoreflect::Message `json:"Destination" xml:"Destination,xdefault"` }

// MergeOutput is output from the Merge method.
export alias MergeOutput = struct { export pragma::NoUnkeyedLiterals, export flags: MergeOutputFlags `json:"Flags" xml:"Flags,xdefault"` }

// MergeOutputFlags are output from the Merge method.
export alias MergeOutputFlags = uint8

// MergeComplete reports whether the merge was performed.
// If unset, the merger must have made no changes to the destination.
export const MERGE_COMPLETE: MergeOutputFlags = 1 << 0

// CheckInitializedInput is input to the CheckInitialized method.
export alias CheckInitializedInput = struct { export pragma::NoUnkeyedLiterals, export message: protoreflect::Message `json:"Message" xml:"Message,xdefault"` }

// CheckInitializedOutput is output from the CheckInitialized method.
export alias CheckInitializedOutput = struct { export pragma::NoUnkeyedLiterals }

// EqualInput is input to the Equal method.
export alias EqualInput = struct { export pragma::NoUnkeyedLiterals, export message_a: protoreflect::Message `json:"MessageA" xml:"MessageA,xdefault"`, export message_b: protoreflect::Message `json:"MessageB" xml:"MessageB,xdefault"` }

// EqualOutput is output from the Equal method.
export alias EqualOutput = struct { export pragma::NoUnkeyedLiterals, export equal: boolean `json:"Equal" xml:"Equal,xdefault"` }
