// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/io/multi_test.x
module io_test

import bytes
import crypto.sha1
import errors
import fmt
import io as .
import runtime
import strings
import testing
import time

export function test_multi_reader(mutable t: &testing::T) {
    let mutable mr: Reader = nil
    let mutable buf: [byte] = nil
    let mutable nread = 0
    let with_foo_bar = function(tests: () -> unit) {
        let r1 = strings::new_reader("foo ")
        let r2 = strings::new_reader("")
        let r3 = strings::new_reader("bar")
        mr = multi_reader(r1, r2, r3)
        buf = ([byte])::with_length(20)
        tests()
    }
    let expect_read = function(size: integer, expected: string, eerr: Error) {
        nread += 1
        let (n, gerr) = mr.read(buf[0..<size])
        if n != expected.length() {
            t.errorf("#%d, expected %d bytes; got %d", nread, expected.length(), n)
        }
        let got = buf[0..<n] as string
        if got != expected {
            t.errorf("#%d, expected %q; got %q", nread, expected, got)
        }
        if gerr != eerr {
            t.errorf("#%d, expected error %v; got %v", nread, eerr, gerr)
        }
        buf = buf[n..]
    }
    with_foo_bar(function() {
        expect_read(2, "fo", nil)
        expect_read(5, "o ", nil)
        expect_read(5, "bar", nil)
        expect_read(5, "", eof)
    })
    with_foo_bar(function() {
        expect_read(4, "foo ", nil)
        expect_read(1, "b", nil)
        expect_read(3, "ar", nil)
        expect_read(1, "", eof)
    })
    with_foo_bar(function() {
        expect_read(5, "foo ", nil)
    })
}

export function test_multi_reader_as_writer_to(mutable t: &testing::T) {
    let mr = multi_reader(strings::new_reader("foo "), multi_reader(strings::new_reader(""), strings::new_reader("bar")))
    let (mr_as_writer_to, ok) = try_as<WriterTo>(mr)
    if not ok {
        t.fatalf("expected cast to WriterTo to succeed")
    }
    let mutable sink = &strings::Builder {}
    let (n, err) = mr_as_writer_to.write_to(sink)
    if err != nil {
        t.fatalf("expected no error; got %v", err)
    }
    if n != 7 {
        t.errorf("expected read 7 bytes; got %d", n)
    }
    {
        let result = sink.string()
        if result != "foo bar" {
            t.errorf("expected \"foo bar\"; got %q", result)
        }
    }
}

export function test_multi_writer(t: &testing::T) {
    let sink = &bytes::Buffer {}
    test_multi_writer_inner(t, Anon_multi_test_0 { writer: sink, stringer: sink })
}

export function test_multi_writer_string(t: &testing::T) {
    test_multi_writer_inner(t, &bytes::Buffer {})
}

// Test that a multiWriter.WriteString calls results in at most 1 allocation,
// even if multiple targets don't support WriteString.
export function test_multi_writer_write_string_single_alloc(mutable t: &testing::T) {
    let mutable sink1 = bytes::Buffer {}
    let mutable sink2 = bytes::Buffer {}
    let mw = multi_writer(SimpleWriter_multi_test_1 { writer: &sink1 }, SimpleWriter_multi_test_1 { writer: &sink2 })
    let allocs = testing::allocs_per_run(1000, function() {
        write_string(mw, "foo")
    }) as integer
    if allocs != 1 {
        t.errorf("num allocations = %d; want 1", allocs)
    }
}

struct WriteStringChecker {
    called: boolean,
}

export function (mutable c: &WriteStringChecker).write_string(s: string) -> (integer, Error) {
    c.called = true
    return (s.length(), nil)
}

export function (c: &WriteStringChecker).write(p: [byte]) -> (integer, Error) {
    return (p.length(), nil)
}

export function test_multi_writer_string_check_call(mutable t: &testing::T) {
    let mutable c = WriteStringChecker {}
    let mw = multi_writer(&c)
    write_string(mw, "foo")
    if not c.called {
        t.error("did not see WriteString call to writeStringChecker")
    }
}

