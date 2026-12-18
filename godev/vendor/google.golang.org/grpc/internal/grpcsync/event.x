/*
 *
 * Copyright 2018 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package grpcsync implements additional synchronization primitives built upon
// the sync package.

module grpcsync

import sync.atomic

// Event represents a one-time event that may occur in the future.
export struct Event {
    fired: atomic::Bool,
    c: Channel<struct {}>,
}

// Fire causes e to complete.  It is safe to call multiple times, and
// concurrently.  It returns true iff this call to Fire caused the signaling
// channel returned by Done to close. If Fire returns false, it is possible
// the Done channel has not been closed yet.
export function (e: &Event).fire() -> boolean {
    if e.fired.compare_and_swap(false, true) {
        close(e.c)
        return true
    }
    return false
}

// Done returns a channel that will be closed when Fire is called.
export function (e: &Event).done() -> Channel<struct {}> {
    return e.c
}

// HasFired returns true if Fire has been called.
export function (e: &Event).has_fired() -> boolean {
    return e.fired.load()
}

// NewEvent returns a new, ready-to-use Event.
export function new_event() -> &Event {
    return &Event { c: Channel<struct {}>::new() }
}
