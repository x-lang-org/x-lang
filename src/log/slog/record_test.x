// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/log/slog/record_test.x
module slog

import slices
import strconv
import strings
import testing
import time as time_pkg

export function test_record_attrs(mutable t: &testing::T) {
    let as: [Attr] = [
        int_val("k1", 1), string_val("k2", "foo"), int_val("k3", 3), int64_val("k4", -1),
        float64_val("f", 3.1), uint64_val("u", 999)
    ]
    let r = new_record_with_attrs(as)
    {
        let g = r.num_attrs()
        let w = as.length()
        if g != w {
            t.errorf("NumAttrs: got %d, want %d", g, w)
        }
    }
    {
        let got = attrs_slice(r)
        if not attrs_equal(got, as) {
            t.errorf("got %v, want %v", got, as)
        }
    }
    for stop in (([integer]) { 2, 6 }) {
        let mutable got: [Attr] = nil
        r.attrs(function(a: Attr) -> boolean {
            got = got.appending(a)
            return got.length() < stop
        })
        let want = as[..<stop]
        if not attrs_equal(got, want) {
            t.errorf("got %v, want %v", got, want)
        }
    }
}

export function test_record_source(mutable t: &testing::T) {
    for test in (([struct { depth: integer, want_function: string, want_file: string, want_line_positive: boolean, want_nil: boolean }]) { struct { depth: integer, want_function: string, want_file: string, want_line_positive: boolean, want_nil: boolean } {
        depth: 0,
        want_function: "",
        want_file: "",
        want_line_positive: false,
        want_nil: true,
    }, struct { depth: integer, want_function: string, want_file: string, want_line_positive: boolean, want_nil: boolean } {
        depth: -16,
        want_function: "",
        want_file: "",
        want_line_positive: false,
        want_nil: true,
    }, struct { depth: integer, want_function: string, want_file: string, want_line_positive: boolean, want_nil: boolean } {
        depth: 1,
        want_function: "log/slog.TestRecordSource",
        want_file: "record_test.go",
        want_line_positive: true,
        want_nil: false,
    }, struct { depth: integer, want_function: string, want_file: string, want_line_positive: boolean, want_nil: boolean } {
        depth: 2,
        want_function: "testing.tRunner",
        want_file: "testing.go",
        want_line_positive: true,
        want_nil: false,
    } }) {
        let mutable pc: uintptr = 0
        if test.depth > 0 {
            pc = caller_pc(test.depth + 1)
        }
        let r = new_record(time_pkg::Time {}, 0, "", pc)
        let mutable got = r.source()
        if test.want_nil {
            if got != nil {
                t.errorf("depth %d: got non-nil Source, want nil", test.depth)
            }
            continue
        }
        if got == nil {
            t.errorf("depth %d: got nil Source, want non-nil", test.depth)
            continue
        }
        {
            let i = strings::last_index_byte(got.file, '/')
            if i >= 0 {
                got.file = got.file[i + 1..]
            }
        }
        if got.function != test.want_function or got.file != test.want_file or (got.line > 0) != test.want_line_positive {
            t.errorf("depth %d: got (%q, %q, %d), want (%q, %q, %t)", test.depth, got.function, got.file, got.line, test.want_function, test.want_file, test.want_line_positive)
        }
    }
}

export function test_aliasing_and_clone(mutable t: &testing::T) {
    let int_attrs = function(from: integer, to: integer) -> [Attr] {
        let mutable as: [Attr] = nil
        {
            let mutable i = from
            while i < to {
                as = as.appending(int_val("k", i))
                i += 1
            }
        }
        return as
    }
    let check = function(r: Record, want: [Attr]) {
        t.helper()
        let got = attrs_slice(r)
        if not attrs_equal(got, want) {
            t.errorf("got %v, want %v", got, want)
        }
    }
    let mutable r1 = new_record(time_pkg::Time {}, 0, "", 0)
    r1.add_attrs(int_attrs(0, N_ATTRS_INLINE + 1)...)
    let b = ([Attr])::with_length_and_capacity(r1.back.length(), r1.back.length() + 1)
    b.copy_from(r1.back)
    r1.back = b
    let mutable r2 = r1
    let r1_attrs_before = attrs_slice(r1)
    r1.add_attrs(int_val("p", 0))
    r2.add_attrs(int_val("p", 1))
    check(r1, slices::clip(r1_attrs_before).appending(int_val("p", 0)))
    let r1_attrs = attrs_slice(r1)
    check(r2, slices::clip(r1_attrs_before).appending_all([string_val("!BUG", "AddAttrs unsafely called on copy of Record made without using Record.Clone"), int_val("p", 1)]))
    r2 = r1.clone()
    check(r2, r1_attrs)
    r2.add_attrs(int_val("p", 2))
    check(r1, r1_attrs)
    check(r2, slices::clip(r1_attrs).appending(int_val("p", 2)))
}

function new_record_with_attrs(as: [Attr]) -> Record {
    let mutable r = new_record(time_pkg::now(), LEVEL_INFO, "", 0)
    r.add_attrs(as...)
    return r
}

function attrs_slice(r: Record) -> [Attr] {
    let mutable s = ([Attr])::with_capacity(r.num_attrs())
    r.attrs(function(a: Attr) -> boolean {
        s = s.appending(a)
        return true
    })
    return s
}

function attrs_equal(as1: [Attr], as2: [Attr]) -> boolean {
    return slices::equal_func(as1, as2, Attr::equal)
}

// Currently, pc(2) takes over 400ns, which is too expensive
// to call it for every log message.
export function benchmark_pc(mutable b: &testing::B) {
    {
        let mutable depth_iter_0 = 0
        while depth_iter_0 < 5 {
            let mutable depth = depth_iter_0
            b.run(strconv::itoa(depth), function(mutable b: &testing::B) {
                b.report_allocs()
                let mutable x: uintptr = 0
                {
                    let mutable i = 0
                    while i < b.n {
                        x = caller_pc(depth)
                        i += 1
                    }
                }
                _ = x
            })
            depth_iter_0 += 1
        }
    }
}

export function benchmark_record(b: &testing::B) {
    const N_ATTRS = N_ATTRS_INLINE * 10
    let mutable a = Attr {}
    {
        let mutable i = 0
        while i < b.n {
            let mutable r = new_record(time_pkg::Time {}, LEVEL_INFO, "", 0)
            {
                let mutable j = 0
                while j < N_ATTRS {
                    r.add_attrs(int_val("k", j))
                    j += 1
                }
            }
            r.attrs(function(b: Attr) -> boolean {
                a = b
                return true
            })
            i += 1
        }
    }
    _ = a
}
