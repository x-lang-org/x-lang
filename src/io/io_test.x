// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/io_test.go
module io_test

import bytes
import errors
import fmt
import io as .
import os
import strings
import sync
import sync.atomic
import testing

// A version of bytes.Buffer without ReadFrom and WriteTo
export struct Buffer {
    export buffer: bytes::Buffer,
    export reader_from: ReaderFrom,
    export writer_to: WriterTo,
}

export function (self_recv: &Buffer).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &Buffer).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &Buffer).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &Buffer).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &Buffer).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &Buffer).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &Buffer).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &Buffer).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &Buffer).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: &Buffer).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &Buffer).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &Buffer).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &Buffer).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &Buffer).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &Buffer).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &Buffer).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &Buffer).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &Buffer).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &Buffer).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: &Buffer).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &Buffer).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &Buffer).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function test_copy(mutable t: &testing::T) {
    let mutable rb = &Buffer {}
    let mutable wb = &Buffer {}
    rb.buffer.write_string("hello, world.")
    copy(wb, rb)
    if wb.buffer.string() != "hello, world." {
        t.common.errorf("Copy did not work properly")
    }
}

export function test_copy_negative(mutable t: &testing::T) {
    let mutable rb = &Buffer {}
    let mutable wb = &Buffer {}
    rb.buffer.write_string("hello")
    copy(wb, &LimitedReader { r: rb, n: -1 })
    if wb.buffer.string() != "" {
        t.common.errorf("Copy on LimitedReader with N<0 copied data")
    }
    copy_n(wb, rb, -1)
    if wb.buffer.string() != "" {
        t.common.errorf("CopyN with N<0 copied data")
    }
}

export function test_copy_buffer(mutable t: &testing::T) {
    let mutable rb = &Buffer {}
    let mutable wb = &Buffer {}
    rb.buffer.write_string("hello, world.")
    copy_buffer(wb, rb, ([byte])::with_length(1))
    if wb.buffer.string() != "hello, world." {
        t.common.errorf("CopyBuffer did not work properly")
    }
}

export function test_copy_buffer_nil(mutable t: &testing::T) {
    let mutable rb = &Buffer {}
    let mutable wb = &Buffer {}
    rb.buffer.write_string("hello, world.")
    copy_buffer(wb, rb, nil)
    if wb.buffer.string() != "hello, world." {
        t.common.errorf("CopyBuffer did not work properly")
    }
}

export function test_copy_read_from(mutable t: &testing::T) {
    let mutable rb = &Buffer {}
    let mutable wb = &bytes::Buffer {}
    rb.buffer.write_string("hello, world.")
    copy(wb, rb)
    if wb.string() != "hello, world." {
        t.common.errorf("Copy did not work properly")
    }
}

export function test_copy_write_to(mutable t: &testing::T) {
    let mutable rb = &bytes::Buffer {}
    let mutable wb = &Buffer {}
    rb.write_string("hello, world.")
    copy(wb, rb)
    if wb.buffer.string() != "hello, world." {
        t.common.errorf("Copy did not work properly")
    }
}

// Version of bytes.Buffer that checks whether WriteTo was called or not
struct WriteToChecker {
    export buffer: bytes::Buffer,
    write_to_called: boolean,
}

export function (self_recv: &WriteToChecker).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &WriteToChecker).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &WriteToChecker).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &WriteToChecker).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &WriteToChecker).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &WriteToChecker).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &WriteToChecker).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &WriteToChecker).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &WriteToChecker).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: &WriteToChecker).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &WriteToChecker).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &WriteToChecker).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: &WriteToChecker).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &WriteToChecker).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &WriteToChecker).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &WriteToChecker).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &WriteToChecker).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &WriteToChecker).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &WriteToChecker).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &WriteToChecker).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: &WriteToChecker).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &WriteToChecker).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &WriteToChecker).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (mutable wt: &WriteToChecker).write_to(w: Writer) -> (int64, Error) {
    wt.write_to_called = true
    return wt.buffer.write_to(w)
}

