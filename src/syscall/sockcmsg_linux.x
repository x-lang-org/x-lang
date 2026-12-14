// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Socket control messages

// Translated from go1.27.5 src/syscall/sockcmsg_linux.go
module syscall

import unsafe

//go:linkname unix_credentials syscall.UnixCredentials
// unix_credentials encodes credentials into a socket control message
// for sending to another process. This can be used for
// authentication.
export function unix_credentials(ucred: &Ucred) -> [byte] {
    let mutable b = ([byte])::with_length(cmsg_space(SIZEOF_UCRED))
    let mutable h = (&b[0]) as unsafe::Pointer as &Cmsghdr
    h.level = SOL_SOCKET
    h.type = SCM_CREDENTIALS
    h.set_len(cmsg_len(SIZEOF_UCRED))
    *(h.data(0) as &Ucred) = *ucred
    return b
}

//go:linkname parse_unix_credentials syscall.ParseUnixCredentials
// parse_unix_credentials decodes a socket control message that contains
// credentials in a Ucred structure. To receive such a message, the
// SO_PASSCRED option must be enabled on the socket.
export function parse_unix_credentials(mutable m: &SocketControlMessage) -> (&Ucred, Error) {
    if m.header.level != SOL_SOCKET {
        return (nil, EINVAL)
    }
    if m.header.type != SCM_CREDENTIALS {
        return (nil, EINVAL)
    }
    if m.data.length() as uintptr < unsafe::sizeof(Ucred {}) {
        return (nil, EINVAL)
    }
    let mutable ucred = *((&m.data[0]) as unsafe::Pointer as &Ucred)
    return (&ucred, nil)
}
