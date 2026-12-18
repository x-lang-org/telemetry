// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import reflect
import sync.atomic
import unsafe
import "google.golang.org/protobuf/internal/protolazy"

export const UNSAFE_ENABLED = true

// Pointer is an opaque pointer type.
export type Pointer = unsafe::Pointer

// offset represents the offset to a struct field, accessible from a pointer.
// The offset is the byte offset to the field from the start of the struct.
type Offset = uintptr

// offsetOf returns a field offset for the struct field.
function offset_of(f: reflect::StructField) -> Offset {
    return (f.offset as Offset)
}

// IsValid reports whether the offset is valid.
export function (f: Offset).is_valid() -> boolean {
    return f != invalid_offset
}

// invalidOffset is an invalid field offset.
let invalid_offset = ~(0 as Offset)

// zeroOffset is a noop when calling pointer.Apply.
let zero_offset = (0 as Offset)

// pointer is a pointer to a message struct or field.
struct Pointer_1 {
    p: unsafe::Pointer,
}

// pointerOf returns p as a pointer.
function pointer_of(p: Pointer) -> Pointer_1 {
    return Pointer_1 { p: (p as unsafe::Pointer) }
}

// pointerOfValue returns v as a pointer.
function pointer_of_value(v: reflect::Value) -> Pointer_1 {
    return Pointer_1 { p: (v.pointer() as unsafe::Pointer) }
}

// pointerOfIface returns the pointer portion of an interface.
function pointer_of_iface(v: any) -> Pointer_1 {
    struct IfaceHeader {
        export type: unsafe::Pointer `json:"Type" xml:"Type,xdefault"`,
        export data: unsafe::Pointer `json:"Data" xml:"Data,xdefault"`,
    }
    return Pointer_1 { p: (((&v) as unsafe::Pointer) as (&IfaceHeader)).data }
}

// IsNil reports whether the pointer is nil.
export function (p: Pointer_1).is_nil() -> boolean {
    return p.p == nil
}

// Apply adds an offset to the pointer to derive a new pointer
// to a specified field. The pointer must be valid and pointing at a struct.
export function (p: Pointer_1).apply(f: Offset) -> Pointer_1 {
    if p.is_nil() {
        panic("invalid nil pointer")
    }
    return Pointer_1 { p: (((p.p as uintptr) + (f as uintptr)) as unsafe::Pointer) }
}

// AsValueOf treats p as a pointer to an object of type t and returns the value.
// It is equivalent to reflect.ValueOf(p.AsIfaceOf(t))
export function (p: Pointer_1).as_value_of(t: reflect::Type) -> reflect::Value {
    return reflect::new_at(t, p.p)
}

// AsIfaceOf treats p as a pointer to an object of type t and returns the value.
// It is equivalent to p.AsValueOf(t).Interface()
export function (p: Pointer_1).as_iface_of(t: reflect::Type) -> any {
    return p.as_value_of(t).interface()
}

export function (p: Pointer_1).bool() -> &boolean {
    return (p.p as (&boolean))
}

export function (p: Pointer_1).bool_ptr() -> &&boolean {
    return (p.p as (&&boolean))
}

export function (p: Pointer_1).bool_slice() -> &[boolean] {
    return (p.p as (&[boolean]))
}

export function (p: Pointer_1).int32() -> &int32 {
    return (p.p as (&int32))
}

export function (p: Pointer_1).int32_ptr() -> &&int32 {
    return (p.p as (&&int32))
}

export function (p: Pointer_1).int32_slice() -> &[int32] {
    return (p.p as (&[int32]))
}

export function (p: Pointer_1).int64() -> &int64 {
    return (p.p as (&int64))
}

export function (p: Pointer_1).int64_ptr() -> &&int64 {
    return (p.p as (&&int64))
}

export function (p: Pointer_1).int64_slice() -> &[int64] {
    return (p.p as (&[int64]))
}

export function (p: Pointer_1).uint32() -> &uint32 {
    return (p.p as (&uint32))
}

export function (p: Pointer_1).uint32_ptr() -> &&uint32 {
    return (p.p as (&&uint32))
}

export function (p: Pointer_1).uint32_slice() -> &[uint32] {
    return (p.p as (&[uint32]))
}

export function (p: Pointer_1).uint64() -> &uint64 {
    return (p.p as (&uint64))
}

export function (p: Pointer_1).uint64_ptr() -> &&uint64 {
    return (p.p as (&&uint64))
}

export function (p: Pointer_1).uint64_slice() -> &[uint64] {
    return (p.p as (&[uint64]))
}

export function (p: Pointer_1).float32() -> &float32 {
    return (p.p as (&float32))
}

export function (p: Pointer_1).float32_ptr() -> &&float32 {
    return (p.p as (&&float32))
}

export function (p: Pointer_1).float32_slice() -> &[float32] {
    return (p.p as (&[float32]))
}

export function (p: Pointer_1).float64() -> &float {
    return (p.p as (&float))
}

export function (p: Pointer_1).float64_ptr() -> &&float {
    return (p.p as (&&float))
}

export function (p: Pointer_1).float64_slice() -> &[float] {
    return (p.p as (&[float]))
}