// It's preferable to choose WriterTo over ReaderFrom, since a WriterTo can issue one large write,
// while the ReaderFrom must read until EOF, potentially allocating when running out of buffer.
// Make sure that we choose WriterTo when both are implemented.
export function test_copy_priority(mutable t: &testing::T) {
    let mutable rb = &WriteToChecker {}
    let mutable wb = &bytes::Buffer {}
    rb.buffer.write_string("hello, world.")
    copy(wb, rb)
    if wb.string() != "hello, world." {
        t.common.errorf("Copy did not work properly")
    } else if not rb.write_to_called {
        t.common.errorf("WriteTo was not prioritized over ReadFrom")
    }
}

struct ZeroErrReader {
    err: Error,
}

export function (r: ZeroErrReader).read(p: [byte]) -> (integer, Error) {
    return (p.copy_from([0]), r.err)
}

struct ErrWriter {
    err: Error,
}

export function (w: ErrWriter).write(_: [byte]) -> (integer, Error) {
    return (0, w.err)
}

// In case a Read results in an error with non-zero bytes read, and
// the subsequent Write also results in an error, the error from Write
// is returned, as it is the one that prevented progressing further.
export function test_copy_read_err_write_err(mutable t: &testing::T) {
    let er = errors::new("readError")
    let ew = errors::new("writeError")
    let r = ZeroErrReader { err: er }
    let w = ErrWriter { err: ew }
    let (n, err) = copy(w, r)
    if n != 0 or err != ew {
        t.common.errorf("Copy(zeroErrReader, errWriter) = %d, %v; want 0, writeError", n, err)
    }
}

export function test_copy_n(mutable t: &testing::T) {
    let mutable rb = &Buffer {}
    let mutable wb = &Buffer {}
    rb.buffer.write_string("hello, world.")
    copy_n(wb, rb, 5)
    if wb.buffer.string() != "hello" {
        t.common.errorf("CopyN did not work properly")
    }
}

export function test_copy_n_read_from(mutable t: &testing::T) {
    let mutable rb = &Buffer {}
    let mutable wb = &bytes::Buffer {}
    rb.buffer.write_string("hello")
    copy_n(wb, rb, 5)
    if wb.string() != "hello" {
        t.common.errorf("CopyN did not work properly")
    }
}

export function test_copy_n_write_to(mutable t: &testing::T) {
    let mutable rb = &bytes::Buffer {}
    let mutable wb = &Buffer {}
    rb.write_string("hello, world.")
    copy_n(wb, rb, 5)
    if wb.buffer.string() != "hello" {
        t.common.errorf("CopyN did not work properly")
    }
}

export function benchmark_copy_n_small(mutable b: &testing::B) {
    let bs = bytes::repeat([0], 512 + 1)
    let mutable rd = bytes::new_reader(bs)
    let buf = &Buffer {}
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            copy_n(buf, rd, 512)
            rd.reset(bs)
            i += 1
        }
    }
}

export function benchmark_copy_n_large(mutable b: &testing::B) {
    let bs = bytes::repeat([0], 32 * 1024 + 1)
    let mutable rd = bytes::new_reader(bs)
    let buf = &Buffer {}
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            copy_n(buf, rd, 32 * 1024)
            rd.reset(bs)
            i += 1
        }
    }
}

struct NoReadFrom {
    w: Writer,
}

export function (w: &NoReadFrom).write(p: [byte]) -> (integer, Error) {
    return w.w.write(p)
}

struct WantedAndErrReader {}

export function (WantedAndErrReader).read(p: [byte]) -> (integer, Error) {
    return (p.length(), errors::new("wantedAndErrReader error"))
}

