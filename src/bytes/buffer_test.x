// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bytes/buffer_test.go
module bytes_test

import bytes as .
import fmt
import internal.testenv
import io
import math.rand
import strconv
import testing
import unicode.utf8

export const N = 10000

let mutable test_string: string = ""

let mutable test_bytes: [byte] = nil

struct NegativeReader {}

export function (r: &NegativeReader).read(_: [byte]) -> (integer, Error) {
    return (-1, nil)
}

function init() {
    test_bytes = ([byte])::with_length(N)
    {
        let mutable i = 0
        while i < N {
            test_bytes[i] = 'a' + ((i % 26) as byte)
            i += 1
        }
    }
    test_string = test_bytes as string
}

// Verify that contents of buf match the string s.
function check(mutable t: &testing::T, testname: string, mutable buf: &Buffer, s: string) {
    let bytes = buf.bytes()
    let str = buf.string()
    if buf.len() != bytes.length() {
        t.common.errorf("%s: buf.Len() == %d, len(buf.Bytes()) == %d", testname, buf.len(), bytes.length())
    }
    if buf.len() != str.length() {
        t.common.errorf("%s: buf.Len() == %d, len(buf.String()) == %d", testname, buf.len(), str.length())
    }
    if buf.len() != s.length() {
        t.common.errorf("%s: buf.Len() == %d, len(s) == %d", testname, buf.len(), s.length())
    }
    if bytes as string != s {
        t.common.errorf("%s: string(buf.Bytes()) == %q, s == %q", testname, bytes as string, s)
    }
}

// Fill buf through n writes of string fus.
// The initial contents of buf corresponds to the string s;
// the result is the final contents of buf returned as a string.
function fill_string(mutable t: &testing::T, testname: string, mutable buf: &Buffer, mutable s: string, mutable n: integer, fus: string) -> string {
    check(t, testname + " (fill 1)", buf, s)
    while n > 0 {
        let (m, err) = buf.write_string(fus)
        if m != fus.length() {
            t.common.errorf(testname + " (fill 2): m == %d, expected %d", m, fus.length())
        }
        if err != nil {
            t.common.errorf(testname + " (fill 3): err should always be nil, found err == %s", err)
        }
        s += fus
        check(t, testname + " (fill 4)", buf, s)
        n -= 1
    }
    return s
}

// Fill buf through n writes of byte slice fub.
// The initial contents of buf corresponds to the string s;
// the result is the final contents of buf returned as a string.
function fill_bytes(mutable t: &testing::T, testname: string, mutable buf: &Buffer, mutable s: string, mutable n: integer, fub: [byte]) -> string {
    check(t, testname + " (fill 1)", buf, s)
    while n > 0 {
        let (m, err) = buf.write(fub)
        if m != fub.length() {
            t.common.errorf(testname + " (fill 2): m == %d, expected %d", m, fub.length())
        }
        if err != nil {
            t.common.errorf(testname + " (fill 3): err should always be nil, found err == %s", err)
        }
        s += fub as string
        check(t, testname + " (fill 4)", buf, s)
        n -= 1
    }
    return s
}

export function test_new_buffer(t: &testing::T) {
    let buf = new_buffer(test_bytes)
    check(t, "NewBuffer", buf, test_string)
}

let mutable buf: Buffer = bytes::Buffer {}

// Calling NewBuffer and immediately shallow copying the Buffer struct
// should not result in any allocations.
// This can be used to reset the underlying [byte] of an existing Buffer.
export function test_new_buffer_shallow(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    let n = testing::allocs_per_run(1000, function() {
        buf = *new_buffer(test_bytes)
    })
    if n > 0 {
        t.common.errorf("allocations occurred while shallow copying")
    }
    check(t, "NewBuffer", &buf, test_string)
}

export function test_new_buffer_string(t: &testing::T) {
    let buf = new_buffer_string(test_string)
    check(t, "NewBufferString", buf, test_string)
}

