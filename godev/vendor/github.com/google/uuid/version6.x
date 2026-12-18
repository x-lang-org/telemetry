// Copyright 2023 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import encoding.binary

// UUID version 6 is a field-compatible version of UUIDv1, reordered for improved DB locality.
// It is expected that UUIDv6 will primarily be used in contexts where there are existing v1 UUIDs.
// Systems that do not involve legacy UUIDv1 SHOULD consider using UUIDv7 instead.
//
// see https://datatracker.ietf.org/doc/html/draft-peabody-dispatch-new-uuid-format-03#uuidv6
//
// NewV6 returns a Version 6 UUID based on the current NodeID and clock
// sequence, and the current time. If the NodeID has not been set by SetNodeID
// or SetNodeInterface then it will be set automatically. If the NodeID cannot
// be set NewV6 set NodeID is random bits automatically . If clock sequence has not been set by
// SetClockSequence then it will be set automatically. If GetTime fails to
// return the current NewV6 returns Nil and an error.
export function new_v6() -> (UUID, Error) {
    let mutable uuid: UUID = ([byte; 16])::zero()
    let (now, seq, err) = get_time()
    if err != nil {
        return (uuid, err)
    }
    binary::big_endian.put_uint64(uuid[0..], (now as uint64))
    binary::big_endian.put_uint16(uuid[8..], seq)
    uuid[6] = 0x60 | (uuid[6] & 0x0F)
    uuid[8] = 0x80 | (uuid[8] & 0x3F)
    node_mu.lock()
    if node_id_1 == zero_id {
        set_node_interface_1("")
    }
    uuid[10..].copy_from(node_id_1[..])
    node_mu.unlock()
    return (uuid, nil)
}
