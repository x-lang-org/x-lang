// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/index/suffixarray/suffixarray_test.go
module suffixarray

import bytes
import fmt
import io.fs
import math.rand
import os
import path.filepath
import regexp
import slices
import sort
import strings
import testing

struct TestCase {
    name: string,
    source: string,
    patterns: [string],
}

let test_cases: [TestCase] = [TestCase { name: "empty string", source: "", patterns: ["", "foo", "(foo)", ".*", "a*"] }, TestCase { name: "all a's", source: "aaaaaaaaaa", patterns: [
    "", "a", "aa", "aaa", "aaaa", "aaaaa", "aaaaaa", "aaaaaaa", "aaaaaaaa", "aaaaaaaaa",
    "aaaaaaaaaa", "aaaaaaaaaaa", ".", ".*", "a+", "aa+", "aaaa[b]?", "aaa*"
] }, TestCase { name: "abc", source: "abc", patterns: ["a", "b", "c", "ab", "bc", "abc", "a.c", "a(b|c)", "abc?"] }, TestCase { name: "barbara*3", source: "barbarabarbarabarbara", patterns: ["a", "bar", "rab", "arab", "barbar", "bara?bar"] }, TestCase { name: "typing drill", source: "Now is the time for all good men to come to the aid of their country.", patterns: [
    "Now", "the time", "to come the aid",
    "is the time for all good men to come to the aid of their", "to (come|the)?"
] }, TestCase { name: "godoc simulation", source: "package main\n\nimport(\n    \"rand\"\n    ", patterns: [] }]

// find all occurrences of s in source; report at most n occurrences
function find(src: string, s: string, n: integer) -> [integer] {
    let mutable res: [integer] = nil
    if s != "" and n != 0 {
        {
            let mutable i = -1
            while n < 0 or res.length() < n {
                let j = strings::index(src[i + 1..], s)
                if j < 0 {
                    break
                }
                i += j + 1
                res = res.appending(i)
            }
        }
    }
    return res
}

function test_lookup(mutable t: &testing::T, tc: &TestCase, mutable x: &Index, s: string, n: integer) {
    let res = x.lookup(s as [byte], n)
    let exp = find(tc.source, s, n)
    if res.length() != exp.length() {
        t.common.errorf("test %q, lookup %q (n = %d): expected %d results; got %d", tc.name, s, n, exp.length(), res.length())
    }
    slices::sort(res)
    for (i, r) in res {
        if r < 0 or tc.source.length() <= r {
            t.common.errorf("test %q, lookup %q, result %d (n = %d): index %d out of range [0, %d[", tc.name, s, i, n, r, tc.source.length())
        } else if not strings::has_prefix(tc.source[r..], s) {
            t.common.errorf("test %q, lookup %q, result %d (n = %d): index %d not a match", tc.name, s, i, n, r)
        }
        if i > 0 and res[i - 1] == r {
            t.common.errorf("test %q, lookup %q, result %d (n = %d): found duplicate index %d", tc.name, s, i, n, r)
        }
    }
    if n < 0 {
        for (i, r) in res {
            let e = exp[i]
            if r != e {
                t.common.errorf("test %q, lookup %q, result %d: expected index %d; got %d", tc.name, s, i, e, r)
            }
        }
    }
}

function test_find_all_index(mutable t: &testing::T, tc: &TestCase, mutable x: &Index, mutable rx: &regexp::Regexp, n: integer) {
    let res = x.find_all_index(rx, n)
    let exp = rx.find_all_string_index(tc.source, n)
    if res.length() != exp.length() {
        t.common.errorf("test %q, FindAllIndex %q (n = %d): expected %d results; got %d", tc.name, rx, n, exp.length(), res.length())
    }
    for (i, r) in res {
        if r[0] < 0 or r[0] > r[1] or tc.source.length() < r[1] {
            t.common.errorf("test %q, FindAllIndex %q, result %d (n == %d): illegal match [%d, %d]", tc.name, rx, i, n, r[0], r[1])
        } else if not rx.match_string(tc.source[r[0]..<r[1]]) {
            t.common.errorf("test %q, FindAllIndex %q, result %d (n = %d): [%d, %d] not a match", tc.name, rx, i, n, r[0], r[1])
        }
    }
    if n < 0 {
        for (i, r) in res {
            let e = exp[i]
            if r[0] != e[0] or r[1] != e[1] {
                t.common.errorf("test %q, FindAllIndex %q, result %d: expected match [%d, %d]; got [%d, %d]", tc.name, rx, i, e[0], e[1], r[0], r[1])
            }
        }
    }
}

