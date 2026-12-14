// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rand/rand_test.go
module rand

import bytes
import compress.flate
import crypto.internal.cryptotest
import crypto.internal.rand
import errors
import internal.testenv
import io
import os
import reflect
import sync
import testing
import testing.synctest

function test_read_and_reader(mutable t: &testing::T, f: (&testing::T, ([byte]) -> (integer, Error)) -> unit) {
    t.run("Read", function(t: &testing::T) {
        f(t, read)
    })
    t.run("Reader.Read", function(t: &testing::T) {
        f(t, reader.read)
    })
}

export function test_read(t: &testing::T) {
    test_read_and_reader(t, test_read_inner)
}

function test_read_inner(mutable t: &testing::T, read: ([byte]) -> (integer, Error)) {
    let mutable n: integer = 4e6
    if testing::short() {
        n = 1e5
    }
    let b = ([byte])::with_length(n)
    let mutable err: Error = nil
    (n, err) = read(b)
    if n != b.length() or err != nil {
        t.common.fatalf("Read(buf) = %d, %s", n, err)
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
    test_read_and_reader(t, test_read_byte_values_inner)
}

function test_read_byte_values_inner(mutable t: &testing::T, read: ([byte]) -> (integer, Error)) {
    let b = ([byte])::with_length(1)
    let mutable v = ({byte: boolean})::new()
    loop {
        let (n, err) = read(b)
        if n != 1 or err != nil {
            t.common.fatalf("Read(b) = %d, %v", n, err)
        }
        v[b[0]] = true
        if v.length() == 256 {
            break
        }
    }
}

export function test_large_read(t: &testing::T) {
    test_read_and_reader(t, test_large_read_inner)
}

function test_large_read_inner(mutable t: &testing::T, read: ([byte]) -> (integer, Error)) {
    let b = ([byte])::with_length(40 << 20)
    {
        let (n, err) = read(b)
        if err != nil {
            t.common.fatal(err)
        } else if n != b.length() {
            t.common.fatalf("Read(b) = %d, want %d", n, b.length())
        }
    }
}

export function test_read_empty(t: &testing::T) {
    test_read_and_reader(t, test_read_empty_inner)
}

function test_read_empty_inner(mutable t: &testing::T, read: ([byte]) -> (integer, Error)) {
    let (mutable n, mutable err) = read(([byte])::with_length(0))
    if n != 0 or err != nil {
        t.common.fatalf("Read(make([]byte, 0)) = %d, %v", n, err)
    }
    (n, err) = read(nil)
    if n != 0 or err != nil {
        t.common.fatalf("Read(nil) = %d, %v", n, err)
    }
}

type ReaderFunc = ([byte]) -> (integer, Error)

export function (f: ReaderFunc).read(b: [byte]) -> (integer, Error) {
    return f(b)
}

export function test_read_uses_reader(mutable t: &testing::T) {
    let mutable called: boolean = false
    defer function(r: io::Reader) {
        reader = r
    }(reader)
    reader = function(b: [byte]) -> (integer, Error) {
        called = true
        return (b.length(), nil)
    } as ReaderFunc
    let (n, err) = read(([byte])::with_length(32))
    if n != 32 or err != nil {
        t.common.fatalf("Read(make([]byte, 32)) = %d, %v", n, err)
    }
    if not called {
        t.common.error("Read did not use Reader")
    }
}

export function test_concurrent_read(t: &testing::T) {
    test_read_and_reader(t, test_concurrent_read_inner)
}

function test_concurrent_read_inner(mutable t: &testing::T, read: ([byte]) -> (integer, Error)) {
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
                        let (n, err) = read(b)
                        if n != 32 or err != nil {
                            t.common.errorf("Read = %d, %v", n, err)
                        }
                        i += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

let mutable sink: byte = 0

export function test_allocations(mutable t: &testing::T) {
    cryptotest::skip_test_allocations(t)
    let n = testing::allocs_per_run(10, function() {
        let buf = ([byte])::with_length(32)
        read(buf)
        sink ^= buf[0]
    }) as integer
    if n > 0 {
        t.common.errorf("allocs = %d, want 0", n)
    }
}

export function test_read_error(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test in short mode")
    }
    if os::getenv("GO_TEST_READ_ERROR") == "1" {
        defer function(r: io::Reader) {
            reader = r
        }(reader)
        reader = function(_: [byte]) -> (integer, Error) {
            return (0, errors::new("error"))
        } as ReaderFunc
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

export function test_synctest(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        read(([byte])::with_length(32))
        read(([byte])::with_length(32))
    })
}

export function benchmark_read(mutable b: &testing::B) {
    b.run("4", function(b: &testing::B) {
        benchmark_read_inner(b, 4)
    })
    b.run("32", function(b: &testing::B) {
        benchmark_read_inner(b, 32)
    })
    b.run("4K", function(b: &testing::B) {
        benchmark_read_inner(b, 4 << 10)
    })
}

function benchmark_read_inner(mutable b: &testing::B, size: integer) {
    b.set_bytes(size as int64)
    let buf = ([byte])::with_length(size)
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = read(buf)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function test_default_reader(mutable t: &testing::T) {
    if not rand::is_default_reader(reader) {
        t.common.error("rand.IsDefaultReader(Reader) == False")
    }
    let typ = reflect::value_of(reader).type()
    for method in typ.methods() {
        if method.name == "Read" {
            continue
        }
        if method.is_exported() {
            t.common.fatal("unexpected exported method")
        }
    }
    for field in typ.fields() {
        if field.is_exported() {
            t.common.fatal("unexpected exported field")
        }
    }
}
