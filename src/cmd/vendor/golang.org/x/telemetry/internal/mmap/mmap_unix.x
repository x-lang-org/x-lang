// Copyright 2011 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/internal/mmap/mmap_unix.go
module mmap

import fmt
import io.fs
import os
import syscall

function mmap_file(mutable f: &os::File) -> (&Data, Error) {
    let (st, mutable err) = f.stat()
    if err != nil {
        return (nil, err)
    }
    let size = st.size()
    let pagesize = os::getpagesize() as int64
    if (size + pagesize - 1) as integer as int64 != size + pagesize - 1 {
        return (nil, fmt::errorf("%s: too large for mmap", f.name()))
    }
    let n = size as integer
    if n == 0 {
        return (&Data { f: f, data: nil, windows: nil }, nil)
    }
    let mmap_length = ((size + pagesize - 1) / pagesize * pagesize) as integer
    let mutable data: [byte] = nil
    (data, err) = syscall::mmap(f.fd() as integer, 0, mmap_length, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_SHARED)
    if err != nil {
        return (nil, &fs::PathError { op: "mmap", path: f.name(), err: err })
    }
    return (&Data { f: f, data: data[..<n], windows: nil }, nil)
}

function munmap_file(mutable d: &Data) -> Error {
    if d.data.length() == 0 {
        return nil
    }
    let err = syscall::munmap(d.data)
    if err != nil {
        return &fs::PathError { op: "munmap", path: d.f.name(), err: err }
    }
    return nil
}
