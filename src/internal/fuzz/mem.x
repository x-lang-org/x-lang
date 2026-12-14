// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/mem.go
module fuzz

import bytes
import fmt
import os
import unsafe

// SharedMem manages access to a region of virtual memory mapped from a file,
// shared between multiple processes. The region includes space for a header and
// a value of variable length.
// When fuzzing, the coordinator creates a sharedMem from a temporary file for
// each worker. This buffer is used to pass values to fuzz between processes.
// Care must be taken to manage access to shared memory across processes;
// sharedMem provides no synchronization on its own. See workerComm for an
// explanation.
struct SharedMem {
    f: &os::File,
    region: [byte],
    remove_on_close: boolean,
    sys: SharedMemSys,
}

// SharedMemHeader stores metadata in shared memory.
struct SharedMemHeader {
    count: int64,
    value_len: integer,
    rand_state: uint64,
    rand_inc: uint64,
    raw_in_mem: boolean,
}

// shared_mem_size returns the size needed for a shared memory buffer that can
// contain values of the given size.
function shared_mem_size(value_size: integer) -> integer {
    return (unsafe::sizeof(SharedMemHeader {}) as integer) + value_size
}

// shared_mem_temp_file creates a new temporary file of the given size, then maps
// it into memory. The file will be removed when the Close method is called.
function shared_mem_temp_file(size: integer) -> (&SharedMem, Error) {
    let mutable err: Error = nil
    let mutable f: &os::File = nil
    (f, err) = os::create_temp("", "fuzz-*")
    if err != nil {
        return (nil, err)
    }
    defer function() {
        if err != nil {
            f.close()
            os::remove(f.name())
        }
    }()
    let total_size = shared_mem_size(size)
    {
        let err = f.truncate(total_size as int64)
        if err != nil {
            return (nil, err)
        }
    }
    let remove_on_close = true
    return shared_mem_map_file(f, total_size, remove_on_close)
}

// SharedMem.header returns a pointer to metadata within the shared memory region.
function (mutable m: &SharedMem).header() -> &SharedMemHeader {
    return (&m.region[0]) as unsafe::Pointer as &SharedMemHeader
}

// SharedMem.value_ref returns the value currently stored in shared memory. The returned
// slice points to shared memory; it is not a copy.
function (mutable m: &SharedMem).value_ref() -> [byte] {
    let length = m.header().value_len
    let value_offset = unsafe::sizeof(SharedMemHeader {}) as integer
    return m.region[value_offset..<value_offset + length]
}

// SharedMem.value_copy returns a copy of the value stored in shared memory.
function (mutable m: &SharedMem).value_copy() -> [byte] {
    let ref = m.value_ref()
    return bytes::clone(ref)
}

// SharedMem.set_value copies the data in b into the shared memory buffer and sets
// the length. b.length() must be less than or equal to the capacity of the buffer
// (as returned by cap(m.value())).
function (mutable m: &SharedMem).set_value(b: [byte]) {
    let v = m.value_ref()
    if b.length() > v.capacity() {
        panic(fmt::sprintf("value length %d larger than shared memory capacity %d", b.length(), v.capacity()))
    }
    m.header().value_len = b.length()
    v[..<v.capacity()].copy_from(b)
}

// SharedMem.set_value_len sets the length of the shared memory buffer returned by valueRef
// to n, which may be at most the cap of that slice.
// Note that we can only store the length in the shared memory header. The full
// slice header contains a pointer, which is likely only valid for one process,
// since each process can map shared memory at a different virtual address.
function (mutable m: &SharedMem).set_value_len(n: integer) {
    let v = m.value_ref()
    if n > v.capacity() {
        panic(fmt::sprintf("length %d larger than shared memory capacity %d", n, v.capacity()))
    }
    m.header().value_len = n
}
