// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import reflect
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// Equal reports whether two messages are equal,
// by recursively comparing the fields of the message.
//
//   - Bytes fields are equal if they contain identical bytes.
//     Empty bytes (regardless of nil-ness) are considered equal.
//
//   - Floating-point fields are equal if they contain the same value.
//     Unlike the == operator, a NaN is equal to another NaN.
//
//   - Other scalar fields are equal if they contain the same value.
//
//   - Message fields are equal if they have
//     the same set of populated known and extension field values, and
//     the same set of unknown fields values.
//
//   - Lists are equal if they are the same length and
//     each corresponding element is equal.
//
//   - Maps are equal if they have the same set of keys and
//     the corresponding value for each key is equal.
//
// An invalid message is not equal to a valid message.
// An invalid message is only equal to another invalid message of the
// same type. An invalid message often corresponds to a nil pointer
// of the concrete message type. For example, (*pb.M)(nil) is not equal
// to &pb.M{}.
// If two valid messages marshal to the same bytes under deterministic
// serialization, then Equal is guaranteed to report true.
export function equal(x: Message, y: Message) -> boolean {
    if (x == nil) or (y == nil) {
        return (x == nil) and (y == nil)
    }
    if (reflect::type_of(x).kind() == reflect::PTR) and (x == y) {
        return true
    }
    let mx = x.proto_reflect()
    let my = y.proto_reflect()
    if mx.is_valid() != my.is_valid() {
        return false
    }
    let pmx = proto_methods(mx)
    let pmy = proto_methods(my)
    if (pmx != nil) and (pmy != nil) and (pmx.equal != nil) and (pmy.equal != nil) {
        return pmx.equal(protoiface::EqualInput { message_a: mx, message_b: my }).equal
    }
    let vx = protoreflect::value_of_message(mx)
    let vy = protoreflect::value_of_message(my)
    return vx.equal(vy)
}
