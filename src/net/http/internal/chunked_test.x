// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/chunked_test.go
module internal

import bufio
import bytes
import fmt
import io
import strings
import testing
import testing.iotest

export function test_chunk(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let w = new_chunked_writer(&b)
    const CHUNK1 = "hello, "
    const CHUNK2 = "world! 0123456789abcdef"
    w.write(CHUNK1 as [byte])
    w.write(CHUNK2 as [byte])
    w.close()
    {
        let g = b.string()
        let e = "7\r\nhello, \r\n17\r\nworld! 0123456789abcdef\r\n0\r\n"
        if g != e {
            t.common.fatalf("chunk writer wrote %q; want %q", g, e)
        }
    }
    let r = new_chunked_reader(&b)
    let (data, err) = io::read_all(r)
    if err != nil {
        t.common.logf("data: \"%s\"", data)
        t.common.fatalf("ReadAll from reader: %v", err)
    }
    {
        let g = data as string
        let e = CHUNK1 + CHUNK2
        if g != e {
            t.common.errorf("chunk reader read %q; want %q", g, e)
        }
    }
}

export function test_chunk_read_multiple(mutable t: &testing::T) {
    {
        let mutable b = bytes::Buffer {}
        let w = new_chunked_writer(&b)
        w.write("foo" as [byte])
        w.write("bar" as [byte])
        w.close()
        let r = new_chunked_reader(&b)
        let mutable buf = ([byte])::with_length(10)
        let (n, err) = r.read(buf)
        if n != 6 or err != io::eof {
            t.common.errorf("Read = %d, %v; want 6, EOF", n, err)
        }
        buf = buf[..<n]
        if buf as string != "foobar" {
            t.common.errorf("Read = %q; want %q", buf, "foobar")
        }
    }
    {
        let mutable b = bytes::Buffer {}
        let w = new_chunked_writer(&b)
        // FILL_BUF_CHUNK is 11 bytes + 3 bytes header + 2 bytes footer = 16 bytes,
        // the same as the bufio ReaderSize below (the minimum), so even
        // though we're going to try to Read with a buffer larger enough to also
        // receive "foo", the second chunk header won't be read yet.
        const FILL_BUF_CHUNK = "0123456789a"
        const SHORT_CHUNK = "foo"
        w.write(FILL_BUF_CHUNK as [byte])
        w.write(SHORT_CHUNK as [byte])
        w.close()
        let r = new_chunked_reader(bufio::new_reader_size(&b, 16))
        let mutable buf = ([byte])::with_length(FILL_BUF_CHUNK.length() + SHORT_CHUNK.length())
        let (mutable n, mutable err) = r.read(buf)
        if n != FILL_BUF_CHUNK.length() or err != nil {
            t.common.errorf("Read = %d, %v; want %d, nil", n, err, FILL_BUF_CHUNK.length())
        }
        buf = buf[..<n]
        if buf as string != FILL_BUF_CHUNK {
            t.common.errorf("Read = %q; want %q", buf, FILL_BUF_CHUNK)
        }
        (n, err) = r.read(buf)
        if n != SHORT_CHUNK.length() or err != io::eof {
            t.common.errorf("Read = %d, %v; want %d, EOF", n, err, SHORT_CHUNK.length())
        }
    }
    {
        let r = new_chunked_reader(bufio::new_reader(strings::new_reader("3\r\nfoo\r\n0\r\n")))
        let buf = ([byte])::with_length(3)
        let (n, err) = r.read(buf)
        if n != 3 or err != io::eof {
            t.common.errorf("Read = %d, %v; want 3, EOF", n, err)
        }
        if buf as string != "foo" {
            t.common.errorf("buf = %q; want foo", buf)
        }
    }
}

