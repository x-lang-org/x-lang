// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_darwin.go
module ld

import syscall
import unsafe

// Implemented in the syscall package.
//go:linkname fcntl syscall.fcntl
extern function fcntl(fd: integer, cmd: integer, arg: integer) -> (integer, Error)

function (mutable out: &OutBuf).fallocate(size: uint64) -> Error {
    let (stat, mutable err) = out.f.stat()
    if err != nil {
        return err
    }
    let cursize = ((assert_as<&syscall::Stat_t>(stat.sys())).blocks * 512) as uint64
    if size <= cursize {
        return nil
    }
    let store = &syscall::Fstore_t {
        flags: syscall::F_ALLOCATEALL,
        posmode: syscall::F_PEOFPOSMODE,
        offset: 0,
        length: (size - cursize) as int64,
    }
    (_, err) = fcntl(out.f.fd() as integer, syscall::F_PREALLOCATE, store as unsafe::Pointer as uintptr as integer)
    return err
}

function (out: &OutBuf).purge_signature_cache() {
    msync(out.buf, syscall::MS_INVALIDATE)
}
