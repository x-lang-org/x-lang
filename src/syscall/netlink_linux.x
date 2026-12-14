// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Netlink sockets and messages

// Translated from go1.27.5 src/syscall/netlink_linux.go
module syscall

import sync as sync_pkg
import unsafe

//go:linkname nlm_align_of syscall.nlmAlignOf
// Round the length of a netlink message up to align it properly.
function nlm_align_of(msglen: integer) -> integer {
    return (msglen + NLMSG_ALIGNTO - 1) & ~(NLMSG_ALIGNTO - 1)
}

//go:linkname rta_align_of syscall.rtaAlignOf
// Round the length of a netlink route attribute up to align it
// properly.
function rta_align_of(attrlen: integer) -> integer {
    return (attrlen + RTA_ALIGNTO - 1) & ~(RTA_ALIGNTO - 1)
}

// NetlinkRouteRequest represents a request message to receive routing
// and link states from the kernel.
export struct NetlinkRouteRequest {
    export header: NlMsghdr,
    export data: RtGenmsg,
}

function (rr: &NetlinkRouteRequest).to_wire_format() -> [byte] {
    let mutable b = ([byte])::with_length(rr.header.len)
    *((&b[0..<4][0]) as unsafe::Pointer as &uint32) = rr.header.len
    *((&b[4..<6][0]) as unsafe::Pointer as &uint16) = rr.header.type
    *((&b[6..<8][0]) as unsafe::Pointer as &uint16) = rr.header.flags
    *((&b[8..<12][0]) as unsafe::Pointer as &uint32) = rr.header.seq
    *((&b[12..<16][0]) as unsafe::Pointer as &uint32) = rr.header.pid
    b[16] = rr.data.family
    return b
}

//go:linkname new_netlink_route_request syscall.newNetlinkRouteRequest
function new_netlink_route_request(proto: integer, seq: integer, family: integer) -> [byte] {
    let mutable rr = &NetlinkRouteRequest {}
    rr.header.len = (NLMSG_HDRLEN + SIZEOF_RT_GENMSG) as uint32
    rr.header.type = proto as uint16
    rr.header.flags = NLM_F_DUMP | NLM_F_REQUEST
    rr.header.seq = seq as uint32
    rr.data.family = family as uint8
    return rr.to_wire_format()
}

//go:linkname page_buf_pool syscall.pageBufPool
let mutable page_buf_pool = &sync_pkg::Pool { new: function() -> any {
    let mutable b = ([byte])::with_length(getpagesize())
    return &b
} }

