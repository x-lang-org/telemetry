// Code created by gotmpl. DO NOT MODIFY.
// source: internal/shared/semconvutil/netconv.go.tmpl

// Copyright The OpenTelemetry Authors
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module semconvutil

import net
import strconv
import strings
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv

// NetTransport returns a trace attribute describing the transport protocol of the
// passed network. See the net.Dial for information about acceptable network
// values.
export function net_transport(network: string) -> attribute::KeyValue {
    return nc.transport(network)
}

// NetClient returns trace attributes for a client network connection to address.
// See net.Dial for information about acceptable address values, address should
// be the same as the one used to create conn. If conn is nil, only network
// peer attributes will be returned that describe address. Otherwise, the
// socket level information about conn will also be included.
export function net_client(address: string, conn: net::Conn) -> [attribute::KeyValue] {
    return nc.client(address, conn)
}

// NetServer returns trace attributes for a network listener listening at address.
// See net.Listen for information about acceptable address values, address
// should be the same as the one used to create ln. If ln is nil, only network
// host attributes will be returned that describe address. Otherwise, the
// socket level information about ln will also be included.
export function net_server(address: string, ln: net::Listener) -> [attribute::KeyValue] {
    return nc.server(address, ln)
}

// netConv are the network semantic convention attributes defined for a version
// of the OpenTelemetry specification.
struct NetConv {
    export net_host_name_key: attribute::Key `json:"NetHostNameKey" xml:"NetHostNameKey,xdefault"`,
    export net_host_port_key: attribute::Key `json:"NetHostPortKey" xml:"NetHostPortKey,xdefault"`,
    export net_peer_name_key: attribute::Key `json:"NetPeerNameKey" xml:"NetPeerNameKey,xdefault"`,
    export net_peer_port_key: attribute::Key `json:"NetPeerPortKey" xml:"NetPeerPortKey,xdefault"`,
    export net_sock_family_key: attribute::Key `json:"NetSockFamilyKey" xml:"NetSockFamilyKey,xdefault"`,
    export net_sock_peer_addr_key: attribute::Key `json:"NetSockPeerAddrKey" xml:"NetSockPeerAddrKey,xdefault"`,
    export net_sock_peer_port_key: attribute::Key `json:"NetSockPeerPortKey" xml:"NetSockPeerPortKey,xdefault"`,
    export net_sock_host_addr_key: attribute::Key `json:"NetSockHostAddrKey" xml:"NetSockHostAddrKey,xdefault"`,
    export net_sock_host_port_key: attribute::Key `json:"NetSockHostPortKey" xml:"NetSockHostPortKey,xdefault"`,
    export net_transport_other: attribute::KeyValue `json:"NetTransportOther" xml:"NetTransportOther,xdefault"`,
    export net_transport_tcp: attribute::KeyValue `json:"NetTransportTCP" xml:"NetTransportTCP,xdefault"`,
    export net_transport_udp: attribute::KeyValue `json:"NetTransportUDP" xml:"NetTransportUDP,xdefault"`,
    export net_transport_in_proc: attribute::KeyValue `json:"NetTransportInProc" xml:"NetTransportInProc,xdefault"`,
}

let nc = &NetConv { net_host_name_key: semconv::NET_HOST_NAME_KEY, net_host_port_key: semconv::NET_HOST_PORT_KEY, net_peer_name_key: semconv::NET_PEER_NAME_KEY, net_peer_port_key: semconv::NET_PEER_PORT_KEY, net_sock_family_key: semconv::NET_SOCK_FAMILY_KEY, net_sock_peer_addr_key: semconv::NET_SOCK_PEER_ADDR_KEY, net_sock_peer_port_key: semconv::NET_SOCK_PEER_PORT_KEY, net_sock_host_addr_key: semconv::NET_SOCK_HOST_ADDR_KEY, net_sock_host_port_key: semconv::NET_SOCK_HOST_PORT_KEY, net_transport_other: semconv::net_transport_other, net_transport_tcp: semconv::net_transport_tcp, net_transport_udp: semconv::net_transport_udp, net_transport_in_proc: semconv::net_transport_in_proc }