export function test_copy_neof(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let (mutable n, mutable err) = copy_n(&NoReadFrom { w: b }, strings::new_reader("foo"), 3)
    if n != 3 or err != nil {
        t.common.errorf("CopyN(noReadFrom, foo, 3) = %d, %v; want 3, nil", n, err)
    }
    (n, err) = copy_n(&NoReadFrom { w: b }, strings::new_reader("foo"), 4)
    if n != 3 or err != eof {
        t.common.errorf("CopyN(noReadFrom, foo, 4) = %d, %v; want 3, EOF", n, err)
    }
    (n, err) = copy_n(b, strings::new_reader("foo"), 3)
    if n != 3 or err != nil {
        t.common.errorf("CopyN(bytes.Buffer, foo, 3) = %d, %v; want 3, nil", n, err)
    }
    (n, err) = copy_n(b, strings::new_reader("foo"), 4)
    if n != 3 or err != eof {
        t.common.errorf("CopyN(bytes.Buffer, foo, 4) = %d, %v; want 3, EOF", n, err)
    }
    (n, err) = copy_n(b, WantedAndErrReader {}, 5)
    if n != 5 or err != nil {
        t.common.errorf("CopyN(bytes.Buffer, wantedAndErrReader, 5) = %d, %v; want 5, nil", n, err)
    }
    (n, err) = copy_n(&NoReadFrom { w: b }, WantedAndErrReader {}, 5)
    if n != 5 or err != nil {
        t.common.errorf("CopyN(noReadFrom, wantedAndErrReader, 5) = %d, %v; want 5, nil", n, err)
    }
}

export function test_read_at_least(t: &testing::T) {
    let mutable rb = bytes::Buffer {}
    test_read_at_least_inner(t, &rb)
}

// A version of bytes.Buffer that returns n > 0, err on Read
// when the input is exhausted.
struct DataAndErrorBuffer {
    err: Error,
    export buffer: bytes::Buffer,
}

export function (self_recv: &DataAndErrorBuffer).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &DataAndErrorBuffer).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &DataAndErrorBuffer).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &DataAndErrorBuffer).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &DataAndErrorBuffer).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &DataAndErrorBuffer).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &DataAndErrorBuffer).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &DataAndErrorBuffer).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &DataAndErrorBuffer).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &DataAndErrorBuffer).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &DataAndErrorBuffer).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: &DataAndErrorBuffer).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &DataAndErrorBuffer).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &DataAndErrorBuffer).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &DataAndErrorBuffer).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &DataAndErrorBuffer).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &DataAndErrorBuffer).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &DataAndErrorBuffer).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &DataAndErrorBuffer).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: &DataAndErrorBuffer).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &DataAndErrorBuffer).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &DataAndErrorBuffer).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: &DataAndErrorBuffer).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}

export function (mutable r: &DataAndErrorBuffer).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = r.buffer.read(p)
    if n > 0 and r.buffer.len() == 0 and err == nil {
        err = r.err
    }
    return (n, err)
}

export function test_read_at_least_with_data_and_eof(t: &testing::T) {
    let mutable rb = DataAndErrorBuffer {}
    rb.err = eof
    test_read_at_least_inner(t, &rb)
}

export function test_read_at_least_with_data_and_error(t: &testing::T) {
    let mutable rb = DataAndErrorBuffer {}
    rb.err = fmt::errorf("fake error")
    test_read_at_least_inner(t, &rb)
}

function test_read_at_least_inner(mutable t: &testing::T, rb: ReadWriter) {
    rb.write("0123" as [byte])
    let buf = ([byte])::with_length(2)
    let (mutable n, mutable err) = read_at_least(rb, buf, 2)
    if err != nil {
        t.common.error(err)
    }
    if n != 2 {
        t.common.errorf("expected to have read 2 bytes, got %v", n)
    }
    (n, err) = read_at_least(rb, buf, 4)
    if err != err_short_buffer {
        t.common.errorf("expected ErrShortBuffer got %v", err)
    }
    if n != 0 {
        t.common.errorf("expected to have read 0 bytes, got %v", n)
    }
    (n, err) = read_at_least(rb, buf, 1)
    if err != nil {
        t.common.error(err)
    }
    if n != 2 {
        t.common.errorf("expected to have read 2 bytes, got %v", n)
    }
    (n, err) = read_at_least(rb, buf, 2)
    if err != eof {
        t.common.errorf("expected EOF, got %v", err)
    }
    if n != 0 {
        t.common.errorf("expected to have read 0 bytes, got %v", n)
    }
    rb.write("4" as [byte])
    (n, err) = read_at_least(rb, buf, 2)
    let mutable want = err_unexpected_eof
    {
        let (rb, ok) = try_as<&DataAndErrorBuffer>(rb)
        if ok and rb.err != eof {
            want = rb.err
        }
    }
    if err != want {
        t.common.errorf("expected %v, got %v", want, err)
    }
    if n != 1 {
        t.common.errorf("expected to have read 1 bytes, got %v", n)
    }
}