// Empty buf through repeated reads into fub.
// The initial contents of buf corresponds to the string s.
function empty(mutable t: &testing::T, testname: string, mutable buf: &Buffer, mutable s: string, fub: [byte]) {
    check(t, testname + " (empty 1)", buf, s)
    loop {
        let (n, err) = buf.read(fub)
        if n == 0 {
            break
        }
        if err != nil {
            t.common.errorf(testname + " (empty 2): err should always be nil, found err == %s", err)
        }
        s = s[n..]
        check(t, testname + " (empty 3)", buf, s)
    }
    check(t, testname + " (empty 4)", buf, "")
}

export function test_basic_operations(mutable t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    {
        let mutable i = 0
        while i < 5 {
            check(t, "TestBasicOperations (1)", &buf, "")
            buf.reset()
            check(t, "TestBasicOperations (2)", &buf, "")
            buf.truncate(0)
            check(t, "TestBasicOperations (3)", &buf, "")
            let (mutable n, mutable err) = buf.write(test_bytes[0..<1])
            {
                let want = 1
                if err != nil or n != want {
                    t.common.errorf("Write: got (%d, %v), want (%d, %v)", n, err, want, nil)
                }
            }
            check(t, "TestBasicOperations (4)", &buf, "a")
            buf.write_byte(test_string[1])
            check(t, "TestBasicOperations (5)", &buf, "ab")
            (n, err) = buf.write(test_bytes[2..<26])
            {
                let want = 24
                if err != nil or n != want {
                    t.common.errorf("Write: got (%d, %v), want (%d, %v)", n, err, want, nil)
                }
            }
            check(t, "TestBasicOperations (6)", &buf, test_string[0..<26])
            buf.truncate(26)
            check(t, "TestBasicOperations (7)", &buf, test_string[0..<26])
            buf.truncate(20)
            check(t, "TestBasicOperations (8)", &buf, test_string[0..<20])
            empty(t, "TestBasicOperations (9)", &buf, test_string[0..<20], ([byte])::with_length(5))
            empty(t, "TestBasicOperations (10)", &buf, "", ([byte])::with_length(100))
            buf.write_byte(test_string[1])
            let mutable c: byte = 0
            (c, err) = buf.read_byte()
            {
                let want = test_string[1]
                if err != nil or c != want {
                    t.common.errorf("ReadByte: got (%q, %v), want (%q, %v)", c, err, want, nil)
                }
            }
            (c, err) = buf.read_byte()
            if err != io::eof {
                t.common.errorf("ReadByte: got (%q, %v), want (%q, %v)", c, err, 0 as byte, io::eof)
            }
            i += 1
        }
    }
}

export function test_large_string_writes(t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    let mutable limit = 30
    if testing::short() {
        limit = 9
    }
    {
        let mutable i = 3
        while i < limit {
            let s = fill_string(t, "TestLargeWrites (1)", &buf, "", 5, test_string)
            empty(t, "TestLargeStringWrites (2)", &buf, s, ([byte])::with_length(test_string.length() / i))
            i += 3
        }
    }
    check(t, "TestLargeStringWrites (3)", &buf, "")
}

export function test_large_byte_writes(t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    let mutable limit = 30
    if testing::short() {
        limit = 9
    }
    {
        let mutable i = 3
        while i < limit {
            let s = fill_bytes(t, "TestLargeWrites (1)", &buf, "", 5, test_bytes)
            empty(t, "TestLargeByteWrites (2)", &buf, s, ([byte])::with_length(test_string.length() / i))
            i += 3
        }
    }
    check(t, "TestLargeByteWrites (3)", &buf, "")
}

export function test_large_string_reads(t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    {
        let mutable i = 3
        while i < 30 {
            let s = fill_string(t, "TestLargeReads (1)", &buf, "", 5, test_string[..<test_string.length() / i])
            empty(t, "TestLargeReads (2)", &buf, s, ([byte])::with_length(test_string.length()))
            i += 3
        }
    }
    check(t, "TestLargeStringReads (3)", &buf, "")
}

