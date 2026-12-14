// run
//x:build (linux || darwin) && !(386 || arm || mips || mipsle)
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79874.x
module main

import encoding.binary
import fmt
import syscall
import unsafe

const L = 1 << 34

//x:noinline
function bug(s: [byte]) -> [byte] {
    if s.length() < L + 8 {
        panic("too short")
    }
    return s[min(L, s.length())..]
}

function main() {
    let page_size = syscall::getpagesize()
    let (mutable s, err) = syscall::mmap(-1, 0, L + page_size, syscall::PROT_READ, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        panic(err)
    }
    {
        let err = syscall::mprotect(unsafe::slice(&s[L], page_size), syscall::PROT_READ | syscall::PROT_WRITE)
        if err != nil {
            panic(err)
        }
    }
    // Write without using s[l:] otherwise the same bug happens here and in bug making the test pass even if the bug is present.
    const SENTINEL: uint64 = 0x1122334455667788
    {
        let mutable i = 0
        while i < 8 {
            s[L + i] = (SENTINEL >> (8 * i)) as byte
            i += 1
        }
    }
    {
        let v = binary::little_endian.uint64(bug(s))
        if v != SENTINEL {
            panic(fmt::sprintf("got %x, want %x", v, SENTINEL))
        }
    }
}