export function test_tee_reader(mutable t: &testing::T) {
    let src = "hello, world" as [byte]
    let dst = ([byte])::with_length(src.length())
    let mutable rb = bytes::new_buffer(src)
    let mutable wb = &bytes::Buffer {}
    let mutable r = tee_reader(rb, wb)
    {
        let (n, err) = read_full(r, dst)
        if err != nil or n != src.length() {
            t.common.fatalf("ReadFull(r, dst) = %d, %v; want %d, nil", n, err, src.length())
        }
    }
    if not bytes::equal(dst, src) {
        t.common.errorf("bytes read = %q want %q", dst, src)
    }
    if not bytes::equal(wb.bytes(), src) {
        t.common.errorf("bytes written = %q want %q", wb.bytes(), src)
    }
    {
        let (n, err) = r.read(dst)
        if n != 0 or err != eof {
            t.common.errorf("r.Read at EOF = %d, %v want 0, EOF", n, err)
        }
    }
    rb = bytes::new_buffer(src)
    let (mutable pr, pw) = pipe()
    pr.close()
    r = tee_reader(rb, pw)
    {
        let (n, err) = read_full(r, dst)
        if n != 0 or err != err_closed_pipe {
            t.common.errorf("closed tee: ReadFull(r, dst) = %d, %v; want 0, EPIPE", n, err)
        }
    }
}

export function test_section_reader_read_at(mutable t: &testing::T) {
    let dat = "a long sample data, 1234567890"
    let tests: [struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error }] = [struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: "",
        off: 0,
        n: 10,
        buf_len: 2,
        at: 0,
        exp: "",
        err: eof,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 0,
        n: dat.length(),
        buf_len: 0,
        at: 0,
        exp: "",
        err: nil,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: dat.length(),
        n: 1,
        buf_len: 1,
        at: 0,
        exp: "",
        err: eof,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 0,
        n: dat.length() + 2,
        buf_len: dat.length(),
        at: 0,
        exp: dat,
        err: nil,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 0,
        n: dat.length(),
        buf_len: dat.length() / 2,
        at: 0,
        exp: dat[..<dat.length() / 2],
        err: nil,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 0,
        n: dat.length(),
        buf_len: dat.length(),
        at: 0,
        exp: dat,
        err: nil,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 0,
        n: dat.length(),
        buf_len: dat.length() / 2,
        at: 2,
        exp: dat[2..<2 + dat.length() / 2],
        err: nil,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 3,
        n: dat.length(),
        buf_len: dat.length() / 2,
        at: 2,
        exp: dat[5..<5 + dat.length() / 2],
        err: nil,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 3,
        n: dat.length() / 2,
        buf_len: dat.length() / 2 - 2,
        at: 2,
        exp: dat[5..<5 + dat.length() / 2 - 2],
        err: nil,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 3,
        n: dat.length() / 2,
        buf_len: dat.length() / 2 + 2,
        at: 2,
        exp: dat[5..<5 + dat.length() / 2 - 2],
        err: eof,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 0,
        n: 0,
        buf_len: 0,
        at: -1,
        exp: "",
        err: eof,
    }, struct { data: string, off: integer, n: integer, buf_len: integer, at: integer, exp: string, err: Error } {
        data: dat,
        off: 0,
        n: 0,
        buf_len: 0,
        at: 1,
        exp: "",
        err: eof,
    }]
    for (i, tt) in tests {
        let r = strings::new_reader(tt.data)
        let mutable s = new_section_reader(r, tt.off as int64, tt.n as int64)
        let buf = ([byte])::with_length(tt.buf_len)
        {
            let (n, err) = s.read_at(buf, tt.at as int64)
            if n != tt.exp.length() or buf[..<n] as string != tt.exp or err != tt.err {
                t.common.fatalf("%d: ReadAt(%d) = %q, %v; expected %q, %v", i, tt.at, buf[..<n], err, tt.exp, tt.err)
            }
        }
        {
            let (r_1, off, n) = s.outer()
            if r_1 != r or off != tt.off as int64 or n != tt.n as int64 {
                t.common.fatalf("%d: Outer() = %v, %d, %d; expected %v, %d, %d", i, r_1, off, n, r, tt.off, tt.n)
            }
        }
    }
}