export function test_chunk_reader_allocs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let mutable buf = bytes::Buffer {}
    let w = new_chunked_writer(&buf)
    let a = "aaaaaa" as [byte]
    let b = "bbbbbbbbbbbb" as [byte]
    let c = "cccccccccccccccccccccccc" as [byte]
    w.write(a)
    w.write(b)
    w.write(c)
    w.close()
    let read_buf = ([byte])::with_length(a.length() + b.length() + c.length() + 1)
    let mutable byter = bytes::new_reader(buf.bytes())
    let mutable bufr = bufio::new_reader(byter)
    let mallocs = testing::allocs_per_run(100, function() {
        byter.seek(0, io::SEEK_START)
        bufr.reset(byter)
        let r = new_chunked_reader(bufr)
        let (n, err) = io::read_full(r, read_buf)
        if n != read_buf.length() - 1 {
            t.common.fatalf("read %d bytes; want %d", n, read_buf.length() - 1)
        }
        if err != io::err_unexpected_eof {
            t.common.fatalf("read error = %v; want ErrUnexpectedEOF", err)
        }
    })
    if mallocs > 1.5 {
        t.common.errorf("mallocs = %v; want 1", mallocs)
    }
}

export function test_parse_hex_uint(mutable t: &testing::T) {
    struct TestCase {
        in: string,
        want: uint64,
        want_err: string,
    }
    let mutable tests: [TestCase] = [
        TestCase { in: "x", want: 0, want_err: "invalid byte in chunk length" },
        TestCase { in: "0000000000000000", want: 0, want_err: "" },
        TestCase { in: "0000000000000001", want: 1, want_err: "" },
        TestCase { in: "ffffffffffffffff", want: (1 << 64) - 1, want_err: "" },
        TestCase { in: "000000000000bogus", want: 0, want_err: "invalid byte in chunk length" },
        TestCase { in: "00000000000000000", want: 0, want_err: "http chunk length too large" },
        TestCase { in: "10000000000000000", want: 0, want_err: "http chunk length too large" },
        TestCase { in: "00000000000000001", want: 0, want_err: "http chunk length too large" },
        TestCase { in: "", want: 0, want_err: "empty hex number for chunk length" }
    ]
    {
        let mutable i = 0 as uint64
        while i <= 1234 {
            tests = tests.appending(TestCase { in: fmt::sprintf("%x", i), want: i })
            i += 1
        }
    }
    for tt in tests {
        let (got, err) = parse_hex_uint(tt.in as [byte])
        if tt.want_err != "" {
            if not strings::contains(fmt::sprint(err), tt.want_err) {
                t.common.errorf("parseHexUint(%q) = %v, %v; want error %q", tt.in, got, err, tt.want_err)
            }
        } else {
            if err != nil or got != tt.want {
                t.common.errorf("parseHexUint(%q) = %v, %v; want %v", tt.in, got, err, tt.want)
            }
        }
    }
}

export function test_chunk_reading_ignores_extensions(mutable t: &testing::T) {
    let in = "7;ext=\"some quoted string\"\r\n" + "hello, \r\n" + "17;someext\r\n" + "world! 0123456789abcdef\r\n" + "0;someextension=sometoken\r\n"
    let (data, err) = io::read_all(new_chunked_reader(strings::new_reader(in)))
    if err != nil {
        t.common.fatalf("ReadAll = %q, %v", data, err)
    }
    {
        let g = data as string
        let e = "hello, world! 0123456789abcdef"
        if g != e {
            t.common.errorf("read %q; want %q", g, e)
        }
    }
}

// Issue 17355: ChunkedReader shouldn't block waiting for more data
// if it can return something.
export function test_chunk_read_partial(mutable t: &testing::T) {
    let (pr, mutable pw) = io::pipe()
    concurrently { function() {
        pw.write("7\r\n1234567" as [byte])
    }() }
    let cr = new_chunked_reader(pr)
    let read_buf = ([byte])::with_length(7)
    let (n, mutable err) = cr.read(read_buf)
    if err != nil {
        t.common.fatal(err)
    }
    let want = "1234567"
    if n != 7 or read_buf as string != want {
        t.common.fatalf("Read: %v %q; want %d, %q", n, read_buf[..<n], want.length(), want)
    }
    concurrently { function() {
        pw.write("xx" as [byte])
    }() }
    (_, err) = cr.read(read_buf)
    {
        let got = fmt::sprint(err)
        if not strings::contains(got, "malformed") {
            t.common.fatalf("second read = %v; want malformed error", err)
        }
    }
}

