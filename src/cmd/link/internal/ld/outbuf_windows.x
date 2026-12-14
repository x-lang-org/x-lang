// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_windows.go
module ld

import internal.unsafeheader
import syscall
import unsafe

// OutBuf.mmap maps the output file with the given size. It unmaps the old mapping
// if it is already mapped. It also flushes any in-heap data to the new
// mapping.
export function (mutable out: &OutBuf).mmap(filesize: uint64) -> Error {
    let oldlen = out.buf.length()
    if oldlen != 0 {
        out.munmap()
    }
    let mutable err = out.f.truncate(filesize as int64)
    if err != nil {
        exitf("resize output file failed: %v", err)
    }
    let low = filesize as uint32
    let high = (filesize >> 32) as uint32
    let mutable fmap: syscall::Handle = 0
    (fmap, err) = syscall::create_file_mapping(out.f.fd() as syscall::Handle, nil, syscall::PAGE_READWRITE, high, low, nil)
    if err != nil {
        return err
    }
    defer syscall::close_handle(fmap)
    let mutable ptr: uintptr = 0
    (ptr, err) = syscall::map_view_of_file(fmap, syscall::FILE_MAP_READ | syscall::FILE_MAP_WRITE, 0, 0, filesize as uintptr)
    if err != nil {
        return err
    }
    let mutable buf_hdr = (&out.buf) as unsafe::Pointer as &unsafeheader::Slice
    buf_hdr.data = ptr as unsafe::Pointer
    buf_hdr.len = filesize as integer
    buf_hdr.cap = filesize as integer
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
    let mutable err = syscall::flush_view_of_file((&out.buf[0]) as unsafe::Pointer as uintptr, 0)
    if err != nil {
        exitf("FlushViewOfFile failed: %v", err)
    }
    err = syscall::flush_file_buffers(out.f.fd() as syscall::Handle)
    if err != nil {
        exitf("FlushFileBuffers failed: %v", err)
    }
    err = syscall::unmap_view_of_file((&out.buf[0]) as unsafe::Pointer as uintptr)
    out.buf = nil
    if err != nil {
        exitf("UnmapViewOfFile failed: %v", err)
    }
}
