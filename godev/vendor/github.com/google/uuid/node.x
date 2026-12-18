// Copyright 2016 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import sync

let mutable node_mu: sync::Mutex
let mutable ifname: string
let mutable node_id_1: [byte; 6]
let mutable zero_id: [byte; 6]

// NodeInterface returns the name of the interface from which the NodeID was
// derived.  The interface "user" is returned if the NodeID was set by
// SetNodeID.
export function node_interface() -> string {
    defer node_mu.unlock()
    node_mu.lock()
    return ifname
}

// SetNodeInterface selects the hardware address to be used for Version 1 UUIDs.
// If name is "" then the first usable interface found will be used or a random
// Node ID will be generated.  If a named interface cannot be found then false
// is returned.
//
// SetNodeInterface never fails when name is "".
export function set_node_interface(name: string) -> boolean {
    defer node_mu.unlock()
    node_mu.lock()
    return set_node_interface_1(name)
}

function set_node_interface_1(name: string) -> boolean {
    let (iname, addr) = get_hardware_interface(name)
    if (iname != "") and (addr != nil) {
        ifname = iname
        node_id_1[..].copy_from(addr)
        return true
    }
    if name == "" {
        ifname = "random"
        random_bits(node_id_1[..])
        return true
    }
    return false
}

// NodeID returns a slice of a copy of the current Node ID, setting the Node ID
// if not already set.
export function node_id() -> [byte] {
    defer node_mu.unlock()
    node_mu.lock()
    if node_id_1 == zero_id {
        set_node_interface_1("")
    }
    let nid = node_id_1
    return nid[..]
}

// SetNodeID sets the Node ID to be used for Version 1 UUIDs.  The first 6 bytes
// of id are used.  If id is less than 6 bytes then false is returned and the
// Node ID is not set.
export function set_node_id(id: [byte]) -> boolean {
    if id.length() < 6 {
        return false
    }
    defer node_mu.unlock()
    node_mu.lock()
    node_id_1[..].copy_from(id)
    ifname = "user"
    return true
}

// NodeID returns the 6 byte node id encoded in uuid.  It returns nil if uuid is
// not valid.  The NodeID is only well defined for version 1 and 2 UUIDs.
export function (uuid: UUID).node_id() -> [byte] {
    let node: [byte; 6] = ([byte; 6])::zero()
    node[..].copy_from(uuid[10..])
    return node[..]
}