function test_multi_writer_inner(mutable t: &testing::T, sink: interface { Writer; fmt::Stringer }) {
    let sha1 = sha1::new()
    let mw = multi_writer(sha1, sink)
    let source_string = "My input text."
    let source = strings::new_reader(source_string)
    let (written, err) = copy(mw, source)
    if written != source_string.length() as int64 {
        t.errorf("short write of %d, not %d", written, source_string.length())
    }
    if err != nil {
        t.errorf("unexpected error: %v", err)
    }
    let sha1hex = fmt::sprintf("%x", sha1.sum(nil))
    if sha1hex != "01cb303fa8c30a64123067c5aa6284ba7ec2d31b" {
        t.error("incorrect sha1 value")
    }
    if sink.string() != source_string {
        t.errorf("expected %q; got %q", source_string, sink.string())
    }
}

// WriterFunc is a Writer implemented by the underlying func.
type WriterFunc = ([byte]) -> (integer, Error)

export function (f: WriterFunc).write(p: [byte]) -> (integer, Error) {
    return f(p)
}

// Test that MultiWriter properly flattens chained multiWriters.
export function test_multi_writer_single_chain_flatten(mutable t: &testing::T) {
    let pc = ([uintptr])::with_length(1000)
    let n = runtime::callers(0, pc)
    let my_depth = call_depth(pc[..<n])
    let mutable write_depth: integer = 0
    let w: Writer = multi_writer(function(p: [byte]) -> (integer, Error) {
        let n = runtime::callers(1, pc)
        write_depth += call_depth(pc[..<n])
        return (0, nil)
    } as WriterFunc)
    let mutable mw = w
    {
        let mutable i = 0
        while i < 100 {
            mw = multi_writer(w)
            i += 1
        }
    }
    mw = multi_writer(w, mw, w, mw)
    mw.write(nil)
    if write_depth != 4 * (my_depth + 2) {
        t.errorf("multiWriter did not flatten chained multiWriters: expected writeDepth %d, got %d", 4 * (my_depth + 2), write_depth)
    }
}

export function test_multi_writer_error(mutable t: &testing::T) {
    let f1 = function(p: [byte]) -> (integer, Error) {
        return (p.length() / 2, err_short_write)
    } as WriterFunc
    let f2 = function(p: [byte]) -> (integer, Error) {
        t.errorf("MultiWriter called f2.Write")
        return (p.length(), nil)
    } as WriterFunc
    let w = multi_writer(f1, f2)
    let (n, err) = w.write(([byte])::with_length(100))
    if n != 50 or err != err_short_write {
        t.errorf("Write = %d, %v, want 50, ErrShortWrite", n, err)
    }
}

// Test that MultiReader copies the input slice and is insulated from future modification.
export function test_multi_reader_copy(mutable t: &testing::T) {
    let mutable slice: [Reader] = [strings::new_reader("hello world")]
    let r = multi_reader(slice...)
    slice[0] = nil
    let (data, err) = read_all(r)
    if err != nil or data as string != "hello world" {
        t.errorf("ReadAll() = %q, %v, want %q, nil", data, err, "hello world")
    }
}

// Test that MultiWriter copies the input slice and is insulated from future modification.
export function test_multi_writer_copy(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable slice: [Writer] = [&buf]
    let w = multi_writer(slice...)
    slice[0] = nil
    let (n, err) = w.write("hello world" as [byte])
    if err != nil or n != 11 {
        t.errorf("Write(`hello world`) = %d, %v, want 11, nil", n, err)
    }
    if buf.string() != "hello world" {
        t.errorf("buf.String() = %q, want %q", buf.string(), "hello world")
    }
}

// ReaderFunc is a Reader implemented by the underlying func.
type ReaderFunc = ([byte]) -> (integer, Error)

export function (f: ReaderFunc).read(p: [byte]) -> (integer, Error) {
    return f(p)
}

// call_depth returns the logical call depth for the given PCs.
function call_depth(callers: [uintptr]) -> integer {
    let mutable depth: integer = 0
    let mutable frames = runtime::callers_frames(callers)
    let mutable more = true
    while more {
        (_, more) = frames.next()
        depth += 1
    }
    return depth
}

