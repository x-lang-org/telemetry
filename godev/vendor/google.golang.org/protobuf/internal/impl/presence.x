// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import sync.atomic
import unsafe

// presenceSize represents the size of a presence set, which should be the largest index of the set+1
type PresenceSize = uint32

// presence is the internal representation of the bitmap array in a generated protobuf
struct Presence {
    export p: unsafe::Pointer `json:"P" xml:"P,xdefault"`,
}

function (p: Presence).to_elem(num: uint32) -> &uint32 {
    let mutable ret: &uint32 = nil
    _ = ret
    const BITS_PER_BYTE = 8
    const SIZ = unsafe::sizeof(*ret)
    let offset = ((num as uintptr) / (SIZ * BITS_PER_BYTE)) * SIZ
    return ((((p.p as uintptr) + offset) as unsafe::Pointer) as (&uint32))
}

// Present checks for the presence of a specific field number in a presence set.
export function (p: Presence).present(num: uint32) -> boolean {
    return Export {}.present(p.to_elem(num), num)
}

// SetPresent adds presence for a specific field number in a presence set.
export function (p: Presence).set_present(num: uint32, size: PresenceSize) {
    Export {}.set_present(p.to_elem(num), num, (size as uint32))
}

// SetPresentUnatomic adds presence for a specific field number in a presence set without using
// atomic operations. Only to be called during unmarshaling.
export function (p: Presence).set_present_unatomic(num: uint32, size: PresenceSize) {
    Export {}.set_present_non_atomic(p.to_elem(num), num, (size as uint32))
}

// ClearPresent removes presence for a specific field number in a presence set.
export function (p: Presence).clear_present(num: uint32) {
    Export {}.clear_present(p.to_elem(num), num)
}

// LoadPresenceCache (together with PresentInCache) allows for a
// cached version of checking for presence without re-reading the word
// for every field. It is optimized for efficiency and assumes no
// simltaneous mutation of the presence set (or at least does not have
// a problem with simultaneous mutation giving inconsistent results).
export function (p: Presence).load_presence_cache() -> uint32 {
    if p.p == nil {
        return 0
    }
    return atomic::load_uint32((p.p as (&uint32)))
}

// PresentInCache reads presence from a cached word in the presence
// bitmap. It caches up a new word if the bit is outside the
// word. This is for really fast iteration through bitmaps in cases
// where we either know that the bitmap will not be altered, or we
// don't care about inconsistencies caused by simultaneous writes.
export function (p: Presence).present_in_cache(num: uint32, cached_element: &uint32, current: &uint32) -> boolean {
    if (num / 32) != *cached_element {
        let o = ((num / 32) as uintptr) * unsafe::sizeof((0 as uint32))
        let q = ((((p.p as uintptr) + o) as unsafe::Pointer) as (&uint32))
        *current = atomic::load_uint32(q)
        *cached_element = num / 32
    }
    return (*current & (1 << (num % 32))) > 0
}

// AnyPresent checks if any field is marked as present in the bitmap.
export function (p: Presence).any_present(size: PresenceSize) -> boolean {
    let n = (((size + 31) / 32) as uintptr)
    {
        let mutable j = (0 as uintptr)
        while j < n {
            let o = j * unsafe::sizeof((0 as uint32))
            let q = ((((p.p as uintptr) + o) as unsafe::Pointer) as (&uint32))
            let b = atomic::load_uint32(q)
            if b > 0 {
                return true
            }
            j += 1
        }
    }
    return false
}

// toRaceDetectData finds the preceding RaceDetectHookData in a
// message by using pointer arithmetic. As the type of the presence
// set (bitmap) varies with the number of fields in the protobuf, we
// can not have a struct type containing the array and the
// RaceDetectHookData.  instead the RaceDetectHookData is placed
// immediately before the bitmap array, and we find it by walking
// backwards in the struct.
//
// This method is only called from the race-detect version of the code,
// so RaceDetectHookData is never an empty struct.
function (p: Presence).to_race_detect_data() -> &RaceDetectHookData {
    let template: struct { d: RaceDetectHookData, a: [uint32; 1] } = struct { d: RaceDetectHookData, a: [uint32; 1] } {}
    let o = ((((&template.a) as unsafe::Pointer) as uintptr) - (((&template.d) as unsafe::Pointer) as uintptr))
    return ((((p.p as uintptr) - o) as unsafe::Pointer) as (&RaceDetectHookData))
}

function atomic_load_shadow_presence(p: &&[byte]) -> &[byte] {
    return (atomic::load_pointer(((p as unsafe::Pointer) as (&unsafe::Pointer))) as (&[byte]))
}

function atomic_store_shadow_presence(p: &&[byte], v: &[byte]) {
    atomic::compare_and_swap_pointer(((p as unsafe::Pointer) as (&unsafe::Pointer)), nil, (v as unsafe::Pointer))
}

// findPointerToRaceDetectData finds the preceding RaceDetectHookData
// in a message by using pointer arithmetic. For the methods called
// directy from generated code, we don't have a pointer to the
// beginning of the presence set, but a pointer inside the array. As
// we know the index of the bit we're manipulating (num), we can
// calculate which element of the array ptr is pointing to. With that
// information we find the preceding RaceDetectHookData and can
// manipulate the shadow bitmap.
//
// This method is only called from the race-detect version of the
// code, so RaceDetectHookData is never an empty struct.
function find_pointer_to_race_detect_data(ptr: &uint32, num: uint32) -> &RaceDetectHookData {
    let template: struct { d: RaceDetectHookData, a: [uint32; 1] } = struct { d: RaceDetectHookData, a: [uint32; 1] } {}
    let o = ((((&template.a) as unsafe::Pointer) as uintptr) - (((&template.d) as unsafe::Pointer) as uintptr)) + (((num / 32) as uintptr) * unsafe::sizeof((0 as uint32)))
    return (((((ptr as unsafe::Pointer) as uintptr) - o) as unsafe::Pointer) as (&RaceDetectHookData))
}
