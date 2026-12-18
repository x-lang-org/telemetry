// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build race

module impl

// When running under race detector, we add a presence map of bytes, that we can access
// in the hook functions so that we trigger the race detection whenever we have concurrent
// Read-Writes or Write-Writes. The race detector does not otherwise detect invalid concurrent
// access to lazy fields as all updates of bitmaps and pointers are done using atomic operations.
export struct RaceDetectHookData {
    shadow_presence: &[byte],
}

// Hooks for presence bitmap operations that allocate, read and write the shadowPresence
// using non-atomic operations.
function (data: &RaceDetectHookData).race_detect_hook_alloc(size: PresenceSize) {
    let sp = ([byte])::with_length(size)
    atomic_store_shadow_presence(&data.shadow_presence, &sp)
}

function (p: Presence).race_detect_hook_present(num: uint32) {
    let data = p.to_race_detect_data()
    if data == nil {
        return
    }
    let sp = atomic_load_shadow_presence(&data.shadow_presence)
    if sp != nil {
        _ = (*sp)[num]
    }
}

function (p: Presence).race_detect_hook_set_present(num: uint32, size: PresenceSize) {
    let data = p.to_race_detect_data()
    if data == nil {
        return
    }
    let mutable sp = atomic_load_shadow_presence(&data.shadow_presence)
    if sp == nil {
        data.race_detect_hook_alloc(size)
        sp = atomic_load_shadow_presence(&data.shadow_presence)
    }
    (*sp)[num] = 1
}

function (p: Presence).race_detect_hook_clear_present(num: uint32) {
    let data = p.to_race_detect_data()
    if data == nil {
        return
    }
    let sp = atomic_load_shadow_presence(&data.shadow_presence)
    if sp != nil {
        (*sp)[num] = 0
    }
}

// raceDetectHookAllocAndCopy allocates a new shadowPresence slice at lazy and copies
// shadowPresence bytes from src to lazy.
function (p: Presence).race_detect_hook_alloc_and_copy(q: Presence) {
    let s_data = q.to_race_detect_data()
    let d_data = p.to_race_detect_data()
    if s_data == nil {
        return
    }
    let src_sp = atomic_load_shadow_presence(&s_data.shadow_presence)
    if src_sp == nil {
        atomic_store_shadow_presence(&d_data.shadow_presence, nil)
        return
    }
    let n = (*src_sp).length()
    let mutable d_slice = ([byte])::with_length(n)
    atomic_store_shadow_presence(&d_data.shadow_presence, &d_slice)
    {
        let mutable i = 0
        while i < n {
            d_slice[i] = (*src_sp)[i]
            i += 1
        }
    }
}

// raceDetectHookPresent is called by the generated file interface
// (*proto.internalFuncs) Present to optionally read an unprotected
// shadow bitmap when race detection is enabled. In regular code it is
// a noop.
function race_detect_hook_present(field: &uint32, num: uint32) {
    let data = find_pointer_to_race_detect_data(field, num)
    if data == nil {
        return
    }
    let sp = atomic_load_shadow_presence(&data.shadow_presence)
    if sp != nil {
        _ = (*sp)[num]
    }
}

// raceDetectHookSetPresent is called by the generated file interface
// (*proto.internalFuncs) SetPresent to optionally write an unprotected
// shadow bitmap when race detection is enabled. In regular code it is
// a noop.
function race_detect_hook_set_present(field: &uint32, num: uint32, size: PresenceSize) {
    let data = find_pointer_to_race_detect_data(field, num)
    if data == nil {
        return
    }
    let mutable sp = atomic_load_shadow_presence(&data.shadow_presence)
    if sp == nil {
        data.race_detect_hook_alloc(size)
        sp = atomic_load_shadow_presence(&data.shadow_presence)
    }
    (*sp)[num] = 1
}

// raceDetectHookClearPresent is called by the generated file interface
// (*proto.internalFuncs) ClearPresent to optionally write an unprotected
// shadow bitmap when race detection is enabled. In regular code it is
// a noop.
function race_detect_hook_clear_present(field: &uint32, num: uint32) {
    let data = find_pointer_to_race_detect_data(field, num)
    if data == nil {
        return
    }
    let sp = atomic_load_shadow_presence(&data.shadow_presence)
    if sp != nil {
        (*sp)[num] = 0
    }
}