export function test_large_byte_reads(t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    {
        let mutable i = 3
        while i < 30 {
            let s = fill_bytes(t, "TestLargeReads (1)", &buf, "", 5, test_bytes[..<test_bytes.length() / i])
            empty(t, "TestLargeReads (2)", &buf, s, ([byte])::with_length(test_string.length()))
            i += 3
        }
    }
    check(t, "TestLargeByteReads (3)", &buf, "")
}

export function test_mixed_reads_and_writes(t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    let mutable s = ""
    {
        let mutable i = 0
        while i < 50 {
            let wlen = rand::intn(test_string.length())
            if i % 2 == 0 {
                s = fill_string(t, "TestMixedReadsAndWrites (1)", &buf, s, 1, test_string[0..<wlen])
            } else {
                s = fill_bytes(t, "TestMixedReadsAndWrites (1)", &buf, s, 1, test_bytes[0..<wlen])
            }
            let rlen = rand::intn(test_string.length())
            let fub = ([byte])::with_length(rlen)
            let (n, _) = buf.read(fub)
            s = s[n..]
            i += 1
        }
    }
    empty(t, "TestMixedReadsAndWrites (2)", &buf, s, ([byte])::with_length(buf.len()))
}

export function test_cap_with_preallocated_slice(mutable t: &testing::T) {
    let mutable buf = new_buffer(([byte])::with_length(10))
    let n = buf.cap()
    if n != 10 {
        t.common.errorf("expected 10, got %d", n)
    }
}

export function test_cap_with_slice_and_written_data(mutable t: &testing::T) {
    let mutable buf = new_buffer(([byte])::with_capacity(10))
    buf.write("test" as [byte])
    let n = buf.cap()
    if n != 10 {
        t.common.errorf("expected 10, got %d", n)
    }
}

export function test_nil(mutable t: &testing::T) {
    let mutable b: &Buffer = nil
    if b.string() != "<nil>" {
        t.common.errorf("expected <nil>; got %q", b.string())
    }
}

export function test_read_from(t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    {
        let mutable i = 3
        while i < 30 {
            let s = fill_bytes(t, "TestReadFrom (1)", &buf, "", 5, test_bytes[..<test_bytes.length() / i])
            let mutable b: Buffer = bytes::Buffer {}
            b.read_from(&buf)
            empty(t, "TestReadFrom (2)", &b, s, ([byte])::with_length(test_string.length()))
            i += 3
        }
    }
}

struct PanicReader {
    panic: boolean,
}

export function (r: PanicReader).read(p: [byte]) -> (integer, Error) {
    if r.panic {
        panic("oops")
    }
    return (0, io::eof)
}

// Make sure that an empty Buffer remains empty when
// it is "grown" before a Read that panics
export function test_read_from_panic_reader(mutable t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    let (i, err) = buf.read_from(PanicReader {})
    if err != nil {
        t.common.fatal(err)
    }
    if i != 0 {
        t.common.fatalf("unexpected return from bytes.ReadFrom (1): got: %d, want %d", i, 0)
    }
    check(t, "TestReadFromPanicReader (1)", &buf, "")
    let mutable buf2: Buffer = bytes::Buffer {}
    defer function() {
        recover()
        check(t, "TestReadFromPanicReader (2)", &buf2, "")
    }()
    buf2.read_from(PanicReader { panic: true })
}

export function test_read_from_negative_reader(mutable t: &testing::T) {
    let mutable b: Buffer = bytes::Buffer {}
    defer function() {
        when recover() is {
            nil => {
                t.common.fatal("bytes.Buffer.ReadFrom didn't panic")
            }
            Error as err => {
                let want_error = "bytes.Buffer: reader returned negative count from Read"
                if err.error() != want_error {
                    t.common.fatalf("recovered panic: got %v, want %v", err.error(), want_error)
                }
            }
            _ => {
                t.common.fatalf("unexpected panic value: %#v", err)
            }
        }
    }()
    b.read_from(&NegativeReader {})
}

