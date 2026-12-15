// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/mmap/mmap_windows.x
module mmap

import fmt
import os
import syscall
import unsafe
import internal.syscall.windows

function mmap_file(mutable f: &os::File) -> (Data, Error) {
    let (st, mutable err) = f.stat()
    if err != nil {
        return (Data {}, err)
    }
    let size = st.size()
    if size == 0 {
        return (Data { f: f, data: nil }, nil)
    }
    let (h, _re_0_1) = syscall::create_file_mapping(f.fd() as syscall::Handle, nil, syscall::PAGE_READONLY, 0, 0, nil)
    err = _re_0_1
    if err != nil {
        return (Data {}, fmt::errorf("CreateFileMapping %s: %w", f.name(), err))
    }
    let (addr, _re_1_1) = syscall::map_view_of_file(h, syscall::FILE_MAP_READ, 0, 0, 0)
    err = _re_1_1
    if err != nil {
        return (Data {}, fmt::errorf("MapViewOfFile %s: %w", f.name(), err))
    }
    let mutable info = windows::MemoryBasicInformation {}
    err = windows::virtual_query(addr, &info, unsafe::sizeof(info))
    if err != nil {
        return (Data {}, fmt::errorf("VirtualQuery %s: %w", f.name(), err))
    }
    let data = unsafe::slice(addr as unsafe::Pointer as &byte, info.region_size as integer)
    if data.length() < size as integer {
        return (Data {}, fmt::errorf("mmapFile: received incomplete mapping of file"))
    }
    return (Data { f: f, data: data[..<size as integer] }, nil)
}
