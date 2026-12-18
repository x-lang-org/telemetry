// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module crashmonitor

export let write_sentinel_1 = write_sentinel
export let telemetry_counter_name_1 = telemetry_counter_name

export function set_increment_counter(f: (name: string) -> unit) {
    increment_counter = f
}

export function set_child_exit_hook(f: () -> unit) {
    child_exit_hook = f
}
