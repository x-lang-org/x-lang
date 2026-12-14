// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !unix && !windows

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_nommap.go
module ld

// OutBuf.mmap allocates an in-heap output buffer with the given size. It copies
// any old data (if any) to the new buffer.
export function (mutable out: &OutBuf).mmap(filesize: uint64) -> Error {
    let oldheap = out.heap
    if filesize < oldheap.length() as uint64 {
        panic("mmap size too small")
    }
    out.heap = ([byte])::with_length(filesize)
    out.heap.copy_from(oldheap)
    return nil
}

function (out: &OutBuf).munmap() {
    panic("unreachable")
}
