// Copyright 2016 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import encoding.binary

// NewUUID returns a Version 1 UUID based on the current NodeID and clock
// sequence, and the current time.  If the NodeID has not been set by SetNodeID
// or SetNodeInterface then it will be set automatically.  If the NodeID cannot
// be set NewUUID returns nil.  If clock sequence has not been set by
// SetClockSequence then it will be set automatically.  If GetTime fails to
// return the current NewUUID returns nil and an error.
//
// In most cases, New should be used.
export function new_uuid() -> (UUID, Error) {
    let uuid: UUID = ([byte; 16])::zero()
    let (now, seq, err) = get_time()
    if err != nil {
        return (uuid, err)
    }
    let time_low = ((now & 0xffffffff) as uint32)
    let time_mid = (((now >> 32) & 0xffff) as uint16)
    let mutable time_hi = (((now >> 48) & 0x0fff) as uint16)
    time_hi |= 0x1000
    binary::big_endian.put_uint32(uuid[0..], time_low)
    binary::big_endian.put_uint16(uuid[4..], time_mid)
    binary::big_endian.put_uint16(uuid[6..], time_hi)
    binary::big_endian.put_uint16(uuid[8..], seq)
    node_mu.lock()
    if node_id_1 == zero_id {
        set_node_interface_1("")
    }
    uuid[10..].copy_from(node_id_1[..])
    node_mu.unlock()
    return (uuid, nil)
}