export function test_section_reader_seek(mutable t: &testing::T) {
    let mutable br = bytes::new_reader("foo" as [byte])
    let mutable sr = new_section_reader(br, 0, "foo".length() as int64)
    for whence in [SEEK_START, SEEK_CURRENT, SEEK_END] {
        {
            let mutable offset = (-3) as int64
            while offset <= 4 {
                let (br_off, br_err) = br.seek(offset, whence)
                let (sr_off, sr_err) = sr.seek(offset, whence)
                if (br_err != nil) != (sr_err != nil) or br_off != sr_off {
                    t.common.errorf("For whence %d, offset %d: bytes.Reader.Seek = (%v, %v) != SectionReader.Seek = (%v, %v)", whence, offset, br_off, br_err, sr_err, sr_off)
                }
                offset += 1
            }
        }
    }
    let (got, mutable err) = sr.seek(100, SEEK_START)
    if err != nil or got != 100 {
        t.common.errorf("Seek = %v, %v; want 100, nil", got, err)
    }
    let mutable n: integer = 0
    (n, err) = sr.read(([byte])::with_length(10))
    if n != 0 or err != eof {
        t.common.errorf("Read = %v, %v; want 0, EOF", n, err)
    }
}

export function test_section_reader_size(mutable t: &testing::T) {
    let tests: [struct { data: string, want: int64 }] = [struct { data: string, want: int64 } { data: "a long sample data, 1234567890", want: 30 }, struct { data: string, want: int64 } { data: "", want: 0 }]
    for tt in tests {
        let r = strings::new_reader(tt.data)
        let mutable sr = new_section_reader(r, 0, tt.data.length() as int64)
        {
            let got = sr.size()
            if got != tt.want {
                t.common.errorf("Size = %v; want %v", got, tt.want)
            }
        }
    }
}

export function test_section_reader_max(mutable t: &testing::T) {
    let r = strings::new_reader("abcdef")
    const MAXINT64 = (1 << 63) - 1
    let mutable sr = new_section_reader(r, 3, MAXINT64)
    let (mutable n, mutable err) = sr.read(([byte])::with_length(3))
    if n != 3 or err != nil {
        t.common.errorf("Read = %v %v, want 3, nil", n, err)
    }
    (n, err) = sr.read(([byte])::with_length(3))
    if n != 0 or err != eof {
        t.common.errorf("Read = %v, %v, want 0, EOF", n, err)
    }
    {
        let (r_1, off, n) = sr.outer()
        if r_1 != r or off != 3 or n != MAXINT64 {
            t.common.fatalf("Outer = %v, %d, %d; expected %v, %d, %d", r_1, off, n, r, 3, MAXINT64 as int64)
        }
    }
}

// LargeWriter returns an invalid count that is larger than the number
// of bytes provided (issue 39978).
struct LargeWriter {
    err: Error,
}

export function (w: LargeWriter).write(p: [byte]) -> (integer, Error) {
    return (p.length() + 1, w.err)
}

export function test_copy_large_writer(mutable t: &testing::T) {
    let mutable want = err_invalid_write
    let mutable rb = &Buffer {}
    let mutable wb = LargeWriter {}
    rb.buffer.write_string("hello, world.")
    {
        let (_, err) = copy(wb, rb)
        if err != want {
            t.common.errorf("Copy error: got %v, want %v", err, want)
        }
    }
    want = errors::new("largeWriterError")
    rb = &Buffer {}
    wb = LargeWriter { err: want }
    rb.buffer.write_string("hello, world.")
    {
        let (_, err) = copy(wb, rb)
        if err != want {
            t.common.errorf("Copy error: got %v, want %v", err, want)
        }
    }
}

