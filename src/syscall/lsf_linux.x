// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Linux socket filter

// Translated from go1.27.5 src/syscall/lsf_linux.go
module syscall

import unsafe

//go:linkname lsf_stmt syscall.LsfStmt
// Deprecated: Use golang.org/x/net/bpf instead.
export function lsf_stmt(code: integer, k: integer) -> &SockFilter {
    return &SockFilter { code: code as uint16, k: k as uint32 }
}

//go:linkname lsf_jump syscall.LsfJump
// Deprecated: Use golang.org/x/net/bpf instead.
export function lsf_jump(code: integer, k: integer, jt: integer, jf: integer) -> &SockFilter {
    return &SockFilter { code: code as uint16, jt: jt as uint8, jf: jf as uint8, k: k as uint32 }
}

//go:linkname lsf_socket syscall.LsfSocket
// Deprecated: Use golang.org/x/net/bpf instead.
export function lsf_socket(ifindex: integer, proto: integer) -> (integer, Error) {
    let mutable lsall = SockaddrLinklayer {}
    let (s, mutable e) = socket(AF_PACKET, SOCK_RAW, proto)
    if e != nil {
        return (0, e)
    }
    let mutable p = (&lsall.protocol) as unsafe::Pointer as &[byte; 2]
    p[0] = (proto >> 8) as byte
    p[1] = proto as byte
    lsall.ifindex = ifindex
    e = bind(s, &lsall)
    if e != nil {
        close(s)
        return (0, e)
    }
    return (s, nil)
}

struct Iflags {
    name: [byte; IFNAMSIZ],
    flags: uint16,
}

//go:linkname set_lsf_promisc syscall.SetLsfPromisc
// Deprecated: Use golang.org/x/net/bpf instead.
export function set_lsf_promisc(name: string, m: boolean) -> Error {
    let (s, e) = socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0)
    if e != nil {
        return e
    }
    defer close(s)
    let mutable ifl = Iflags {}
    ifl.name[..].copy_from(name as [byte])
    let (_, _, mutable ep) = syscall(SYS_IOCTL, s as uintptr, SIOCGIFFLAGS, (&ifl) as unsafe::Pointer as uintptr)
    if ep != 0 {
        return ep as Errno
    }
    if m {
        ifl.flags |= IFF_PROMISC as uint16
    } else {
        ifl.flags &= ~(IFF_PROMISC as uint16 as uint16)
    }
    (_, _, ep) = syscall(SYS_IOCTL, s as uintptr, SIOCSIFFLAGS, (&ifl) as unsafe::Pointer as uintptr)
    if ep != 0 {
        return ep as Errno
    }
    return nil
}

//go:linkname attach_lsf syscall.AttachLsf
// Deprecated: Use golang.org/x/net/bpf instead.
export function attach_lsf(fd: integer, mutable i: [SockFilter]) -> Error {
    let mutable p = SockFprog {}
    p.len = i.length() as uint16
    p.filter = (&i[0]) as unsafe::Pointer as &SockFilter
    return setsockopt(fd, SOL_SOCKET, SO_ATTACH_FILTER, (&p) as unsafe::Pointer, unsafe::sizeof(p))
}

//go:linkname detach_lsf syscall.DetachLsf
// Deprecated: Use golang.org/x/net/bpf instead.
export function detach_lsf(fd: integer) -> Error {
    let mutable dummy: integer = 0
    return setsockopt(fd, SOL_SOCKET, SO_DETACH_FILTER, (&dummy) as unsafe::Pointer, unsafe::sizeof(dummy))
}