function test_lookups(t: &testing::T, tc: &TestCase, x: &Index, n: integer) {
    for pat in tc.patterns {
        test_lookup(t, tc, x, pat, n)
        {
            let (rx, err) = regexp::compile(pat)
            if err == nil {
                test_find_all_index(t, tc, x, rx, n)
            }
        }
    }
}

// Index_inner is used to hide the sort.Interface
type Index_inner = Index

export function (mutable x: &Index_inner).len() -> integer {
    return x.sa.len()
}

export function (mutable x: &Index_inner).less(i: integer, j: integer) -> boolean {
    return bytes::compare(x.at(i), x.at(j)) < 0
}

export function (mutable x: &Index_inner).swap(i: integer, j: integer) {
    if x.sa.int32 != nil {
        (x.sa.int32[i], x.sa.int32[j]) = (x.sa.int32[j], x.sa.int32[i])
    } else {
        (x.sa.int64[i], x.sa.int64[j]) = (x.sa.int64[j], x.sa.int64[i])
    }
}

function (mutable x: &Index_inner).at(i: integer) -> [byte] {
    return x.data[x.sa.get(i)..]
}

function test_construction(mutable t: &testing::T, tc: &TestCase, x: &Index) {
    if not sort::is_sorted(x as &Index_inner) {
        t.common.errorf("failed testConstruction %s", tc.name)
    }
}

function equal(mutable x: &Index, mutable y: &Index) -> boolean {
    if not bytes::equal(x.data, y.data) {
        return false
    }
    if x.sa.len() != y.sa.len() {
        return false
    }
    let n = x.sa.len()
    {
        let mutable i = 0
        while i < n {
            if x.sa.get(i) != y.sa.get(i) {
                return false
            }
            i += 1
        }
    }
    return true
}

// returns the serialized index size
function test_save_restore(t: testing::TB, tc: &TestCase, mutable x: &Index) -> integer {
    let mutable buf = bytes::Buffer {}
    {
        let err = x.write(&buf)
        if err != nil {
            t.errorf("failed writing index %s (%s)", tc.name, err)
        }
    }
    let size = buf.len()
    let mutable y = Index {}
    {
        let err = y.read(bytes::new_reader(buf.bytes()))
        if err != nil {
            t.errorf("failed reading index %s (%s)", tc.name, err)
        }
    }
    if not equal(x, &y) {
        t.errorf("restored index doesn't match saved index %s", tc.name)
    }
    let old = max_data32
    defer function() {
        max_data32 = old
    }()
    y = Index {}
    max_data32 = REAL_MAX_DATA32
    {
        let err = y.read(bytes::new_reader(buf.bytes()))
        if err != nil {
            t.errorf("failed reading index %s (%s)", tc.name, err)
        }
    }
    if not equal(x, &y) {
        t.errorf("restored index doesn't match saved index %s", tc.name)
    }
    y = Index {}
    max_data32 = -1
    {
        let err = y.read(bytes::new_reader(buf.bytes()))
        if err != nil {
            t.errorf("failed reading index %s (%s)", tc.name, err)
        }
    }
    if not equal(x, &y) {
        t.errorf("restored index doesn't match saved index %s", tc.name)
    }
    return size
}

function test_index(t: &testing::T) {
    for tc in test_cases {
        let x = new(tc.source as [byte])
        test_construction(t, &tc, x)
        test_save_restore(t, &tc, x)
        test_lookups(t, &tc, x, 0)
        test_lookups(t, &tc, x, 1)
        test_lookups(t, &tc, x, 10)
        test_lookups(t, &tc, x, 2e9)
        test_lookups(t, &tc, x, -1)
    }
}

export function test_index32(t: &testing::T) {
    test_index(t)
}

export function test_index64(t: &testing::T) {
    max_data32 = -1
    defer function() {
        max_data32 = REAL_MAX_DATA32
    }()
    test_index(t)
}

export function test_new32(t: &testing::T) {
    test(t, function(x: [byte]) -> [integer] {
        let sa = ([int32])::with_length(x.length())
        text_32(x, sa)
        let mutable out = ([integer])::with_length(sa.length())
        for (i, v) in sa {
            out[i] = v as integer
        }
        return out
    })
}

export function test_new64(t: &testing::T) {
    test(t, function(x: [byte]) -> [integer] {
        let sa = ([int64])::with_length(x.length())
        text_64(x, sa)
        let mutable out = ([integer])::with_length(sa.length())
        for (i, v) in sa {
            out[i] = v as integer
        }
        return out
    })
}

