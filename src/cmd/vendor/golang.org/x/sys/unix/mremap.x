// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || netbsd

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/mremap.go
module unix

import unsafe

struct MremapMmapper {
    export mmapper: Mmapper,
    mremap_field: (uintptr, uintptr, uintptr, integer, uintptr) -> (uintptr, Error),
}

export function (self_recv: &MremapMmapper).lock() {
    self_recv.mmapper.mutex.lock()
}

export function (self_recv: &MremapMmapper).mmap(fd: integer, offset: int64, length: integer, prot: integer, flags: integer) -> ([byte], Error) {
    return self_recv.mmapper.mmap(fd, offset, length, prot, flags)
}

export function (self_recv: &MremapMmapper).munmap(data: [byte]) -> Error {
    return self_recv.mmapper.munmap(data)
}

export function (self_recv: &MremapMmapper).try_lock() -> boolean {
    return self_recv.mmapper.mutex.try_lock()
}

export function (self_recv: &MremapMmapper).unlock() {
    self_recv.mmapper.mutex.unlock()
}

let mutable mapper = &MremapMmapper { mmapper: Mmapper { active: ({&byte: [byte]})::new(), mmap_field: mmap_inner, munmap_field: munmap_inner }, mremap_field: mremap_inner }

export function (mutable m: &MremapMmapper).mremap(mutable old_data: [byte], new_length: integer, flags: integer) -> ([byte], Error) {
    if new_length <= 0 or old_data.length() == 0 or old_data.length() != old_data.capacity() or flags & MREMAP_FIXED_inner != 0 {
        return (nil, EINVAL)
    }
    let p_old = &old_data[old_data.capacity() - 1]
    m.mmapper.mutex.lock()
    defer m.mmapper.mutex.unlock()
    let mutable b_old = m.mmapper.active[p_old]
    if b_old == nil or &b_old[0] != &old_data[0] {
        return (nil, EINVAL)
    }
    let (new_addr, errno) = m.mremap_field((&b_old[0]) as unsafe::Pointer as uintptr, b_old.length() as uintptr, new_length as uintptr, flags, 0)
    if errno != nil {
        return (nil, errno)
    }
    let mutable b_new = unsafe::slice(new_addr as unsafe::Pointer as &byte, new_length)
    let p_new = &b_new[b_new.capacity() - 1]
    if flags & MREMAP_DONTUNMAP_inner == 0 {
        m.mmapper.active.remove(p_old)
    }
    m.mmapper.active[p_new] = b_new
    return (b_new, nil)
}

//go:linkname mremap golang.org/x/sys/unix.Mremap
export function mremap(old_data: [byte], new_length: integer, flags: integer) -> ([byte], Error) {
    return mapper.mremap(old_data, new_length, flags)
}

//go:linkname mremap_ptr golang.org/x/sys/unix.MremapPtr
export function mremap_ptr(old_addr: unsafe::Pointer, old_size: uintptr, new_addr: unsafe::Pointer, new_size: uintptr, flags: integer) -> (unsafe::Pointer, Error) {
    let mutable err: Error = nil
    let mutable xaddr: uintptr = 0
    (xaddr, err) = mapper.mremap_field(old_addr as uintptr, old_size, new_size, flags, new_addr as uintptr)
    return (xaddr as unsafe::Pointer, err)
}
