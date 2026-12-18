// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !race

module impl

// There is no additional data as we're not running under race detector.
export struct RaceDetectHookData {
}

// Empty stubs for when not using the race detector. Calls to these from index.go should be optimized away.
function (self_recv: Presence).race_detect_hook_present(num: uint32) {
}

function (self_recv: Presence).race_detect_hook_set_present(num: uint32, size: PresenceSize) {
}

function (self_recv: Presence).race_detect_hook_clear_present(num: uint32) {
}

function (self_recv: Presence).race_detect_hook_alloc_and_copy(src: Presence) {
}

// raceDetectHookPresent is called by the generated file interface
// (*proto.internalFuncs) Present to optionally read an unprotected
// shadow bitmap when race detection is enabled. In regular code it is
// a noop.
function race_detect_hook_present(field: &uint32, num: uint32) {
}

// raceDetectHookSetPresent is called by the generated file interface
// (*proto.internalFuncs) SetPresent to optionally write an unprotected
// shadow bitmap when race detection is enabled. In regular code it is
// a noop.
function race_detect_hook_set_present(field: &uint32, num: uint32, size: PresenceSize) {
}

// raceDetectHookClearPresent is called by the generated file interface
// (*proto.internalFuncs) ClearPresent to optionally write an unprotected
// shadow bitmap when race detection is enabled. In regular code it is
// a noop.
function race_detect_hook_clear_present(field: &uint32, num: uint32) {
}