export function (c: &NetConv).transport(network: string) -> attribute::KeyValue {
    when network is {
        "tcp" | "tcp4" | "tcp6" => {
            return c.net_transport_tcp
        }
        "udp" | "udp4" | "udp6" => {
            return c.net_transport_udp
        }
        "unix" | "unixgram" | "unixpacket" => {
            return c.net_transport_in_proc
        }
        _ => {
            return c.net_transport_other
        }
    }
}

// Host returns attributes for a network host address.
export function (c: &NetConv).host(address: string) -> [attribute::KeyValue] {
    let (h, p) = split_host_port(address)
    let mutable n: integer = 0
    if h != "" {
        n += 1
        if p > 0 {
            n += 1
        }
    }
    if n == 0 {
        return nil
    }
    let mutable attrs = ([attribute::KeyValue])::with_capacity(n)
    attrs = attrs.appending(c.host_name(h))
    if p > 0 {
        attrs = attrs.appending(c.host_port((p as integer)))
    }
    return attrs
}

// Server returns attributes for a network listener listening at address. See
// net.Listen for information about acceptable address values, address should
// be the same as the one used to create ln. If ln is nil, only network host
// attributes will be returned that describe address. Otherwise, the socket
// level information about ln will also be included.
export function (c: &NetConv).server(address: string, ln: net::Listener) -> [attribute::KeyValue] {
    if ln == nil {
        return c.host(address)
    }
    let l_addr = ln.addr()
    if l_addr == nil {
        return c.host(address)
    }
    let (host_name, host_port) = split_host_port(address)
    let (sock_host_addr, sock_host_port) = split_host_port(l_addr.string())
    let network = l_addr.network()
    let sock_family = family(network, sock_host_addr)
    let mutable n = non_zero_str(host_name, network, sock_host_addr, sock_family)
    n += positive_int(host_port, sock_host_port)
    let mutable attr = ([attribute::KeyValue])::with_capacity(n)
    if host_name != "" {
        attr = attr.appending(c.host_name(host_name))
        if host_port > 0 {
            attr = attr.appending(c.host_port(host_port))
        }
    }
    if network != "" {
        attr = attr.appending(c.transport(network))
    }
    if sock_family != "" {
        attr = attr.appending(c.net_sock_family_key.string(sock_family))
    }
    if sock_host_addr != "" {
        attr = attr.appending(c.net_sock_host_addr_key.string(sock_host_addr))
        if sock_host_port > 0 {
            attr = attr.appending(c.net_sock_host_port_key.int(sock_host_port))
        }
    }
    return attr
}

export function (c: &NetConv).host_name(name: string) -> attribute::KeyValue {
    return c.net_host_name_key.string(name)
}

export function (c: &NetConv).host_port(port: integer) -> attribute::KeyValue {
    return c.net_host_port_key.int(port)
}

// Client returns attributes for a client network connection to address. See
// net.Dial for information about acceptable address values, address should be
// the same as the one used to create conn. If conn is nil, only network peer
// attributes will be returned that describe address. Otherwise, the socket
// level information about conn will also be included.
export function (c: &NetConv).client(address: string, conn: net::Conn) -> [attribute::KeyValue] {
    if conn == nil {
        return c.peer(address)
    }
    let (l_addr, r_addr) = (conn.local_addr(), conn.remote_addr())
    let mutable network: string = ""
    when {
        (l_addr != nil) => {
            network = l_addr.network()
        }
        (r_addr != nil) => {
            network = r_addr.network()
        }
        _ => {
            return c.peer(address)
        }
    }
    let (peer_name, peer_port) = split_host_port(address)
    let mutable sock_family: string = ""
    let mutable sock_peer_addr: string = ""
    let mutable sock_peer_port: integer = 0
    let mutable sock_host_addr: string = ""
    let mutable sock_host_port: integer = 0
    if l_addr != nil {
        (sock_host_addr, sock_host_port) = split_host_port(l_addr.string())
    }
    if r_addr != nil {
        (sock_peer_addr, sock_peer_port) = split_host_port(r_addr.string())
    }
    when {
        (sock_host_addr != "") => {
            sock_family = family(network, sock_host_addr)
        }
        (sock_peer_addr != "") => {
            sock_family = family(network, sock_peer_addr)
        }
    }
    let mutable n = non_zero_str(peer_name, network, sock_peer_addr, sock_host_addr, sock_family)
    n += positive_int(peer_port, sock_peer_port, sock_host_port)
    let mutable attr = ([attribute::KeyValue])::with_capacity(n)
    if peer_name != "" {
        attr = attr.appending(c.peer_name(peer_name))
        if peer_port > 0 {
            attr = attr.appending(c.peer_port(peer_port))
        }
    }
    if network != "" {
        attr = attr.appending(c.transport(network))
    }
    if sock_family != "" {
        attr = attr.appending(c.net_sock_family_key.string(sock_family))
    }
    if sock_peer_addr != "" {
        attr = attr.appending(c.net_sock_peer_addr_key.string(sock_peer_addr))
        if sock_peer_port > 0 {
            attr = attr.appending(c.net_sock_peer_port_key.int(sock_peer_port))
        }
    }
    if sock_host_addr != "" {
        attr = attr.appending(c.net_sock_host_addr_key.string(sock_host_addr))
        if sock_host_port > 0 {
            attr = attr.appending(c.net_sock_host_port_key.int(sock_host_port))
        }
    }
    return attr
}

