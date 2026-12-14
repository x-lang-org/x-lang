// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/sysrand/rand_test.go
module sysrand

import bytes
import compress.flate
import internal.testenv
import os
import runtime
import sync
import testing

export function test_read(mutable t: &testing::T) {
    let mutable b = ([byte])::with_length(40 << 20)
    read(b)
    if testing::short() {
        b = b[b.length() - 100_000..]
    }
    let mutable z = bytes::Buffer {}
    let (mutable f, _) = flate::new_writer(&z, 5)
    f.write(b)
    f.close()
    if z.len() < b.length() * 99 / 100 {
        t.common.fatalf("Compressed %d -> %d", b.length(), z.len())
    }
}

export function test_read_byte_values(t: &testing::T) {
    let b = ([byte])::with_length(1)
    let mutable v = ({byte: boolean})::new()
    loop {
        read(b)
        v[b[0]] = true
        if v.length() == 256 {
            break
        }
    }
}

export function test_read_empty(t: &testing::T) {
    read(([byte])::with_length(0))
    read(nil)
}

export function test_concurrent_read(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    const N = 100
    const M = 1000
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                defer wg.done()
                {
                    let mutable i = 0
                    while i < M {
                        let b = ([byte])::with_length(32)
                        read(b)
                        i += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

// test_no_urandom_fallback ensures the urandom fallback is not reached in
// normal operations.
export function test_no_urandom_fallback(mutable t: &testing::T) {
    let mutable expect_fallback = false
    if runtime::GOOS == "aix" {
        expect_fallback = true
    }
    if os::getenv("GO_GETRANDOM_DISABLED") == "1" {
        expect_fallback = true
    }
    read(([byte])::with_length(1))
    if urandom_file != nil and not expect_fallback {
        t.common.error("/dev/urandom fallback used unexpectedly")
        t.common.log("note: if this test fails, it may be because the system does not have getrandom(2)")
    }
    if urandom_file == nil and expect_fallback {
        t.common.error("/dev/urandom fallback not used as expected")
    }
}

export function test_read_error(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test in short mode")
    }
    if os::getenv("GO_TEST_READ_ERROR") == "1" {
        testing_only_fail_read = true
        read(([byte])::with_length(32))
        t.common.error("Read did not crash")
        return
    }
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestReadError$", "-test.v")
    cmd.env = os::environ().appending("GO_TEST_READ_ERROR=1")
    let (out, err) = cmd.combined_output()
    if err == nil {
        t.common.error("subprocess succeeded unexpectedly")
    }
    let exp = "fatal error: crypto/rand: failed to read random data"
    if not bytes::contains(out, exp as [byte]) {
        t.common.errorf("subprocess output does not contain %q: %s", exp, out)
    }
}
