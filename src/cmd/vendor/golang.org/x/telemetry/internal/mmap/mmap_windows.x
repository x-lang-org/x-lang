// Copyright 2011 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/vendor/golang.org/x/telemetry/internal/mmap/mmap_windows.x
module mmap

import fmt
import os
import syscall
import unsafe
import "golang.org/x/sys/windows"

function mmap_file(mutable f: &os::File) -> (&Data, Error) {
    let (st, mutable err) = f.stat()
    if err != nil {
        return (nil, err)
    }
    let size = st.size()
    if size == 0 {
        return (&Data { f: f, data: nil, windows: nil }, nil)
    }
    let (h, _re_0_1) = windows::create_file_mapping(f.fd() as windows::Handle, nil, syscall::PAGE_READWRITE, 0, 0, nil)
    err = _re_0_1
    if err != nil {
        return (nil, fmt::errorf("CreateFileMapping %s: %w", f.name(), err))
    }
    let (addr, _re_1_1) = windows::map_view_of_file(h, syscall::FILE_MAP_READ | syscall::FILE_MAP_WRITE, 0, 0, 0)
    err = _re_1_1
    if err != nil {
        return (nil, fmt::errorf("MapViewOfFile %s: %w", f.name(), err))
    }
    return (&Data { f: f, data: unsafe::slice(addr as unsafe::Pointer as &byte, size), windows: h }, nil)
}

function munmap_file(mutable d: &Data) -> Error {
    let err = windows::unmap_view_of_file((&d.data[0]) as unsafe::Pointer as uintptr)
    let (x, ok) = try_as<windows::Handle>(d.windows)
    if ok {
        windows::close_handle(x)
    }
    d.f.close()
    return err
}