export function (p: Pointer_1).string() -> &string {
    return (p.p as (&string))
}

export function (p: Pointer_1).string_ptr() -> &&string {
    return (p.p as (&&string))
}

export function (p: Pointer_1).string_slice() -> &[string] {
    return (p.p as (&[string]))
}

export function (p: Pointer_1).bytes() -> &[byte] {
    return (p.p as (&[byte]))
}

export function (p: Pointer_1).bytes_ptr() -> &&[byte] {
    return (p.p as (&&[byte]))
}

export function (p: Pointer_1).bytes_slice() -> &[[byte]] {
    return (p.p as (&[[byte]]))
}

export function (p: Pointer_1).extensions() -> &{int32: ExtensionField} {
    return (p.p as (&{int32: ExtensionField}))
}

export function (p: Pointer_1).lazy_info_ptr() -> &&protolazy::XXX_lazyUnmarshalInfo {
    return (p.p as (&&protolazy::XXX_lazyUnmarshalInfo))
}

export function (p: Pointer_1).presence_info() -> Presence {
    return Presence { p: p.p }
}

export function (p: Pointer_1).elem() -> Pointer_1 {
    return Pointer_1 { p: *(p.p as (&unsafe::Pointer)) }
}

// PointerSlice loads []*T from p as a []pointer.
// The value returned is aliased with the original slice.
// This behavior differs from the implementation in pointer_reflect.go.
export function (p: Pointer_1).pointer_slice() -> [Pointer_1] {
    return *(p.p as (&[Pointer_1]))
}

// AppendPointerSlice appends v to p, which must be a []*T.
export function (p: Pointer_1).append_pointer_slice(v: Pointer_1) {
    *(p.p as (&[Pointer_1])) = (*(p.p as (&[Pointer_1]))).appending(v)
}

// SetPointer sets *p to v.
export function (p: Pointer_1).set_pointer(v: Pointer_1) {
    *(p.p as (&unsafe::Pointer)) = (v.p as (unsafe::Pointer))
}

function (p: Pointer_1).grow_bool_slice(add_cap: integer) {
    let sp = p.bool_slice()
    let mutable s = ([boolean])::with_capacity(add_cap + (*sp).length())
    s = s[..<(*sp).length()]
    s.copy_from(*sp)
    *sp = s
}

function (p: Pointer_1).grow_int32_slice(add_cap: integer) {
    let sp = p.int32_slice()
    let mutable s = ([int32])::with_capacity(add_cap + (*sp).length())
    s = s[..<(*sp).length()]
    s.copy_from(*sp)
    *sp = s
}

function (p: Pointer_1).grow_uint32_slice(add_cap: integer) {
    p.grow_int32_slice(add_cap)
}

function (p: Pointer_1).grow_float32_slice(add_cap: integer) {
    p.grow_int32_slice(add_cap)
}

function (p: Pointer_1).grow_int64_slice(add_cap: integer) {
    let sp = p.int64_slice()
    let mutable s = ([int64])::with_capacity(add_cap + (*sp).length())
    s = s[..<(*sp).length()]
    s.copy_from(*sp)
    *sp = s
}

function (p: Pointer_1).grow_uint64_slice(add_cap: integer) {
    p.grow_int64_slice(add_cap)
}

function (p: Pointer_1).grow_float64_slice(add_cap: integer) {
    p.grow_int64_slice(add_cap)
}

// Static check that MessageState does not exceed the size of a pointer.
const _ = ((unsafe::sizeof((nil as unsafe::Pointer)) - unsafe::sizeof(MessageState {})) as uint)

export function (self_recv: Export).message_state_of(p: Pointer) -> &MessageState_1 {
    return ((p as unsafe::Pointer) as (&MessageState_1))
}

function (ms: &MessageState_1).pointer() -> Pointer_1 {
    return Pointer_1 { p: (ms as unsafe::Pointer) }
}

function (ms: &MessageState_1).message_info() -> &MessageInfo {
    let mi = ms.load_message_info()
    if mi == nil {
        panic("invalid nil message info; this suggests memory corruption due to a race or shallow copy on the message struct")
    }
    return mi
}

export function (ms: &MessageState_1).load_message_info() -> &MessageInfo {
    return (atomic::load_pointer((((&ms.atomic_message_info) as unsafe::Pointer) as (&unsafe::Pointer))) as (&MessageInfo))
}

export function (ms: &MessageState_1).store_message_info(mi: &MessageInfo) {
    atomic::store_pointer((((&ms.atomic_message_info) as unsafe::Pointer) as (&unsafe::Pointer)), (mi as unsafe::Pointer))
}

struct AtomicNilMessage {
    p: unsafe::Pointer,
}

export function (m: &AtomicNilMessage).init(mi: &MessageInfo) -> &MessageReflectWrapper {
    {
        let p = atomic::load_pointer(&m.p)
        if p != nil {
            return (p as (&MessageReflectWrapper))
        }
    }
    let w = &MessageReflectWrapper { mi: mi }
    atomic::compare_and_swap_pointer(&m.p, nil, (w as (unsafe::Pointer)))
    return (atomic::load_pointer(&m.p) as (&MessageReflectWrapper))
}