//go:linkname netlink_rib syscall.NetlinkRIB
// netlink_rib returns routing information base, as known as RIB, which
// consists of network facility information, states and parameters.
export function netlink_rib(proto: integer, family: integer) -> ([byte], Error) {
    let (s, mutable err) = socket(AF_NETLINK, SOCK_RAW | SOCK_CLOEXEC, NETLINK_ROUTE)
    if err != nil {
        return (nil, err)
    }
    defer close(s)
    let sa = &SockaddrNetlink { family: AF_NETLINK }
    {
        let err = bind(s, sa)
        if err != nil {
            return (nil, err)
        }
    }
    let wb = new_netlink_route_request(proto, 1, family)
    {
        let err = sendto(s, wb, 0, sa)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable lsa: Sockaddr = nil
    (lsa, err) = getsockname(s)
    if err != nil {
        return (nil, err)
    }
    let (lsanl, ok) = try_as<&SockaddrNetlink>(lsa)
    if not ok {
        return (nil, EINVAL)
    }
    let mutable tab: [byte] = nil
    let rb_new = assert_as<&[byte]>(page_buf_pool.get())
    defer page_buf_pool.put(rb_new)
    label 'done:
    loop {
        let mutable rb = *rb_new
        let (nr, _, mutable err) = recvfrom(s, rb, 0)
        if err != nil {
            return (nil, err)
        }
        if nr < NLMSG_HDRLEN {
            return (nil, EINVAL)
        }
        rb = rb[..<nr]
        tab = tab.extend(rb)
        let mutable msgs: [NetlinkMessage] = nil
        (msgs, err) = parse_netlink_message(rb)
        if err != nil {
            return (nil, err)
        }
        for m in msgs {
            if m.header.seq != 1 or m.header.pid != lsanl.pid {
                return (nil, EINVAL)
            }
            if m.header.type == NLMSG_DONE {
                break 'done
            }
            if m.header.type == NLMSG_ERROR {
                return (nil, EINVAL)
            }
        }
    }
    return (tab, nil)
}

// NetlinkMessage represents a netlink message.
export struct NetlinkMessage {
    export header: NlMsghdr,
    export data: [byte],
}

//go:linkname parse_netlink_message syscall.ParseNetlinkMessage
// parse_netlink_message parses b as an array of netlink messages and
// returns the slice containing the NetlinkMessage structures.
export function parse_netlink_message(mutable b: [byte]) -> ([NetlinkMessage], Error) {
    let mutable msgs: [NetlinkMessage] = nil
    while b.length() >= NLMSG_HDRLEN {
        let (h, dbuf, dlen, err) = netlink_message_header_and_data(b)
        if err != nil {
            return (nil, err)
        }
        let m = NetlinkMessage { header: *h, data: dbuf[..<(h.len as integer) - NLMSG_HDRLEN] }
        msgs = msgs.appending(m)
        b = b[dlen..]
    }
    return (msgs, nil)
}

//go:linkname netlink_message_header_and_data syscall.netlinkMessageHeaderAndData
function netlink_message_header_and_data(mutable b: [byte]) -> (&NlMsghdr, [byte], integer, Error) {
    let h = (&b[0]) as unsafe::Pointer as &NlMsghdr
    let l = nlm_align_of(h.len as integer)
    if h.len as integer < NLMSG_HDRLEN or l > b.length() {
        return (nil, nil, 0, EINVAL)
    }
    return (h, b[NLMSG_HDRLEN..], l, nil)
}

// NetlinkRouteAttr represents a netlink route attribute.
export struct NetlinkRouteAttr {
    export attr: RtAttr,
    export value: [byte],
}

//go:linkname parse_netlink_route_attr syscall.ParseNetlinkRouteAttr
// parse_netlink_route_attr parses m's payload as an array of netlink
// route attributes and returns the slice containing the
// NetlinkRouteAttr structures.
export function parse_netlink_route_attr(m: &NetlinkMessage) -> ([NetlinkRouteAttr], Error) {
    let mutable b: [byte] = nil
    when m.header.type is {
        RTM_NEWLINK | RTM_DELLINK => {
            b = m.data[SIZEOF_IF_INFOMSG..]
        }
        RTM_NEWADDR | RTM_DELADDR => {
            b = m.data[SIZEOF_IF_ADDRMSG..]
        }
        RTM_NEWROUTE | RTM_DELROUTE => {
            b = m.data[SIZEOF_RT_MSG..]
        }
        _ => {
            return (nil, EINVAL)
        }
    }
    let mutable attrs: [NetlinkRouteAttr] = nil
    while b.length() >= SIZEOF_RT_ATTR {
        let (a, vbuf, alen, err) = netlink_route_attr_and_value(b)
        if err != nil {
            return (nil, err)
        }
        let ra = NetlinkRouteAttr { attr: *a, value: vbuf[..<(a.len as integer) - SIZEOF_RT_ATTR] }
        attrs = attrs.appending(ra)
        b = b[alen..]
    }
    return (attrs, nil)
}

//go:linkname netlink_route_attr_and_value syscall.netlinkRouteAttrAndValue
function netlink_route_attr_and_value(mutable b: [byte]) -> (&RtAttr, [byte], integer, Error) {
    let a = (&b[0]) as unsafe::Pointer as &RtAttr
    if a.len as integer < SIZEOF_RT_ATTR or a.len as integer > b.length() {
        return (nil, nil, 0, EINVAL)
    }
    return (a, b[SIZEOF_RT_ATTR..], rta_align_of(a.len as integer), nil)
}