// test tests an arbitrary suffix array construction function.
// Generates many inputs, builds and checks suffix arrays.
function test(mutable t: &testing::T, build: ([byte]) -> [integer]) {
    t.run("ababab...", function(t: &testing::T) {
        let mutable size = 100000
        if testing::short() {
            size = 10000
        }
        let mutable x = ([byte])::with_length(size)
        for i in 0..<x.length() {
            x[i] = "ab"[i % 2]
        }
        test_sa(t, x, build)
    })
    t.run("forcealloc", function(t: &testing::T) {
        let mutable x = ([byte])::with_length_and_capacity(100000, 100001)
        let mutable lo = 1 as byte
        let mutable hi = 255 as byte
        for i in 0..<x.length() {
            if i % 2 == 0 {
                x[i] = lo
            } else {
                x[i] = hi
                hi -= 1
                if hi <= lo {
                    lo += 1
                    if lo == 0 {
                        lo = 1
                    }
                    hi = 255
                }
            }
        }
        x[..<x.capacity()][x.length()] = 0
        test_sa(t, x, build)
    })
    t.run("exhaustive2", function(t: &testing::T) {
        let mutable x = ([byte])::with_length(30)
        let mutable num_fail = 0
        {
            let mutable n = 0
            while n <= 21 {
                if n > 12 and testing::short() {
                    break
                }
                x[n] = 0
                test_rec(t, x[..<n], 0, 2, &num_fail, build)
                n += 1
            }
        }
    })
    t.run("exhaustive3", function(t: &testing::T) {
        let mutable x = ([byte])::with_length(30)
        let mutable num_fail = 0
        {
            let mutable n = 0
            while n <= 14 {
                if n > 8 and testing::short() {
                    break
                }
                x[n] = 0
                test_rec(t, x[..<n], 0, 3, &num_fail, build)
                n += 1
            }
        }
    })
}

// test_rec fills x[i:] with all possible combinations of values in [1,max]
// and then calls testSA(t, x, build) for each one.
function test_rec(mutable t: &testing::T, mutable x: [byte], i: integer, max: integer, mutable num_fail: &integer, build: ([byte]) -> [integer]) {
    if i < x.length() {
        {
            x[i] = 1
            while x[i] <= max as byte {
                test_rec(t, x, i + 1, max, num_fail, build)
                x[i] += 1
            }
        }
        return
    }
    if not test_sa(t, x, build) {
        *num_fail += 1
        if *num_fail >= 10 {
            t.common.errorf("stopping after %d failures", *num_fail)
            t.common.fail_now()
        }
    }
}

// test_sa tests the suffix array build function on the input x.
// It constructs the suffix array and then checks that it is correct.
function test_sa(mutable t: &testing::T, x: [byte], build: ([byte]) -> [integer]) -> boolean {
    defer function() {
        {
            let e = recover()
            if e != nil {
                t.common.logf("build %v", x)
                panic(e)
            }
        }
    }()
    let sa = build(x)
    if sa.length() != x.length() {
        t.common.errorf("build %v: len(sa) = %d, want %d", x, sa.length(), x.length())
        return false
    }
    {
        let mutable i = 0
        while i + 1 < sa.length() {
            if sa[i] < 0 or sa[i] >= x.length() or sa[i + 1] < 0 or sa[i + 1] >= x.length() {
                t.common.errorf("build %s: sa out of range: %v\n", x, sa)
                return false
            }
            if bytes::compare(x[sa[i]..], x[sa[i + 1]..]) >= 0 {
                t.common.errorf("build %v -> %v\nsa[%d:] = %d,%d out of order", x, sa, i, sa[i], sa[i + 1])
                return false
            }
            i += 1
        }
    }
    return true
}

let benchdata = ([byte])::with_length(1e6)

let benchrand = ([byte])::with_length(1e6)

// Of all possible inputs, the random bytes have the least amount of substring
// repetition, and the repeated bytes have the most. For most algorithms,
// the running time of every input will be between these two.
function benchmark_new_inner(mutable b: &testing::B, random: boolean) {
    b.report_allocs()
    b.stop_timer()
    let mutable data = benchdata
    if random {
        data = benchrand
        if data[0] == 0 {
            for i in 0..<data.length() {
                data[i] = rand::intn(256) as byte
            }
        }
    }
    b.start_timer()
    b.set_bytes(data.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            new(data)
            i += 1
        }
    }
}

function make_text(name: string) -> ([byte], Error) {
    let mutable data: [byte] = nil
    when name is {
        "opticks" => {
            let mutable err: Error = nil
            (data, err) = os::read_file("../../testdata/Isaac.Newton-Opticks.txt")
            if err != nil {
                return (nil, err)
            }
        }
        "go" => {
            let err = filepath::walk_dir("../..", function(path: string, info: fs::DirEntry, err: Error) -> Error {
                if err == nil and strings::has_suffix(path, ".go") and not info.is_dir() {
                    let (file, err) = os::read_file(path)
                    if err != nil {
                        return err
                    }
                    data = data.extend(file)
                }
                return nil
            })
            if err != nil {
                return (nil, err)
            }
        }
        "zero" => {
            data = ([byte])::with_length(50e6)
        }
        "rand" => {
            data = ([byte])::with_length(50e6)
            for i in 0..<data.length() {
                data[i] = rand::intn(256) as byte
            }
        }
    }
    return (data, nil)
}