export function test_write_to(t: &testing::T) {
    let mutable buf: Buffer = bytes::Buffer {}
    {
        let mutable i = 3
        while i < 30 {
            let s = fill_bytes(t, "TestWriteTo (1)", &buf, "", 5, test_bytes[..<test_bytes.length() / i])
            let mutable b: Buffer = bytes::Buffer {}
            buf.write_to(&b)
            empty(t, "TestWriteTo (2)", &b, s, ([byte])::with_length(test_string.length()))
            i += 3
        }
    }
}

export function test_write_append(mutable t: &testing::T) {
    let mutable got: Buffer = bytes::Buffer {}
    let mutable want: [byte] = nil
    {
        let mutable i = 0
        while i < 1000 {
            let mutable b = got.available_buffer()
            b = strconv::append_int(b, i as int64, 10)
            want = strconv::append_int(want, i as int64, 10)
            got.write(b)
            i += 1
        }
    }
    if not equal(got.bytes(), want) {
        t.common.fatalf("Bytes() = %q, want %q", &got, want)
    }
    let n = testing::allocs_per_run(100, function() {
        got.reset()
        {
            let mutable i = 0
            while i < 1000 {
                let mutable b = got.available_buffer()
                b = strconv::append_int(b, i as int64, 10)
                got.write(b)
                i += 1
            }
        }
    })
    if n > 0 {
        t.common.errorf("allocations occurred while appending")
    }
}

export function test_rune_io(mutable t: &testing::T) {
    const N_RUNE = 1000
    let mutable b = ([byte])::with_length(utf8::UTF_MAX * N_RUNE)
    let mutable buf: Buffer = bytes::Buffer {}
    let mutable n = 0
    {
        let mutable r = 0 as character
        while r < N_RUNE {
            let size = utf8::encode_rune(b[n..], r)
            let (nbytes, err) = buf.write_rune(r)
            if err != nil {
                t.common.fatalf("WriteRune(%U) error: %s", r, err)
            }
            if nbytes != size {
                t.common.fatalf("WriteRune(%U) expected %d, got %d", r, size, nbytes)
            }
            n += size
            r += 1
        }
    }
    b = b[0..<n]
    if not equal(buf.bytes(), b) {
        t.common.fatalf("incorrect result from WriteRune: %q not %q", buf.bytes(), b)
    }
    let p = ([byte])::with_length(utf8::UTF_MAX)
    {
        let mutable r = 0 as character
        while r < N_RUNE {
            let size = utf8::encode_rune(p, r)
            let (nr, nbytes, err) = buf.read_rune()
            if nr != r or nbytes != size or err != nil {
                t.common.fatalf("ReadRune(%U) got %U,%d not %U,%d (err=%s)", r, nr, nbytes, r, size, err)
            }
            r += 1
        }
    }
    buf.reset()
    {
        let err = buf.unread_rune()
        if err == nil {
            t.common.fatal("UnreadRune at EOF: got no error")
        }
    }
    {
        let (_, _, err) = buf.read_rune()
        if err == nil {
            t.common.fatal("ReadRune at EOF: got no error")
        }
    }
    {
        let err = buf.unread_rune()
        if err == nil {
            t.common.fatal("UnreadRune after ReadRune at EOF: got no error")
        }
    }
    buf.write(b)
    {
        let mutable r = 0 as character
        while r < N_RUNE {
            let (r1, size, _) = buf.read_rune()
            {
                let err = buf.unread_rune()
                if err != nil {
                    t.common.fatalf("UnreadRune(%U) got error %q", r, err)
                }
            }
            let (r2, nbytes, err) = buf.read_rune()
            if r1 != r2 or r1 != r or nbytes != size or err != nil {
                t.common.fatalf("ReadRune(%U) after UnreadRune got %U,%d not %U,%d (err=%s)", r, r2, nbytes, r, size, err)
            }
            r += 1
        }
    }
}

export function test_write_invalid_rune(t: &testing::T) {
    for r in [-1, utf8::MAX_RUNE + 1] {
        let mutable buf: Buffer = bytes::Buffer {}
        buf.write_rune(r)
        check(t, fmt::sprintf("TestWriteInvalidRune (%d)", r), &buf, "\uFFFD")
    }
}

