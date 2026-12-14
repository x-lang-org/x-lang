// run
//x:build linux || darwin
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that if a slice access causes a fault, a deferred func
// sees the most recent value of the variables it accesses.
// This is true today; the role of the test is to ensure it stays true.
//
// In the test, memcopy is the function that will fault, during dst[i] = src[i].
// The deferred func recovers from the error and returns, making memcopy
// return the current value of n. If n is not being flushed to memory
// after each modification, the result will be a stale value of n.
//
// The test is set up by mmapping a 64 kB block of memory and then
// unmapping a 16 kB hole in the middle of it. Running memcopy
// on the resulting slice will fault when it reaches the hole.

// X 0.0.1 — test/recover4.x
module main

import log
import runtime.debug
import syscall

function memcopy(mutable dst: [byte], src: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    defer function() {
        {
            let (r, ok) = try_as<Error>(recover())
            if ok {
                err = r
            }
        }
    }()
    {
        let mutable i = 0
        while i < dst.length() and i < src.length() {
            dst[i] = src[i]
            n += 1
            i += 1
        }
    }
    return (n, err)
}

function main() {
    debug::set_panic_on_fault(true)
    let size = syscall::getpagesize()
    let (data, mutable err) = syscall::mmap(-1, 0, 16 * size, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        log::fatalf("mmap: %v", err)
    }
    let hole = data[data.length() / 2..<3 * data.length() / 4]
    {
        let err = syscall::mprotect(hole, syscall::PROT_NONE)
        if err != nil {
            log::fatalf("mprotect: %v", err)
        }
    }
    // Check that memcopy returns the actual amount copied
    // before the fault.
    const OFFSET = 5
    let mutable n: integer = 0
    (n, err) = memcopy(data[OFFSET..], ([byte])::with_length(data.length()))
    if err == nil {
        log::fatal("no error from memcopy across memory hole")
    }
    {
        let expect = data.length() / 2 - OFFSET
        if n != expect {
            log::fatalf("memcopy returned %d, want %d", n, expect)
        }
    }
}