export function test_nop_closer_writer_to_forwarding(mutable t: &testing::T) {
    for tc in [struct { export name: string, r: io::Reader } { name: "not a WriterTo", r: nil as Reader }, struct { export name: string, r: io::Reader } { name: "a WriterTo", r: struct { export reader: Reader, export writer_to: WriterTo } {} }] {
        let nc = nop_closer(tc.r)
        let (_, expected) = try_as<WriterTo>(tc.r)
        let (_, got) = try_as<WriterTo>(nc)
        if expected != got {
            t.common.errorf("NopCloser incorrectly forwards WriterTo for %s, got %t want %t", tc.name, got, expected)
        }
    }
}

export function test_offset_writer_seek(mutable t: &testing::T) {
    let tmpfilename = "TestOffsetWriter_Seek"
    let (mutable tmpfile, err) = os::create_temp(t.common.temp_dir(), tmpfilename)
    if err != nil {
        t.common.fatalf("CreateTemp(%s) failed: %v", tmpfilename, err)
    }
    defer tmpfile.close()
    let mutable w = new_offset_writer(tmpfile, 0)
    t.run("errWhence", function(mutable t: &testing::T) {
        for whence in [-3, -2, -1, 3, 4, 5] {
            let offset: int64 = 0
            let (got_off, got_err) = w.seek(offset, whence)
            if got_off != 0 or got_err != err_whence {
                t.common.errorf("For whence %d, offset %d, OffsetWriter.Seek got: (%d, %v), want: (%d, %v)", whence, offset, got_off, got_err, 0, err_whence)
            }
        }
    })
    t.run("errOffset", function(mutable t: &testing::T) {
        for whence in [SEEK_START, SEEK_CURRENT] {
            {
                let mutable offset = (-3) as int64
                while offset < 0 {
                    let (got_off, got_err) = w.seek(offset, whence)
                    if got_off != 0 or got_err != err_offset {
                        t.common.errorf("For whence %d, offset %d, OffsetWriter.Seek got: (%d, %v), want: (%d, %v)", whence, offset, got_off, got_err, 0, err_offset)
                    }
                    offset += 1
                }
            }
        }
    })
    t.run("normal", function(mutable t: &testing::T) {
        let tests: [struct { offset: int64, whence: integer, return_off: int64 }] = [
            struct { offset: int64, whence: integer, return_off: int64 } { whence: SEEK_START, offset: 1, return_off: 1 },
            struct { offset: int64, whence: integer, return_off: int64 } { whence: SEEK_START, offset: 2, return_off: 2 },
            struct { offset: int64, whence: integer, return_off: int64 } { whence: SEEK_START, offset: 3, return_off: 3 },
            struct { offset: int64, whence: integer, return_off: int64 } { whence: SEEK_CURRENT, offset: 1, return_off: 4 },
            struct { offset: int64, whence: integer, return_off: int64 } { whence: SEEK_CURRENT, offset: 2, return_off: 6 },
            struct { offset: int64, whence: integer, return_off: int64 } { whence: SEEK_CURRENT, offset: 3, return_off: 9 }
        ]
        for (idx, tt) in tests {
            let (got_off, got_err) = w.seek(tt.offset, tt.whence)
            if got_off != tt.return_off or got_err != nil {
                t.common.errorf("%d:: For whence %d, offset %d, OffsetWriter.Seek got: (%d, %v), want: (%d, <nil>)", idx + 1, tt.whence, tt.offset, got_off, got_err, tt.return_off)
            }
        }
    })
}

