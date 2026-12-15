// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Socket control messages

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/sockcmsg_zos.x
module unix

import unsafe

//x:linkname unix_credentials cmd/vendor/golang.org/x/sys/unix.UnixCredentials
// unix_credentials encodes credentials into a socket control message
// for sending to another process. This can be used for
// authentication.
export function unix_credentials(ucred: &Ucred) -> [byte] {
    let mutable b = ([byte])::with_length(cmsg_space(sizeof_ucred))
    let mutable h = (*cmsghdr)((&b[0]) as unsafe::Pointer)
    h.level = sol_socket
    h.type = scm_credentials
    h.set_len(cmsg_len(sizeof_ucred))
    *(*ucred)(h.data(0)) = *ucred
    return b
}

//x:linkname parse_unix_credentials cmd/vendor/golang.org/x/sys/unix.ParseUnixCredentials
// parse_unix_credentials decodes a socket control message that contains
// credentials in a Ucred structure. To receive such a message, the
// SO_PASSCRED option must be enabled on the socket.
export function parse_unix_credentials(mutable m: &SocketControlMessage) -> (&Ucred, Error) {
    if m.header.level != sol_socket {
        return (nil, einval)
    }
    if m.header.type != scm_credentials {
        return (nil, einval)
    }
    let mutable ucred = *(*ucred)((&m.data[0]) as unsafe::Pointer)
    return (&ucred, nil)
}

//x:linkname pkt_info4 cmd/vendor/golang.org/x/sys/unix.PktInfo4
// pkt_info4 encodes Inet4Pktinfo into a socket control message of type IP_PKTINFO.
export function pkt_info4(info: &Inet4Pktinfo) -> [byte] {
    let mutable b = ([byte])::with_length(cmsg_space(sizeof_inet4_pktinfo))
    let mutable h = (*cmsghdr)((&b[0]) as unsafe::Pointer)
    h.level = sol_ip
    h.type = ip_pktinfo
    h.set_len(cmsg_len(sizeof_inet4_pktinfo))
    *(*inet4_pktinfo)(h.data(0)) = *info
    return b
}

//x:linkname pkt_info6 cmd/vendor/golang.org/x/sys/unix.PktInfo6
// pkt_info6 encodes Inet6Pktinfo into a socket control message of type IPV6_PKTINFO.
export function pkt_info6(info: &Inet6Pktinfo) -> [byte] {
    let mutable b = ([byte])::with_length(cmsg_space(sizeof_inet6_pktinfo))
    let mutable h = (*cmsghdr)((&b[0]) as unsafe::Pointer)
    h.level = sol_ipv6
    h.type = ipv6_pktinfo
    h.set_len(cmsg_len(sizeof_inet6_pktinfo))
    *(*inet6_pktinfo)(h.data(0)) = *info
    return b
}