export function test_next(mutable t: &testing::T) {
    let b: [byte] = [0, 1, 2, 3, 4]
    let tmp = ([byte])::with_length(5)
    {
        let mutable i = 0
        while i <= 5 {
            {
                let mutable j = i
                while j <= 5 {
                    {
                        let mutable k = 0
                        while k <= 6 {
                            let mutable buf = new_buffer(b[0..<j])
                            let (n, _) = buf.read(tmp[0..<i])
                            if n != i {
                                t.common.fatalf("Read %d returned %d", i, n)
                            }
                            let bb = buf.next(k)
                            let mutable want = k
                            if want > j - i {
                                want = j - i
                            }
                            if bb.length() != want {
                                t.common.fatalf("in %d,%d: len(Next(%d)) == %d", i, j, k, bb.length())
                            }
                            for (l, v) in bb {
                                if v != (l + i) as byte {
                                    t.common.fatalf("in %d,%d: Next(%d)[%d] = %d, want %d", i, j, k, l, v, l + i)
                                }
                            }
                            k += 1
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

let read_bytes_tests: [struct { buffer: string, delim: byte, expected: [string], err: Error }] = [struct { buffer: string, delim: byte, expected: [string], err: Error } {
    buffer: "",
    delim: 0,
    expected: [""],
    err: io::eof,
}, struct { buffer: string, delim: byte, expected: [string], err: Error } {
    buffer: "a\x00",
    delim: 0,
    expected: ["a\x00"],
    err: nil,
}, struct { buffer: string, delim: byte, expected: [string], err: Error } {
    buffer: "abbbaaaba",
    delim: 'b',
    expected: ["ab", "b", "b", "aaab"],
    err: nil,
}, struct { buffer: string, delim: byte, expected: [string], err: Error } {
    buffer: "hello\x01world",
    delim: 1,
    expected: ["hello\x01"],
    err: nil,
}, struct { buffer: string, delim: byte, expected: [string], err: Error } {
    buffer: "foo\nbar",
    delim: 0,
    expected: ["foo\nbar"],
    err: io::eof,
}, struct { buffer: string, delim: byte, expected: [string], err: Error } {
    buffer: "alpha\nbeta\ngamma\n",
    delim: '\n',
    expected: ["alpha\n", "beta\n", "gamma\n"],
    err: nil,
}, struct { buffer: string, delim: byte, expected: [string], err: Error } {
    buffer: "alpha\nbeta\ngamma",
    delim: '\n',
    expected: ["alpha\n", "beta\n", "gamma"],
    err: io::eof,
}]

export function test_read_bytes(mutable t: &testing::T) {
    for test in read_bytes_tests {
        let mutable buf = new_buffer_string(test.buffer)
        let mutable err: Error = nil
        for expected in test.expected {
            let mutable bytes: [byte] = nil
            (bytes, err) = buf.read_bytes(test.delim)
            if bytes as string != expected {
                t.common.errorf("expected %q, got %q", expected, bytes)
            }
            if err != nil {
                break
            }
        }
        if err != test.err {
            t.common.errorf("expected error %v, got %v", test.err, err)
        }
    }
}

export function test_read_string(mutable t: &testing::T) {
    for test in read_bytes_tests {
        let mutable buf = new_buffer_string(test.buffer)
        let mutable err: Error = nil
        for expected in test.expected {
            let mutable s: string = ""
            (s, err) = buf.read_string(test.delim)
            if s != expected {
                t.common.errorf("expected %q, got %q", expected, s)
            }
            if err != nil {
                break
            }
        }
        if err != test.err {
            t.common.errorf("expected error %v, got %v", test.err, err)
        }
    }
}

let peek_tests: [struct { buffer: string, skip: integer, n: integer, expected: string, err: Error }] = [struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "",
    skip: 0,
    n: 0,
    expected: "",
    err: nil,
}, struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "aaa",
    skip: 0,
    n: 3,
    expected: "aaa",
    err: nil,
}, struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "foobar",
    skip: 0,
    n: 2,
    expected: "fo",
    err: nil,
}, struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "a",
    skip: 0,
    n: 2,
    expected: "a",
    err: io::eof,
}, struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "helloworld",
    skip: 4,
    n: 3,
    expected: "owo",
    err: nil,
}, struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "helloworld",
    skip: 5,
    n: 5,
    expected: "world",
    err: nil,
}, struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "helloworld",
    skip: 5,
    n: 6,
    expected: "world",
    err: io::eof,
}, struct { buffer: string, skip: integer, n: integer, expected: string, err: Error } {
    buffer: "helloworld",
    skip: 10,
    n: 1,
    expected: "",
    err: io::eof,
}]