export function test_offset_writer_write_at(mutable t: &testing::T) {
    const CONTENT = "0123456789ABCDEF"
    let content_size = CONTENT.length() as int64
    let tmpdir = t.common.temp_dir()
    let work = function(off: int64, at: int64) {
        let position = fmt::sprintf("off_%d_at_%d", off, at)
        let (mutable tmpfile, mutable err) = os::create_temp(tmpdir, position)
        if err != nil {
            t.common.fatalf("CreateTemp(%s) failed: %v", position, err)
        }
        defer tmpfile.close()
        let mutable write_n: int64 = 0
        let mutable wg = sync::WaitGroup {}
        for (step, value) in CONTENT as [byte] {
            wg.add(1)
            concurrently { function(mutable wg: &sync::WaitGroup, tmpfile: &os::File, value: byte, off: int64, at: int64, step: integer) {
                defer wg.done()
                let mutable w = new_offset_writer(tmpfile, off)
                let (n, e) = w.write_at([value], at + (step as int64))
                if e != nil {
                    t.common.errorf("WriteAt failed. off: %d, at: %d, step: %d\n error: %v", off, at, step, e)
                }
                atomic::add_int64(&write_n, n as int64)
            }(&wg, tmpfile, value, off, at, step) }
        }
        wg.wait()
        let buf = ([byte])::with_length(content_size + 1)
        let mutable read_n: integer = 0
        (read_n, err) = tmpfile.read_at(buf, off + at)
        if err != eof {
            t.common.fatalf("ReadAt failed: %v", err)
        }
        let read_content = buf[..<content_size] as string
        if write_n != read_n as int64 or write_n != content_size or read_content != CONTENT {
            t.common.fatalf("%s:: WriteAt(%s, %d) error. \ngot n: %v, content: %s \nexpected n: %v, content: %v", position, CONTENT, at, read_n, read_content, content_size, CONTENT)
        }
    }
    {
        let mutable off = 0 as int64
        while off < 2 {
            {
                let mutable at = 0 as int64
                while at < 2 {
                    work(off, at)
                    at += 1
                }
            }
            off += 1
        }
    }
}

export function test_write_at_position_prior_to_base(mutable t: &testing::T) {
    let tmpdir = t.common.temp_dir()
    let tmpfilename = "TestOffsetWriter_WriteAt"
    let (mutable tmpfile, err) = os::create_temp(tmpdir, tmpfilename)
    if err != nil {
        t.common.fatalf("CreateTemp(%s) failed: %v", tmpfilename, err)
    }
    defer tmpfile.close()
    let offset = 10 as int64
    let at = (-1) as int64
    let mutable w = new_offset_writer(tmpfile, offset)
    let (_, e) = w.write_at("hello" as [byte], at)
    if e == nil {
        t.common.errorf("error expected to be not nil")
    }
}

export function test_offset_writer_write(mutable t: &testing::T) {
    const CONTENT = "0123456789ABCDEF"
    let content_size = CONTENT.length()
    let tmpdir = t.common.temp_dir()
    let make_offset_writer = function(name: string) -> (&OffsetWriter, &os::File) {
        let tmpfilename = "TestOffsetWriter_Write_" + name
        let (tmpfile, err) = os::create_temp(tmpdir, tmpfilename)
        if err != nil {
            t.common.fatalf("CreateTemp(%s) failed: %v", tmpfilename, err)
        }
        return (new_offset_writer(tmpfile, 0), tmpfile)
    }
    let check_content = function(name: string, mutable f: &os::File) {
        let buf = ([byte])::with_length(content_size + 1)
        let (read_n, err) = f.read_at(buf, 0)
        if err != eof {
            t.common.fatalf("ReadAt failed, err: %v", err)
        }
        let read_content = buf[..<content_size] as string
        if read_n != content_size or read_content != CONTENT {
            t.common.fatalf("%s error. \ngot n: %v, content: %s \nexpected n: %v, content: %v", name, read_n, read_content, content_size, CONTENT)
        }
    }
    let mutable name: string = ""
    name = "Write"
    t.run(name, function(mutable t: &testing::T) {
        let (mutable w, mutable f) = make_offset_writer(name)
        defer f.close()
        for value in CONTENT as [byte] {
            let (n, err) = w.write([value])
            if err != nil {
                t.common.fatalf("Write failed, n: %d, err: %v", n, err)
            }
        }
        check_content(name, f)
        name = "Copy"
        let (w2, mutable f2) = make_offset_writer(name)
        defer f2.close()
        copy(w2, f)
        check_content(name, f2)
    })
    name = "Write_Of_Copy_WriteTo"
    t.run(name, function(t: &testing::T) {
        let (w, mutable f) = make_offset_writer(name)
        defer f.close()
        copy(w, strings::new_reader(CONTENT))
        check_content(name, f)
    })
}
