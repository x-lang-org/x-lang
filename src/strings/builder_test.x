// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/strings/builder_test.x
module strings_test

import bytes
import internal.asan
import strings as .
import testing
import unicode.utf8
import strings as strings_pkg

function check(mutable t: &testing::T, mutable b: &Builder, want: string) {
    t.helper()
    let got = b.string()
    if got != want {
        t.errorf("String: got %#q; want %#q", got, want)
        return
    }
    {
        let n = b.len()
        if n != got.length() {
            t.errorf("Len: got %d; but len(String()) is %d", n, got.length())
        }
    }
    {
        let n = b.cap()
        if n < got.length() {
            t.errorf("Cap: got %d; but len(String()) is %d", n, got.length())
        }
    }
}

export function test_builder(mutable t: &testing::T) {
    let mutable b: Builder = strings_pkg::Builder {}
    check(t, &b, "")
    let (mutable n, mutable err) = b.write_string("hello")
    if err != nil or n != 5 {
        t.errorf("WriteString: got %d,%s; want 5,nil", n, err)
    }
    check(t, &b, "hello")
    {
        err = b.write_byte(' ')
        if err != nil {
            t.errorf("WriteByte: %s", err)
        }
    }
    check(t, &b, "hello ")
    (n, err) = b.write_string("world")
    if err != nil or n != 5 {
        t.errorf("WriteString: got %d,%s; want 5,nil", n, err)
    }
    check(t, &b, "hello world")
}

export function test_builder_string(mutable t: &testing::T) {
    let mutable b: Builder = strings_pkg::Builder {}
    b.write_string("alpha")
    check(t, &b, "alpha")
    let s1 = b.string()
    b.write_string("beta")
    check(t, &b, "alphabeta")
    let s2 = b.string()
    b.write_string("gamma")
    check(t, &b, "alphabetagamma")
    let s3 = b.string()
    {
        let want = "alpha"
        if s1 != want {
            t.errorf("first String result is now %q; want %q", s1, want)
        }
    }
    {
        let want = "alphabeta"
        if s2 != want {
            t.errorf("second String result is now %q; want %q", s2, want)
        }
    }
    {
        let want = "alphabetagamma"
        if s3 != want {
            t.errorf("third String result is now %q; want %q", s3, want)
        }
    }
}

export function test_builder_reset(mutable t: &testing::T) {
    let mutable b: Builder = strings_pkg::Builder {}
    check(t, &b, "")
    b.write_string("aaa")
    let s = b.string()
    check(t, &b, "aaa")
    b.reset()
    check(t, &b, "")
    b.write_string("bbb")
    check(t, &b, "bbb")
    {
        let want = "aaa"
        if s != want {
            t.errorf("previous String result changed after Reset: got %q; want %q", s, want)
        }
    }
}

export function test_builder_grow(mutable t: &testing::T) {
    for grow_len in (([integer]) { 0, 100, 1000, 10000, 100000 }) {
        if asan::ENABLED {
            t.logf("skipping allocs check for growLen %d: extra allocs with -asan; see #70079", grow_len)
            continue
        }
        let p = bytes::repeat(['a'], grow_len)
        let allocs = testing::allocs_per_run(100, function() {
            let mutable b: Builder = strings_pkg::Builder {}
            b.grow(grow_len)
            if b.cap() < grow_len {
                t.fatalf("growLen=%d: Cap() is lower than growLen", grow_len)
            }
            b.write(p)
            if b.string() != p as string {
                t.fatalf("growLen=%d: bad data written after Grow", grow_len)
            }
        })
        let mutable want_allocs = 1
        if grow_len == 0 {
            want_allocs = 0
        }
        {
            let g = allocs as integer
            let w = want_allocs
            if g != w {
                t.errorf("growLen=%d: got %d allocs during Write; want %v", grow_len, g, w)
            }
        }
    }
    let mutable a: Builder = strings_pkg::Builder {}
    let n = -1
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.errorf("a.Grow(%d) should panic()", n)
            }
        }
    }()
    a.grow(n)
}

export function test_builder_write2(mutable t: &testing::T) {
    const S0 = "hello 世界"
    for tt in (([struct { name: string, fn: (&Builder) -> (integer, Error), n: integer, want: string }]) { struct { name: string, fn: (&strings_pkg::Builder) -> (integer, Error), n: integer, want: string } {
        name: "Write",
        fn: function(mutable b: &Builder) -> (integer, Error) {
            return b.write(S0 as [byte])
        },
        n: S0.length(),
        want: S0,
    }, struct { name: string, fn: (&strings_pkg::Builder) -> (integer, Error), n: integer, want: string } {
        name: "WriteRune",
        fn: function(mutable b: &Builder) -> (integer, Error) {
            return b.write_rune('a')
        },
        n: 1,
        want: "a",
    }, struct { name: string, fn: (&strings_pkg::Builder) -> (integer, Error), n: integer, want: string } {
        name: "WriteRuneWide",
        fn: function(mutable b: &Builder) -> (integer, Error) {
            return b.write_rune('世')
        },
        n: 3,
        want: "世",
    }, struct { name: string, fn: (&strings_pkg::Builder) -> (integer, Error), n: integer, want: string } {
        name: "WriteString",
        fn: function(mutable b: &Builder) -> (integer, Error) {
            return b.write_string(S0)
        },
        n: S0.length(),
        want: S0,
    } }) {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable b: Builder = strings_pkg::Builder {}
            let (mutable n, mutable err) = tt.fn(&b)
            if err != nil {
                t.fatalf("first call: got %s", err)
            }
            if n != tt.n {
                t.errorf("first call: got n=%d; want %d", n, tt.n)
            }
            check(t, &b, tt.want)
            (n, err) = tt.fn(&b)
            if err != nil {
                t.fatalf("second call: got %s", err)
            }
            if n != tt.n {
                t.errorf("second call: got n=%d; want %d", n, tt.n)
            }
            check(t, &b, tt.want + tt.want)
        })
    }
}