export function test_peek(mutable t: &testing::T) {
    for test in peek_tests {
        let mutable buf = new_buffer_string(test.buffer)
        buf.next(test.skip)
        let (bytes, err) = buf.peek(test.n)
        if bytes as string != test.expected {
            t.common.errorf("expected %q, got %q", test.expected, bytes)
        }
        if err != test.err {
            t.common.errorf("expected error %v, got %v", test.err, err)
        }
        if buf.len() != test.buffer.length() - test.skip {
            t.common.errorf("bad length after peek: %d, want %d", buf.len(), test.buffer.length() - test.skip)
        }
    }
}

export function benchmark_read_string(mutable b: &testing::B) {
    const N = 32 << 10
    let mutable data = ([byte])::with_length(N)
    data[N - 1] = 'x'
    b.set_bytes(N as int64)
    {
        let mutable i = 0
        while i < b.n {
            let mutable buf = new_buffer(data)
            let (_, err) = buf.read_string('x')
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}

export function test_grow(mutable t: &testing::T) {
    let x: [byte] = ['x']
    let y: [byte] = ['y']
    let tmp = ([byte])::with_length(72)
    for grow_len in [0, 100, 1000, 10000, 100000] {
        for start_len in [0, 100, 1000, 10000, 100000] {
            let x_bytes = repeat(x, start_len)
            let mutable buf = new_buffer(x_bytes)
            let (read_bytes, _) = buf.read(tmp)
            let y_bytes = repeat(y, grow_len)
            let allocs = testing::allocs_per_run(100, function() {
                buf.grow(grow_len)
                buf.write(y_bytes)
            })
            if allocs != 0 {
                t.common.errorf("allocation occurred during write")
            }
            if not equal(buf.bytes()[0..<start_len - read_bytes], x_bytes[read_bytes..]) {
                t.common.errorf("bad initial data at %d %d", start_len, grow_len)
            }
            if not equal(buf.bytes()[start_len - read_bytes..<start_len - read_bytes + grow_len], y_bytes) {
                t.common.errorf("bad written data at %d %d", start_len, grow_len)
            }
        }
    }
}

export function test_grow_overflow(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err != err_too_large {
                t.common.errorf("after too-large Grow, recover() = %v; want %v", err, err_too_large)
            }
        }
    }()
    let mutable buf = new_buffer(([byte])::with_length(1))
    const MAX_INT = (~(0 as uint) >> 1) as integer
    buf.grow(MAX_INT)
}

// Was a bug: used to give EOF reading empty slice at EOF.
export function test_read_empty_at_eof(mutable t: &testing::T) {
    let mutable b = &Buffer {}
    let slice = ([byte])::with_length(0)
    let (n, err) = b.read(slice)
    if err != nil {
        t.common.errorf("read error: %v", err)
    }
    if n != 0 {
        t.common.errorf("wrong count; got %d want 0", n)
    }
}

