// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/internal/bio/buf_mmap.go
module bio

import runtime
import sync.atomic
import syscall

// mmap_limit is the maximum number of mmaped regions to create before
// falling back to reading into a heap-allocated slice. This exists
// because some operating systems place a limit on the number of
// distinct mapped regions per process. As of this writing:
// Darwin    unlimited
// DragonFly   1000000 (vm.max_proc_mmap)
// FreeBSD   unlimited
// Linux         65530 (vm.max_map_count) // TODO: query /proc/sys/vm/max_map_count?
// NetBSD    unlimited
// OpenBSD   unlimited
let mutable mmap_limit: int32 = (1 << 31) - 1

function init() {
    if runtime::GOOS == "linux" {
        mmap_limit = 30000
    }
}

function (mutable r: &Reader).slice_os(length: uint64) -> ([byte], boolean) {
    // For small slices, don't bother with the overhead of a
    // mapping, especially since we have no way to unmap it.
    const THRESHOLD = 16 << 10
    if length < THRESHOLD {
        return (nil, false)
    }
    if atomic::add_int32(&mmap_limit, -1) < 0 {
        atomic::add_int32(&mmap_limit, 1)
        return (nil, false)
    }
    let off = r.offset()
    let align = syscall::getpagesize()
    let aoff = off & ~((align - 1) as int64)
    let (mutable data, err) = syscall::mmap(r.f.fd() as integer, aoff, (length + ((off - aoff) as uint64)) as integer, syscall::PROT_READ, syscall::MAP_SHARED | syscall::MAP_FILE)
    if err != nil {
        return (nil, false)
    }
    data = data[off - aoff..]
    r.must_seek(length as int64, 1)
    return (data, true)
}
