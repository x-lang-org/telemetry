// Copyright 2016 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import encoding.binary
import fmt
import os

// A Domain represents a Version 2 domain
export type Domain = byte

// Domain constants for DCE Security (Version 2) UUIDs.
export const PERSON = (0 as Domain)
export const GROUP = (1 as Domain)
export const ORG = (2 as Domain)

// NewDCESecurity returns a DCE Security (Version 2) UUID.
//
// The domain should be one of Person, Group or Org.
// On a POSIX system the id should be the users UID for the Person
// domain and the users GID for the Group.  The meaning of id for
// the domain Org or on non-POSIX systems is site defined.
//
// For a given domain/id pair the same token may be returned for up to
// 7 minutes and 10 seconds.
export function new_dce_security(domain: Domain, id: uint32) -> (UUID, Error) {
    let (mutable uuid, err) = new_uuid()
    if err == nil {
        uuid[6] = (uuid[6] & 0x0f) | 0x20
        uuid[9] = (domain as byte)
        binary::big_endian.put_uint32(uuid[0..], id)
    }
    return (uuid, err)
}

// NewDCEPerson returns a DCE Security (Version 2) UUID in the person
// domain with the id returned by os.Getuid.
//
//  NewDCESecurity(Person, uint32(os.Getuid()))
export function new_dce_person() -> (UUID, Error) {
    return new_dce_security(PERSON, (os::getuid() as uint32))
}

// NewDCEGroup returns a DCE Security (Version 2) UUID in the group
// domain with the id returned by os.Getgid.
//
//  NewDCESecurity(Group, uint32(os.Getgid()))
export function new_dce_group() -> (UUID, Error) {
    return new_dce_security(GROUP, (os::getgid() as uint32))
}

// Domain returns the domain for a Version 2 UUID.  Domains are only defined
// for Version 2 UUIDs.
export function (uuid: UUID).domain() -> Domain {
    return (uuid[9] as Domain)
}

// ID returns the id for a Version 2 UUID. IDs are only defined for Version 2
// UUIDs.
export function (uuid: UUID).id() -> uint32 {
    return binary::big_endian.uint32(uuid[0..<4])
}

export function (d: Domain).string() -> string {
    when d is {
        PERSON => {
            return "Person"
        }
        GROUP => {
            return "Group"
        }
        ORG => {
            return "Org"
        }
    }
    return fmt::sprintf("Domain%d", (d as integer))
}