function family(network: string, address: string) -> string {
    when network is {
        "unix" | "unixgram" | "unixpacket" => {
            return "unix"
        }
        _ => {
            {
                let ip = net::parse_ip(address)
                if ip != nil {
                    if ip.to4() == nil {
                        return "inet6"
                    }
                    return "inet"
                }
            }
        }
    }
    return ""
}

function non_zero_str(strs: [string]...) -> integer {
    let mutable n: integer = 0
    for str in strs {
        if str != "" {
            n += 1
        }
    }
    return n
}

function positive_int(ints: [integer]...) -> integer {
    let mutable n: integer = 0
    for i in ints {
        if i > 0 {
            n += 1
        }
    }
    return n
}

// Peer returns attributes for a network peer address.
export function (c: &NetConv).peer(address: string) -> [attribute::KeyValue] {
    let (h, p) = split_host_port(address)
    let mutable n: integer = 0
    if h != "" {
        n += 1
        if p > 0 {
            n += 1
        }
    }
    if n == 0 {
        return nil
    }
    let mutable attrs = ([attribute::KeyValue])::with_capacity(n)
    attrs = attrs.appending(c.peer_name(h))
    if p > 0 {
        attrs = attrs.appending(c.peer_port((p as integer)))
    }
    return attrs
}

export function (c: &NetConv).peer_name(name: string) -> attribute::KeyValue {
    return c.net_peer_name_key.string(name)
}

export function (c: &NetConv).peer_port(port: integer) -> attribute::KeyValue {
    return c.net_peer_port_key.int(port)
}

export function (c: &NetConv).sock_peer_addr(addr: string) -> attribute::KeyValue {
    return c.net_sock_peer_addr_key.string(addr)
}

export function (c: &NetConv).sock_peer_port(port: integer) -> attribute::KeyValue {
    return c.net_sock_peer_port_key.int(port)
}

// splitHostPort splits a network address hostport of the form "host",
// "host%zone", "[host]", "[host%zone], "host:port", "host%zone:port",
// "[host]:port", "[host%zone]:port", or ":port" into host or host%zone and
// port.
//
// An empty host is returned if it is not provided or unparsable. A negative
// port is returned if it is not provided or unparsable.
function split_host_port(hostport: string) -> (string, integer) {
    let mutable host: string = ""
    _ = host
    let mutable port: integer = 0
    _ = port
    port = -1
    if strings::has_prefix(hostport, "[") {
        let addr_end = strings::last_index(hostport, "]")
        if addr_end < 0 {
            return (host, port)
        }
        {
            let i = strings::last_index(hostport[addr_end..], ":")
            if i < 0 {
                host = hostport[1..<addr_end]
                return (host, port)
            }
        }
    } else {
        {
            let i_1 = strings::last_index(hostport, ":")
            if i_1 < 0 {
                host = hostport
                return (host, port)
            }
        }
    }
    let (_tmp, p_str, mutable err) = net::split_host_port(hostport)
    host = _tmp
    if err != nil {
        return (host, port)
    }
    let (p, _tmp_1) = strconv::parse_uint(p_str, 10, 16)
    err = _tmp_1
    if err != nil {
        return (host, port)
    }
    return (host, (p as integer))
}