function set_bits(bits: integer) -> () -> unit {
    if bits == 32 {
        max_data32 = REAL_MAX_DATA32
    } else {
        max_data32 = -1
    }
    return function() {
        max_data32 = REAL_MAX_DATA32
    }
}

export function benchmark_new(mutable b: &testing::B) {
    for text in ["opticks", "go", "zero", "rand"] {
        b.run("text=" + text, function(mutable b: &testing::B) {
            let (mutable data, err) = make_text(text)
            if err != nil {
                b.common.fatal(err)
            }
            if testing::short() and data.length() > 5e6 {
                data = data[..<5e6]
            }
            for size in [100e3, 500e3, 1e6, 5e6, 10e6, 50e6] {
                if data.length() < size {
                    continue
                }
                let data = data[..<size]
                let mutable name = fmt::sprintf("%dK", size / 1e3)
                if size >= 1e6 {
                    name = fmt::sprintf("%dM", size / 1e6)
                }
                b.run("size=" + name, function(mutable b: &testing::B) {
                    for bits in [32, 64] {
                        if ~(0 as uint) == 0xffffffff and bits == 64 {
                            continue
                        }
                        b.run(fmt::sprintf("bits=%d", bits), function(mutable b: &testing::B) {
                            let cleanup = set_bits(bits)
                            defer cleanup()
                            b.set_bytes(data.length() as int64)
                            b.report_allocs()
                            {
                                let mutable i = 0
                                while i < b.n {
                                    new(data)
                                    i += 1
                                }
                            }
                        })
                    }
                })
            }
        })
    }
}

export function benchmark_save_restore(mutable b: &testing::B) {
    let mutable r = rand::new(rand::new_source(0x5a77a1))
    let mutable data = ([byte])::with_length(1 << 20)
    for i in 0..<data.length() {
        data[i] = r.intn(256) as byte
    }
    for bits in [32, 64] {
        if ~(0 as uint) == 0xffffffff and bits == 64 {
            continue
        }
        let tc = &TestCase { name: "BenchmarkSaveRestore" }
        b.run(fmt::sprintf("bits=%d", bits), function(mutable b: &testing::B) {
            let cleanup = set_bits(bits)
            defer cleanup()
            b.stop_timer()
            let mutable x = new(data)
            let size = test_save_restore(b, tc, x)
            let mutable buf = bytes::new_buffer(([byte])::with_length(size))
            b.set_bytes(size as int64)
            b.start_timer()
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    buf.reset()
                    {
                        let err = x.write(buf)
                        if err != nil {
                            b.common.fatal(err)
                        }
                    }
                    let mutable y = Index {}
                    {
                        let err = y.read(buf)
                        if err != nil {
                            b.common.fatal(err)
                        }
                    }
                    i += 1
                }
            }
        })
    }
}

export function test_issue53352(mutable t: &testing::T) {
    let data = "x" as [byte]
    let mutable index = new(data)
    let mutable buf = bytes::Buffer {}
    {
        let err = index.write(&buf)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let n = data.length()
    let mutable encoding = buf.bytes()
    {
        let got = encoding[0] as integer
        if got != 2 * n {
            t.common.fatalf("got n = %d; want %d", got, 2 * n)
        }
    }
    let mutable s = 10 + 1
    {
        let got = encoding[10 + n] as integer
        if got != 2 * s {
            t.common.fatalf("got s = %d; want %d", got, 2 * s)
        }
    }
    {
        let err = index.read(bytes::new_buffer(encoding))
        if err != nil {
            t.common.fatal(err)
        }
    }
    s += 1
    encoding = encoding.appending(0)
    encoding[10 + n] = (2 * s) as byte
    {
        let err = index.read(bytes::new_buffer(encoding))
        if err != err_corrupted {
            t.common.fatalf("got %v; want %v", err, err_corrupted)
        }
    }
}

export function test_index_corruption(mutable t: &testing::T) {
    let data = "x" as [byte]
    let mutable index = new(data)
    let mutable buf = bytes::Buffer {}
    {
        let err = index.write(&buf)
        if err != nil {
            t.common.fatal(err)
        }
    }
    buf.bytes()[buf.len() - 1] = data.length() as byte
    {
        let err = index.read(&buf)
        if err != err_corrupted {
            t.common.fatalf("got %v; want %v", err, err_corrupted)
        }
    }
}
