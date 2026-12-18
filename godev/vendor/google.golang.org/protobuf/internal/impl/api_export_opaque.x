// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import strconv
import sync.atomic
import unsafe
import "google.golang.org/protobuf/reflect/protoreflect"

export function (self_recv: Export).unmarshal_field(msg: any, field_num: int32) {
    unmarshal_field(assert_as<protoreflect::ProtoMessage>(msg).proto_reflect(), (field_num as protoreflect::FieldNumber))
}

// Present checks the presence set for a certain field number (zero
// based, ordered by appearance in original proto file). part is
// a pointer to the correct element in the bitmask array, num is the
// field number unaltered.  Example (field number 70 -> part =
// &m.XXX_presence[1], num = 70)
export function (self_recv: Export).present(part: &uint32, num: uint32) -> boolean {
    race_detect_hook_present(part, num)
    return (atomic::load_uint32(part) & (1 << (num % 32))) > 0
}

// SetPresent adds a field to the presence set. part is a pointer to
// the relevant element in the array and num is the field number
// unaltered.  size is the number of fields in the protocol
// buffer.
export function (self_recv: Export).set_present(part: &uint32, num: uint32, size: uint32) {
    race_detect_hook_set_present(part, num, (size as PresenceSize))
    loop {
        let old = atomic::load_uint32(part)
        if atomic::compare_and_swap_uint32(part, old, old | (1 << (num % 32))) {
            return
        }
    }
}

// SetPresentNonAtomic is like SetPresent, but operates non-atomically.
// It is meant for use by builder methods, where the message is known not
// to be accessible yet by other goroutines.
export function (self_recv: Export).set_present_non_atomic(part: &uint32, num: uint32, size: uint32) {
    race_detect_hook_set_present(part, num, (size as PresenceSize))
    *part |= 1 << (num % 32)
}

// ClearPresence removes a field from the presence set. part is a
// pointer to the relevant element in the presence array and num is
// the field number unaltered.
export function (self_recv: Export).clear_present(part: &uint32, num: uint32) {
    race_detect_hook_clear_present(part, num)
    loop {
        let old = atomic::load_uint32(part)
        if atomic::compare_and_swap_uint32(part, old, old & ~(1 << (num % 32))) {
            return
        }
    }
}

// interfaceToPointer takes a pointer to an empty interface whose value is a
// pointer type, and converts it into a "pointer" that points to the same
// target
function interface_to_pointer(i: &any) -> Pointer_1 {
    return Pointer_1 { p: ((i as unsafe::Pointer) as (&[unsafe::Pointer; 2]))[1] }
}

function (p: Pointer_1).atomic_get_pointer_1() -> Pointer_1 {
    return Pointer_1 { p: atomic::load_pointer((p.p as (&unsafe::Pointer))) }
}

function (p: Pointer_1).atomic_set_pointer_1(q: Pointer_1) {
    atomic::store_pointer((p.p as (&unsafe::Pointer)), q.p)
}

// AtomicCheckPointerIsNil takes an interface (which is a pointer to a
// pointer) and returns true if the pointed-to pointer is nil (using an
// atomic load).  This function is inlineable and, on x86, just becomes a
// simple load and compare.
export function (self_recv: Export).atomic_check_pointer_is_nil(ptr: any) -> boolean {
    return interface_to_pointer(&ptr).atomic_get_pointer_1().is_nil()
}

// AtomicSetPointer takes two interfaces (first is a pointer to a pointer,
// second is a pointer) and atomically sets the second pointer into location
// referenced by first pointer.  Unfortunately, atomicSetPointer() does not inline
// (even on x86), so this does not become a simple store on x86.
export function (self_recv: Export).atomic_set_pointer(dst_ptr: any, val_ptr: any) {
    interface_to_pointer(&dst_ptr).atomic_set_pointer_1(interface_to_pointer(&val_ptr))
}

// AtomicLoadPointer loads the pointer at the location pointed at by src,
// and stores that pointer value into the location pointed at by dst.
export function (self_recv: Export).atomic_load_pointer(ptr: Pointer, dst: Pointer) {
    *((dst as unsafe::Pointer) as (&unsafe::Pointer)) = atomic::load_pointer(((ptr as unsafe::Pointer) as (&unsafe::Pointer)))
}

// AtomicInitializePointer makes ptr and dst point to the same value.
//
// If *ptr is a nil pointer, it sets *ptr = *dst.
//
// If *ptr is a non-nil pointer, it sets *dst = *ptr.
export function (self_recv: Export).atomic_initialize_pointer(ptr: Pointer, dst: Pointer) {
    if not atomic::compare_and_swap_pointer((ptr as (&unsafe::Pointer)), (nil as unsafe::Pointer), *(dst as (&unsafe::Pointer))) {
        *((dst as unsafe::Pointer) as (&unsafe::Pointer)) = atomic::load_pointer(((ptr as unsafe::Pointer) as (&unsafe::Pointer)))
    }
}

// MessageFieldStringOf returns the field formatted as a string,
// either as the field name if resolvable otherwise as a decimal string.
export function (self_recv: Export).message_field_string_of(md: protoreflect::MessageDescriptor, n: protoreflect::FieldNumber) -> string {
    let fd = md.fields().by_number(n)
    if fd != nil {
        return (fd.name() as string)
    }
    return strconv::itoa((n as integer))
}
