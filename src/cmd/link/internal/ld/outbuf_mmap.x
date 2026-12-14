// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_mmap.go
module ld

import syscall

// OutBuf.mmap maps the output file with the given size. It unmaps the old mapping
// if it is already mapped. It also flushes any in-heap data to the new
// mapping.
export function (mutable out: &OutBuf).mmap(filesize: uint64) -> Error {
    let mutable err: Error = nil
    let oldlen = out.buf.length()
    if oldlen != 0 {
        out.munmap()
    }
    loop {
        {
            err = out.fallocate(filesize)
            if err != syscall::EINTR {
                break
            }
        }
    }
    if err != nil {
        if err != syscall::ENOTSUP and err != syscall::EOPNOTSUPP and err != syscall::EPERM and err != err_no_fallocate {
            return err
        }
    }
    err = out.f.truncate(filesize as int64)
    if err != nil {
        exitf("resize output file failed: %v", err)
    }
    (out.buf, err) = syscall::mmap(out.f.fd() as integer, 0, filesize as integer, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_SHARED | syscall::MAP_FILE)
    if err != nil {
        return err
    }
    if (oldlen + out.heap.length()) as uint64 > filesize {
        panic("mmap size too small")
    }
    out.buf[oldlen..].copy_from(out.heap)
    out.heap = out.heap[..<0]
    return nil
}

function (mutable out: &OutBuf).munmap() {
    if out.buf == nil {
        return
    }
    syscall::munmap(out.buf)
    out.buf = nil
}
