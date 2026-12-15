// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos
// Socket control messages

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/sockcmsg_unix.x
module unix

import unsafe

//x:linkname cmsg_len cmd/vendor/golang.org/x/sys/unix.CmsgLen
// cmsg_len returns the value to store in the Len field of the Cmsghdr
// structure, taking into account any necessary alignment.
export function cmsg_len(datalen: integer) -> integer {
    return cmsg_align_of(SIZEOF_CMSGHDR) + datalen
}

//x:linkname cmsg_space cmd/vendor/golang.org/x/sys/unix.CmsgSpace
// cmsg_space returns the number of bytes an ancillary element with
// payload of the passed data length occupies.
export function cmsg_space(datalen: integer) -> integer {
    return cmsg_align_of(SIZEOF_CMSGHDR) + cmsg_align_of(datalen)
}

function (h: &Cmsghdr).data(offset: uintptr) -> unsafe::Pointer {
    return ((h as unsafe::Pointer as uintptr) + (cmsg_align_of(SIZEOF_CMSGHDR) as uintptr) + offset) as unsafe::Pointer
}

// SocketControlMessage represents a socket control message.
export struct SocketControlMessage {
    export header: Cmsghdr,
    export data: [byte],
}

//x:linkname parse_socket_control_message cmd/vendor/golang.org/x/sys/unix.ParseSocketControlMessage
// parse_socket_control_message parses b as an array of socket control
// messages.
export function parse_socket_control_message(b: [byte]) -> ([SocketControlMessage], Error) {
    let mutable msgs: [SocketControlMessage] = nil
    let mutable i = 0
    while i + cmsg_len(0) <= b.length() {
        let (h, dbuf, err) = socket_control_message_header_and_data(b[i..])
        if err != nil {
            return (nil, err)
        }
        let m = SocketControlMessage { header: *h, data: dbuf }
        msgs = msgs.appending(m)
        i += cmsg_align_of(h.len as integer)
    }
    return (msgs, nil)
}

//x:linkname parse_one_socket_control_message cmd/vendor/golang.org/x/sys/unix.ParseOneSocketControlMessage
// parse_one_socket_control_message parses a single socket control message from b, returning the message header,
// message data (a slice of b), and the remainder of b after that single message.
// When there are no remaining messages, remainder.length() == 0.
export function parse_one_socket_control_message(b: [byte]) -> (Cmsghdr, [byte], [byte], Error) {
    let mutable remainder: [byte] = nil
    let mutable err: Error = nil
    let (h, dbuf, _re_0_2) = socket_control_message_header_and_data(b)
    err = _re_0_2
    if err != nil {
        return (Cmsghdr {}, nil, nil, err)
    }
    {
        let i = cmsg_align_of(h.len as integer)
        if i < b.length() {
            remainder = b[i..]
        }
    }
    return (*h, dbuf, remainder, nil)
}

//x:linkname socket_control_message_header_and_data cmd/vendor/golang.org/x/sys/unix.socketControlMessageHeaderAndData
function socket_control_message_header_and_data(mutable b: [byte]) -> (&Cmsghdr, [byte], Error) {
    let h = (&b[0]) as unsafe::Pointer as &Cmsghdr
    if h.len < SIZEOF_CMSGHDR or h.len as uint64 > b.length() as uint64 {
        return (nil, nil, EINVAL)
    }
    return (h, b[cmsg_align_of(SIZEOF_CMSGHDR)..<h.len], nil)
}

//x:linkname unix_rights cmd/vendor/golang.org/x/sys/unix.UnixRights
// unix_rights encodes a set of open file descriptors into a socket
// control message for sending to another process.
export function unix_rights(fds: [integer]...) -> [byte] {
    let datalen = fds.length() * 4
    let mutable b = ([byte])::with_length(cmsg_space(datalen))
    let mutable h = (&b[0]) as unsafe::Pointer as &Cmsghdr
    h.level = SOL_SOCKET
    h.type = SCM_RIGHTS
    h.set_len(cmsg_len(datalen))
    for (i, fd) in fds {
        *(h.data(4 * (i as uintptr)) as &int32) = fd as int32
    }
    return b
}

//x:linkname parse_unix_rights cmd/vendor/golang.org/x/sys/unix.ParseUnixRights
// parse_unix_rights decodes a socket control message that contains an
// integer array of open file descriptors from another process.
export function parse_unix_rights(mutable m: &SocketControlMessage) -> ([integer], Error) {
    if m.header.level != SOL_SOCKET {
        return (nil, EINVAL)
    }
    if m.header.type != SCM_RIGHTS {
        return (nil, EINVAL)
    }
    let mutable fds = ([integer])::with_length(m.data.length() >> 2)
    {
        let mutable i = 0
        let mutable j = 0
        while i < m.data.length() {
            fds[j] = (*((&m.data[i]) as unsafe::Pointer as &int32)) as integer
            j += 1
            i += 4
        }
    }
    return (fds, nil)
}
