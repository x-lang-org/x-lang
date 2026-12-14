// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_aix_ppc64.go
module syscall

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint64
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint32
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint32
}
