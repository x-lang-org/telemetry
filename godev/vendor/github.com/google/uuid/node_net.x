// Copyright 2017 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !js

module uuid

import net

let mutable interfaces: [net::Interface]

// getHardwareInterface returns the name and hardware address of interface name.
// If name is "" then the name and hardware address of one of the system's
// interfaces is returned.  If no interfaces are found (name does not exist or
// there are no interfaces) then "", nil is returned.
//
// Only addresses of at least 6 bytes are returned.
function get_hardware_interface(name: string) -> (string, [byte]) {
    if interfaces == nil {
        let mutable err: Error = nil
        (interfaces, err) = net::interfaces()
        if err != nil {
            return ("", nil)
        }
    }
    for ifs in interfaces {
        if (ifs.hardware_addr.length() >= 6) and ((name == "") or (name == ifs.name)) {
            return (ifs.name, ifs.hardware_addr)
        }
    }
    return ("", nil)
}