export function test_unread_byte(mutable t: &testing::T) {
    let mutable b = &Buffer {}
    {
        let err = b.unread_byte()
        if err == nil {
            t.common.fatal("UnreadByte at EOF: got no error")
        }
    }
    {
        let (_, err) = b.read_byte()
        if err == nil {
            t.common.fatal("ReadByte at EOF: got no error")
        }
    }
    {
        let err = b.unread_byte()
        if err == nil {
            t.common.fatal("UnreadByte after ReadByte at EOF: got no error")
        }
    }
    b.write_string("abcdefghijklmnopqrstuvwxyz")
    {
        let (n, err) = b.read(nil)
        if n != 0 or err != nil {
            t.common.fatalf("Read(nil) = %d,%v; want 0,nil", n, err)
        }
    }
    {
        let err = b.unread_byte()
        if err == nil {
            t.common.fatal("UnreadByte after Read(nil): got no error")
        }
    }
    {
        let (_, err) = b.read_bytes('m')
        if err != nil {
            t.common.fatalf("ReadBytes: %v", err)
        }
    }
    {
        let err = b.unread_byte()
        if err != nil {
            t.common.fatalf("UnreadByte: %v", err)
        }
    }
    let (c, err) = b.read_byte()
    if err != nil {
        t.common.fatalf("ReadByte: %v", err)
    }
    if c != 'm' {
        t.common.errorf("ReadByte = %q; want %q", c, 'm')
    }
}

// Tests that we occasionally compact. Issue 5154.
export function test_buffer_growth(mutable t: &testing::T) {
    let mutable b: Buffer = bytes::Buffer {}
    let buf = ([byte])::with_length(1024)
    b.write(buf[0..<1])
    let mutable cap0: integer = 0
    {
        let mutable i = 0
        while i < 5 << 10 {
            b.write(buf)
            b.read(buf)
            if i == 0 {
                cap0 = b.cap()
            }
            i += 1
        }
    }
    let cap1 = b.cap()
    if cap1 > cap0 * 3 {
        t.common.errorf("buffer cap = %d; too big (grew from %d)", cap1, cap0)
    }
}

export function benchmark_write_byte(mutable b: &testing::B) {
    const N = 4 << 10
    b.set_bytes(N)
    let mutable buf = new_buffer(([byte])::with_length(N))
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            {
                let mutable i = 0
                while i < N {
                    buf.write_byte('x')
                    i += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_write_rune(mutable b: &testing::B) {
    const N = 4 << 10
    const R = '☺'
    b.set_bytes((N * utf8::rune_len(R)) as int64)
    let mutable buf = new_buffer(([byte])::with_length(N * utf8::UTF_MAX))
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            {
                let mutable i = 0
                while i < N {
                    buf.write_rune(R)
                    i += 1
                }
            }
            i += 1
        }
    }
}

// From Issue 5154.
export function benchmark_buffer_not_empty_write_read(b: &testing::B) {
    let buf = ([byte])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            let mutable b: Buffer = bytes::Buffer {}
            b.write(buf[0..<1])
            {
                let mutable i = 0
                while i < 5 << 10 {
                    b.write(buf)
                    b.read(buf)
                    i += 1
                }
            }
            i += 1
        }
    }
}

// Check that we don't compact too often. From Issue 5154.
export function benchmark_buffer_full_small_reads(b: &testing::B) {
    let buf = ([byte])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            let mutable b: Buffer = bytes::Buffer {}
            b.write(buf)
            while b.len() + 20 < b.cap() {
                b.write(buf[..<10])
            }
            {
                let mutable i = 0
                while i < 5 << 10 {
                    b.read(buf[..<1])
                    b.write(buf[..<1])
                    i += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_buffer_write_block(mutable b: &testing::B) {
    let block = ([byte])::with_length(1024)
    for n in [1 << 12, 1 << 16, 1 << 20] {
        b.run(fmt::sprintf("N%d", n), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    let mutable bb: Buffer = bytes::Buffer {}
                    while bb.len() < n {
                        bb.write(block)
                    }
                    i += 1
                }
            }
        })
    }
}

export function benchmark_buffer_append_no_copy(mutable b: &testing::B) {
    let mutable bb: Buffer = bytes::Buffer {}
    bb.grow(16 << 20)
    b.set_bytes(bb.available() as int64)
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            bb.reset()
            let mutable b = bb.available_buffer()
            b = b[..<b.capacity()]
            bb.write(b)
            i += 1
        }
    }
}
