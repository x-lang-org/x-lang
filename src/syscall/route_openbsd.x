// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/route_openbsd.go
module syscall

import unsafe

function (any_val: &AnyMessage).to_routing_message(b: [byte]) -> RoutingMessage {
    when any_val.type is {
        RTM_ADD | RTM_DELETE | RTM_CHANGE | RTM_GET | RTM_LOSING | RTM_REDIRECT | RTM_MISS | RTM_LOCK | RTM_RESOLVE => {
            let mutable p = any_val as unsafe::Pointer as &RouteMessage
            p.header.addrs &= RTA_DST | RTA_GATEWAY | RTA_NETMASK | RTA_GENMASK | RTA_IFA | RTA_IFP | RTA_BRD | RTA_AUTHOR | RTA_SRC | RTA_SRCMASK
            return &RouteMessage { header: p.header, data: b[p.header.hdrlen..<any_val.msglen] }
        }
        RTM_IFINFO => {
            let p = any_val as unsafe::Pointer as &InterfaceMessage
            return &InterfaceMessage { header: p.header, data: b[p.header.hdrlen..<any_val.msglen] }
        }
        RTM_IFANNOUNCE => {
            let p = any_val as unsafe::Pointer as &InterfaceAnnounceMessage
            return &InterfaceAnnounceMessage { header: p.header }
        }
        RTM_NEWADDR | RTM_DELADDR => {
            let p = any_val as unsafe::Pointer as &InterfaceAddrMessage
            return &InterfaceAddrMessage { header: p.header, data: b[p.header.hdrlen..<any_val.msglen] }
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