// Issue 48861: ChunkedReader should report incomplete chunks
export function test_incomplete_chunk(mutable t: &testing::T) {
    const VALID = "4\r\nabcd\r\n" + "5\r\nabc\r\n\r\n" + "0\r\n"
    {
        let mutable i = 0
        while i < VALID.length() {
            let incomplete = VALID[..<i]
            let r = new_chunked_reader(strings::new_reader(incomplete))
            {
                let (_, err) = io::read_all(r)
                if err != io::err_unexpected_eof {
                    t.common.errorf("expected io.ErrUnexpectedEOF for %q, got %v", incomplete, err)
                }
            }
            i += 1
        }
    }
    let r = new_chunked_reader(strings::new_reader(VALID))
    {
        let (_, err) = io::read_all(r)
        if err != nil {
            t.common.errorf("unexpected error for %q: %v", VALID, err)
        }
    }
}

export function test_chunk_end_read_error(mutable t: &testing::T) {
    let read_err = fmt::errorf("chunk end read error")
    let r = new_chunked_reader(io::multi_reader(strings::new_reader("4\r\nabcd"), iotest::err_reader(read_err)))
    {
        let (_, err) = io::read_all(r)
        if err != read_err {
            t.common.errorf("expected %v, got %v", read_err, err)
        }
    }
}

export function test_chunk_reader_too_much_overhead(mutable t: &testing::T) {
    let mutable chunk = "1;" as [byte]
    {
        let mutable i = 0
        while i < 100 {
            chunk = chunk.appending('a')
            i += 1
        }
    }
    chunk = chunk.extend("\r\nX\r\n")
    const BODYLEN = 1 << 20
    let r = new_chunked_reader(&FuncReader { f: function(i: integer) -> ([byte], Error) {
        if i < BODYLEN {
            return (chunk, nil)
        }
        return ("0\r\n" as [byte], nil)
    } })
    let (_, err) = io::read_all(r)
    if err == nil {
        t.common.fatalf("successfully read body with excessive overhead; want error")
    }
}

export function test_chunk_reader_byte_at_a_time(mutable t: &testing::T) {
    // Sending one byte per chunk should not trip the excess-overhead detection.
    const BODYLEN = 1 << 20
    let r = new_chunked_reader(&FuncReader { f: function(i: integer) -> ([byte], Error) {
        if i < BODYLEN {
            return ("1\r\nX\r\n" as [byte], nil)
        }
        return ("0\r\n" as [byte], nil)
    } })
    let (got, err) = io::read_all(r)
    if err != nil {
        t.common.errorf("unexpected error: %v", err)
    }
    if got.length() != BODYLEN {
        t.common.errorf("read %v bytes, want %v", got.length(), BODYLEN)
    }
}

export function test_chunk_invalid_inputs(mutable t: &testing::T) {
    for test in [struct { name: string, b: string } { name: "bare LF in chunk size", b: "1\na\r\n0\r\n" }, struct { name: string, b: string } { name: "extra LF in chunk size", b: "1\r\r\na\r\n0\r\n" }, struct { name: string, b: string } { name: "bare LF in chunk data", b: "1\r\na\n0\r\n" }, struct { name: string, b: string } { name: "bare LF in chunk extension", b: "1;\na\r\n0\r\n" }] {
        t.run(test.name, function(mutable t: &testing::T) {
            let r = new_chunked_reader(strings::new_reader(test.b))
            let (got, err) = io::read_all(r)
            if err == nil {
                t.common.fatalf("unexpectedly parsed invalid chunked data:\n%q", got)
            }
        })
    }
}

struct FuncReader {
    f: (integer) -> ([byte], Error),
    i: integer,
    b: [byte],
    err: Error,
}

export function (mutable r: &FuncReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if r.b.length() == 0 and r.err == nil {
        (r.b, r.err) = r.f(r.i)
        r.i += 1
    }
    n = p.copy_from(r.b)
    r.b = r.b[n..]
    if r.b.length() > 0 {
        return (n, nil)
    }
    return (n, r.err)
}
