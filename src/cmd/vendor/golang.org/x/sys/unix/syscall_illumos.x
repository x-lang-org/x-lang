// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// illumos system calls not present on Solaris.
//x:build amd64 && illumos

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/syscall_illumos.x
module unix

import unsafe

function bytes2iovec(bs: [[byte]]) -> [Iovec] {
    let mutable iovecs = ([Iovec])::with_length(bs.length())
    for (i, b) in bs {
        iovecs[i].set_len(b.length())
        if b.length() > 0 {
            iovecs[i].base = &b[0]
        } else {
            iovecs[i].base = (&zero) as unsafe::Pointer as &byte
        }
    }
    return iovecs
}

//x:linkname readv cmd/vendor/golang.org/x/sys/unix.Readv
export function readv(fd: integer, iovs: [[byte]]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let iovecs = bytes2iovec(iovs)
    (n, err) = readv_inner(fd, iovecs)
    return (n, err)
}

//x:linkname preadv cmd/vendor/golang.org/x/sys/unix.Preadv
export function preadv(fd: integer, iovs: [[byte]], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let iovecs = bytes2iovec(iovs)
    (n, err) = preadv_inner(fd, iovecs, off)
    return (n, err)
}

//x:linkname writev cmd/vendor/golang.org/x/sys/unix.Writev
export function writev(fd: integer, iovs: [[byte]]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let iovecs = bytes2iovec(iovs)
    (n, err) = writev_inner(fd, iovecs)
    return (n, err)
}

//x:linkname pwritev cmd/vendor/golang.org/x/sys/unix.Pwritev
export function pwritev(fd: integer, iovs: [[byte]], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let iovecs = bytes2iovec(iovs)
    (n, err) = pwritev_inner(fd, iovecs, off)
    return (n, err)
}

//x:linkname accept4 cmd/vendor/golang.org/x/sys/unix.Accept4
export function accept4(fd: integer, flags: integer) -> (integer, Sockaddr, Error) {
    let mutable nfd: integer = 0
    let mutable sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    (nfd, err) = accept4_inner(fd, &rsa, &len, flags)
    if err != nil {
        return (nfd, sa, err)
    }
    if len > SIZEOF_SOCKADDR_ANY {
        panic("RawSockaddrAny too small")
    }
    (sa, err) = any_to_sockaddr(fd, &rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}
