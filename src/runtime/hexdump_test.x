// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/hexdump_test.go
module runtime_test

import fmt
import internal.abi
import internal.goarch
import runtime
import slices
import strings
import testing
import unsafe

//go:linkname test_hexdumper runtime.TestHexdumper
export function test_hexdumper(mutable t: &testing::T) {
    let check = function(label: string, mutable got: string, mutable want: string) {
        got = strings::trim_right(got, "\n")
        want = strings::trim_prefix(want, "\n")
        want = strings::trim_right(want, "\n")
        if got != want {
            t.errorf("%s: got\n%s\nwant\n%s", label, got, want)
        }
    }
    let mutable data = ([byte])::with_length(32)
    for i in 0..<data.length() {
        data[i] = 0x10 + (i as byte)
    }
    check("basic", runtime::hexdumper(0, 1, nil, data), "\n           0 1 2 3  4 5 6 7   8 9 a b  c d e f  0123456789abcdef\n00000000: 10111213 14151617  18191a1b 1c1d1e1f  ................\n00000010: 20212223 24252627  28292a2b 2c2d2e2f   !\"#$%&'()*+,-./")
    if not goarch::BIG_ENDIAN {
        check("word=4", runtime::hexdumper(0, 4, nil, data), "\n           3 2 1 0  7 6 5 4   b a 9 8  f e d c  0123456789abcdef\n00000000: 13121110 17161514  1b1a1918 1f1e1d1c  ................\n00000010: 23222120 27262524  2b2a2928 2f2e2d2c   !\"#$%&'()*+,-./")
        check("word=8", runtime::hexdumper(0, 8, nil, data), "\n           7 6 5 4  3 2 1 0   f e d c  b a 9 8  0123456789abcdef\n00000000: 17161514 13121110  1f1e1d1c 1b1a1918  ................\n00000010: 27262524 23222120  2f2e2d2c 2b2a2928   !\"#$%&'()*+,-./")
    }
    check("offset=1", runtime::hexdumper(1, 1, nil, data), "\n           0 1 2 3  4 5 6 7   8 9 a b  c d e f  0123456789abcdef\n00000000:   101112 13141516  1718191a 1b1c1d1e   ...............\n00000010: 1f202122 23242526  2728292a 2b2c2d2e  . !\"#$%&'()*+,-.\n00000020: 2f                                    /")
    if not goarch::BIG_ENDIAN {
        check("offset=1 and word=4", runtime::hexdumper(1, 4, nil, data), "\n           3 2 1 0  7 6 5 4   b a 9 8  f e d c  0123456789abcdef\n00000000: 121110   16151413  1a191817 1e1d1c1b   ...............\n00000010: 2221201f 26252423  2a292827 2e2d2c2b  . !\"#$%&'()*+,-.\n00000020:       2f                              /")
    }
    let mutable partials = ([[byte]])::with_length(0)
    {
        let mutable i = 0
        while i < data.length() {
            partials = partials.appending(data[i..<i + 2])
            i += 2
        }
    }
    check("partials", runtime::hexdumper(1, 1, nil, partials...), "\n           0 1 2 3  4 5 6 7   8 9 a b  c d e f  0123456789abcdef\n00000000:   101112 13141516  1718191a 1b1c1d1e   ...............\n00000010: 1f202122 23242526  2728292a 2b2c2d2e  . !\"#$%&'()*+,-.\n00000020: 2f                                    /")
    check("marks", runtime::hexdumper(0, 1, function(addr: uintptr, start: () -> unit) {
        if addr % 7 == 0 {
            start()
            println("mark")
        }
    }, data), "\n           0 1 2 3  4 5 6 7   8 9 a b  c d e f  0123456789abcdef\n00000000: 10111213 14151617  18191a1b 1c1d1e1f  ................\n          ^ mark\n                         ^ mark\n                                          ^ mark\n00000010: 20212223 24252627  28292a2b 2c2d2e2f   !\"#$%&'()*+,-./\n                     ^ mark\n                                      ^ mark")
    if not goarch::BIG_ENDIAN {
        check("marks and word=4", runtime::hexdumper(0, 4, function(addr: uintptr, start: () -> unit) {
            if addr % 7 == 0 {
                start()
                println("mark")
            }
        }, data), "\n           3 2 1 0  7 6 5 4   b a 9 8  f e d c  0123456789abcdef\n00000000: 13121110 17161514  1b1a1918 1f1e1d1c  ................\n          ^ mark\n00000010: 23222120 27262524  2b2a2928 2f2e2d2c   !\"#$%&'()*+,-./\n                                      ^ mark")
    }
}

//go:linkname test_hexdump_words runtime.TestHexdumpWords
export function test_hexdump_words(mutable t: &testing::T) {
    if goarch::BIG_ENDIAN or goarch::PTR_SIZE != 8 {
        t.skip("requires 64-bit little endian")
    }
    let pc = abi::func_pcabi_internal(test_hexdump_words)
    let mutable pcs = slices::repeat([pc], 3)
    let mutable p = runtime::Pinner {}
    defer p.unpin()
    p.pin(&pcs[0])
    let mutable start = (&pcs[0]) as unsafe::Pointer as uintptr
    start = (start + 15) & ~(15 as uintptr as uintptr)
    let got = runtime::hexdump_words(start, 16)
    let mutable pc_str = fmt::sprintf("%016x", pc)
    pc_str = pc_str[..<8] + " " + pc_str[8..]
    let mutable ascii = ([byte])::with_length(8)
    for i in 0..<ascii.length() {
        let b = (pc >> (8 * i)) as byte
        if b >= ' ' and b <= '~' {
            ascii[i] = b
        } else {
            ascii[i] = '.'
        }
    }
    let mutable want = fmt::sprintf("\n                   7 6 5 4  3 2 1 0   f e d c  b a 9 8  0123456789abcdef\n%016x: %s  %s  %s%s\n                  ^ <runtime_test.TestHexdumpWords+0x0>\n                                     ^ <runtime_test.TestHexdumpWords+0x0>\n", start, pc_str, pc_str, ascii, ascii)
    want = strings::trim_prefix(want, "\n")
    if got != want {
        t.errorf("got\n%s\nwant\n%s", got, want)
    }
}
