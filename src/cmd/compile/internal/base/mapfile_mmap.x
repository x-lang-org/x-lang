// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/compile/internal/base/mapfile_mmap.go
module base

import internal.unsafeheader
import os
import runtime
import syscall
import unsafe

// map_file returns length bytes from the file starting at the
// specified offset as a string.
export function map_file(mutable f: &os::File, mutable offset: int64, mutable length: int64) -> (string, Error) {
    let x = offset & ((os::getpagesize() - 1) as int64)
    offset -= x
    length += x
    let (mutable buf, err) = syscall::mmap(f.fd() as integer, offset, length as integer, syscall::PROT_READ, syscall::MAP_SHARED)
    runtime::keep_alive(f)
    if err != nil {
        return ("", err)
    }
    buf = buf[x..]
    let p_slice = (&buf) as unsafe::Pointer as &unsafeheader::Slice
    let mutable res: string = ""
    let mutable p_string = (&res) as unsafe::Pointer as &unsafeheader::StringValue
    p_string.data = p_slice.data
    p_string.len = p_slice.len
    return (res, nil)
}
