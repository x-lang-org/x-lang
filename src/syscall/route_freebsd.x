// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/route_freebsd.go
module syscall

import unsafe

function init() {
    let (conf, _) = sysctl("kern.conftxt")
    {
        let mutable i = 0
        let mutable j = 0
        while j < conf.length() {
            if conf[j] != '\n' {
                j += 1
                continue
            }
            let mutable s = conf[i..<j]
            i = j + 1
            if s.length() > "machine".length() and s[..<"machine".length()] == "machine" {
                s = s["machine".length()..]
                {
                    let mutable k = 0
                    while k < s.length() {
                        if s[k] == ' ' or s[k] == '\t' {
                            s = s[1..]
                        }
                        break
                        k += 1
                    }
                }
                freebsd_conf_arch = s
                break
            }
            j += 1
        }
    }
}

function (mutable any_val: &AnyMessage).to_routing_message(b: [byte]) -> RoutingMessage {
    when any_val.type is {
        RTM_ADD | RTM_DELETE | RTM_CHANGE | RTM_GET | RTM_LOSING | RTM_REDIRECT | RTM_MISS | RTM_LOCK | RTM_RESOLVE => {
            return any_val.parse_route_message(b)
        }
        RTM_IFINFO => {
            return any_val.parse_interface_message(b)
        }
        RTM_IFANNOUNCE => {
            let p = any_val as unsafe::Pointer as &InterfaceAnnounceMessage
            return &InterfaceAnnounceMessage { header: p.header }
        }
        RTM_NEWADDR | RTM_DELADDR => {
            let p = any_val as unsafe::Pointer as &InterfaceAddrMessage
            return &InterfaceAddrMessage { header: p.header, data: b[SIZEOF_IFA_MSGHDR..<any_val.msglen] }
        }
        RTM_NEWMADDR | RTM_DELMADDR => {
            let p = any_val as unsafe::Pointer as &InterfaceMulticastAddrMessage
            return &InterfaceMulticastAddrMessage { header: p.header, data: b[SIZEOF_IFMA_MSGHDR..<any_val.msglen] }
        }
    }
    return nil
}

// InterfaceAnnounceMessage represents a routing message containing
// network interface arrival and departure information.
// Deprecated: Use golang.org/x/net/route instead.
export struct InterfaceAnnounceMessage {
    export header: IfAnnounceMsghdr,
}

function (m: &InterfaceAnnounceMessage).sockaddr() -> ([Sockaddr], Error) {
    return (nil, nil)
}

// InterfaceMulticastAddrMessage represents a routing message
// containing network interface address entries.
// Deprecated: Use golang.org/x/net/route instead.
export struct InterfaceMulticastAddrMessage {
    export header: IfmaMsghdr,
    export data: [byte],
}

function (m: &InterfaceMulticastAddrMessage).sockaddr() -> ([Sockaddr], Error) {
    let mutable sas: [Sockaddr; RTAX_MAX] = ([Sockaddr; 8])::zero()
    let mutable b = m.data[..]
    {
        let mutable i = 0 as uint
        while i < RTAX_MAX and b.length() >= min_routing_sockaddr_len {
            if m.header.addrs & (1 << i) == 0 {
                i += 1
                continue
            }
            let rsa = (&b[0]) as unsafe::Pointer as &RawSockaddr
            when rsa.family is {
                AF_LINK => {
                    let (sa, err) = parse_sockaddr_link(b)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(rsa.len as integer)..]
                }
                AF_INET | AF_INET6 => {
                    let (sa, err) = parse_sockaddr_inet(b, rsa.family)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(rsa.len as integer)..]
                }
                _ => {
                    let (sa, l, err) = parse_link_layer_addr(b)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[l..]
                }
            }
            i += 1
        }
    }
    return (sas[..], nil)
}