// Test that MultiReader properly flattens chained multiReaders when Read is called
export function test_multi_reader_flatten(mutable t: &testing::T) {
    let pc = ([uintptr])::with_length(1000)
    let n = runtime::callers(0, pc)
    let my_depth = call_depth(pc[..<n])
    let mutable read_depth: integer = 0
    let mutable r: Reader = multi_reader(function(p: [byte]) -> (integer, Error) {
        let n = runtime::callers(1, pc)
        read_depth = call_depth(pc[..<n])
        return (0, errors::new("irrelevant"))
    } as ReaderFunc)
    {
        let mutable i = 0
        while i < 100 {
            r = multi_reader(r)
            i += 1
        }
    }
    r.read(nil)
    if read_depth != my_depth + 2 {
        t.errorf("multiReader did not flatten chained multiReaders: expected readDepth %d, got %d", my_depth + 2, read_depth)
    }
}

// ByteAndEOFReader is a Reader which reads one byte (the underlying
// byte) and EOF at once in its Read call.
type ByteAndEOFReader = byte

export function (b: ByteAndEOFReader).read(mutable p: [byte]) -> (integer, Error) {
    if p.length() == 0 {
        panic("unexpected call")
    }
    p[0] = b as byte
    return (1, eof)
}

// This used to yield bytes forever; issue 16795.
export function test_multi_reader_single_byte_with_eof(mutable t: &testing::T) {
    let (got, err) = read_all(limit_reader(multi_reader('a' as ByteAndEOFReader, 'b' as ByteAndEOFReader), 10))
    if err != nil {
        t.fatal(err)
    }
    const WANT = "ab"
    if got as string != WANT {
        t.errorf("got %q; want %q", got, WANT)
    }
}

// Test that a reader returning (n, EOF) at the end of a MultiReader
// chain continues to return EOF on its final read, rather than
// yielding a (0, EOF).
export function test_multi_reader_final_eof(mutable t: &testing::T) {
    let r = multi_reader(bytes::new_reader(nil), 'a' as ByteAndEOFReader)
    let buf = ([byte])::with_length(2)
    let (n, err) = r.read(buf)
    if n != 1 or err != eof {
        t.errorf("got %v, %v; want 1, EOF", n, err)
    }
}

export function test_multi_reader_frees_exhausted_readers(mutable t: &testing::T) {
    let mutable mr: Reader = nil
    let closed = Channel<struct {}>::new()
    function() {
        let buf1 = bytes::new_reader("foo" as [byte])
        let buf2 = bytes::new_reader("bar" as [byte])
        mr = multi_reader(buf1, buf2)
        runtime::add_cleanup(buf1, function(ch: Channel<struct {}>) {
            ch.close()
        }, closed)
    }()
    let buf = ([byte])::with_length(4)
    {
        let (n, err) = read_full(mr, buf)
        if err != nil or buf as string != "foob" {
            t.fatalf("ReadFull = %d (%q), %v; want 3, \"foo\", nil", n, buf[..<n], err)
        }
    }
    runtime::gc()
    wait race {
        closed.receive() => {
        }
        time::after(5 * time::SECOND).receive() => {
            t.fatal("timeout waiting for collection of buf1")
        }
    }
    {
        let (n, err) = read_full(mr, buf[..<2])
        if err != nil or buf[..<2] as string != "ar" {
            t.fatalf("ReadFull = %d (%q), %v; want 2, \"ar\", nil", n, buf[..<n], err)
        }
    }
}

export function test_interleaved_multi_reader(mutable t: &testing::T) {
    let r1 = strings::new_reader("123")
    let r2 = strings::new_reader("45678")
    let mr1 = multi_reader(r1, r2)
    let mr2 = multi_reader(mr1)
    let buf = ([byte])::with_length(4)
    let (mutable n, mutable err) = read_full(mr2, buf)
    {
        let got = buf[..<n] as string
        if got != "1234" or err != nil {
            t.errorf("ReadFull(mr2) = (%q, %v), want (\"1234\", nil)", got, err)
        }
    }
    (n, err) = read_full(mr1, buf)
    {
        let got = buf[..<n] as string
        if got != "5678" or err != nil {
            t.errorf("ReadFull(mr1) = (%q, %v), want (\"5678\", nil)", got, err)
        }
    }
}

struct Anon_multi_test_0 {
    export writer: Writer,
    export stringer: fmt::Stringer,
}

export function (self_recv: Anon_multi_test_0).string() -> string {
    return self_recv.stringer.string()
}

export function (self_recv: Anon_multi_test_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

struct SimpleWriter_multi_test_1 {
    export writer: Writer,
}

export function (self_recv: SimpleWriter_multi_test_1).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