export function test_builder_write_byte(mutable t: &testing::T) {
    let mutable b: Builder = strings_pkg::Builder {}
    {
        let err = b.write_byte('a')
        if err != nil {
            t.error(err)
        }
    }
    {
        let err = b.write_byte(0)
        if err != nil {
            t.error(err)
        }
    }
    check(t, &b, "a\x00")
}

export function test_builder_allocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates more with -asan; see #70079")
    }
    let n = testing::allocs_per_run(10000, function() {
        let mutable b: Builder = strings_pkg::Builder {}
        b.grow(5)
        b.write_string("abcde")
        _ = b.string()
    })
    if n != 1 {
        t.errorf("Builder allocs = %v; want 1", n)
    }
}

export function test_builder_copy_panic(mutable t: &testing::T) {
    let tests: [struct { name: string, fn: () -> unit, want_panic: boolean }] = [struct { name: string, fn: () -> unit, want_panic: boolean } { name: "String", want_panic: false, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write_byte('x')
        let mutable b = a
        _ = b.string()
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "Len", want_panic: false, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write_byte('x')
        let mutable b = a
        b.len()
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "Cap", want_panic: false, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write_byte('x')
        let mutable b = a
        b.cap()
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "Reset", want_panic: false, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write_byte('x')
        let mutable b = a
        b.reset()
        b.write_byte('y')
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "Write", want_panic: true, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write("x" as [byte])
        let mutable b = a
        b.write("y" as [byte])
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "WriteByte", want_panic: true, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write_byte('x')
        let mutable b = a
        b.write_byte('y')
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "WriteString", want_panic: true, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write_string("x")
        let mutable b = a
        b.write_string("y")
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "WriteRune", want_panic: true, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.write_rune('x')
        let mutable b = a
        b.write_rune('y')
    } }, struct { name: string, fn: () -> unit, want_panic: boolean } { name: "Grow", want_panic: true, fn: function() {
        let mutable a: Builder = strings_pkg::Builder {}
        a.grow(1)
        let mutable b = a
        b.grow(2)
    } }]
    for tt in tests {
        let did_panic = Channel<boolean>::new()
        concurrently { function() {
            defer function() {
                did_panic.send(recover() != nil)
            }()
            tt.fn()
        }() }
        {
            let got = did_panic.receive()
            if got != tt.want_panic {
                t.errorf("%s: panicked = %v; want %v", tt.name, got, tt.want_panic)
            }
        }
    }
}

export function test_builder_write_invalid_rune(t: &testing::T) {
    for r in (([character]) { -1, utf8::MAX_RUNE + 1 }) {
        let mutable b: Builder = strings_pkg::Builder {}
        b.write_rune(r)
        check(t, &b, "\uFFFD")
    }
}

let some_bytes = "some bytes sdljlk jsklj3lkjlk djlkjw" as [byte]

let mutable sink_s: string

function benchmark_builder(mutable b: &testing::B, f: (&testing::B, integer, boolean) -> unit) {
    b.run("1Write_NoGrow", function(mutable b: &testing::B) {
        b.report_allocs()
        f(b, 1, false)
    })
    b.run("3Write_NoGrow", function(mutable b: &testing::B) {
        b.report_allocs()
        f(b, 3, false)
    })
    b.run("3Write_Grow", function(mutable b: &testing::B) {
        b.report_allocs()
        f(b, 3, true)
    })
}

export function benchmark_build_string_builder(b: &testing::B) {
    benchmark_builder(b, function(b: &testing::B, num_write: integer, grow: boolean) {
        {
            let mutable i = 0
            while i < b.n {
                let mutable buf: Builder = strings_pkg::Builder {}
                if grow {
                    buf.grow(some_bytes.length() * num_write)
                }
                {
                    let mutable i = 0
                    while i < num_write {
                        buf.write(some_bytes)
                        i += 1
                    }
                }
                sink_s = buf.string()
                i += 1
            }
        }
    })
}

export function benchmark_build_string_write_string(b: &testing::B) {
    let some_string = some_bytes as string
    benchmark_builder(b, function(b: &testing::B, num_write: integer, grow: boolean) {
        {
            let mutable i = 0
            while i < b.n {
                let mutable buf: Builder = strings_pkg::Builder {}
                if grow {
                    buf.grow(some_string.length() * num_write)
                }
                {
                    let mutable i = 0
                    while i < num_write {
                        buf.write_string(some_string)
                        i += 1
                    }
                }
                sink_s = buf.string()
                i += 1
            }
        }
    })
}

export function benchmark_build_string_byte_buffer(b: &testing::B) {
    benchmark_builder(b, function(b: &testing::B, num_write: integer, grow: boolean) {
        {
            let mutable i = 0
            while i < b.n {
                let mutable buf = bytes::Buffer {}
                if grow {
                    buf.grow(some_bytes.length() * num_write)
                }
                {
                    let mutable i = 0
                    while i < num_write {
                        buf.write(some_bytes)
                        i += 1
                    }
                }
                sink_s = buf.string()
                i += 1
            }
        }
    })
}

export function test_builder_grow_sizeclasses(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates more with -asan; see #70079")
    }
    let s = repeat("a", 19)
    let allocs = testing::allocs_per_run(100, function() {
        let mutable b: Builder = strings_pkg::Builder {}
        b.grow(18)
        b.write_string(s)
        _ = b.string()
    })
    if allocs > 1 {
        t.fatalf("unexpected amount of allocations: %v, want: 1", allocs)
    }
}
