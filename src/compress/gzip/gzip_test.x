// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/gzip/gzip_test.go
module gzip

import bufio
import bytes
import io
import reflect
import testing
import time

// test_empty tests that an empty payload still forms a valid GZIP stream.
export function test_empty(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    {
        let err = new_writer(buf).close()
        if err != nil {
            t.common.fatalf("Writer.Close: %v", err)
        }
    }
    let (mutable r, mutable err) = new_reader(buf)
    if err != nil {
        t.common.fatalf("NewReader: %v", err)
    }
    {
        let want = Header { os: 255 }
        if not reflect::deep_equal(r.header, want) {
            t.common.errorf("Header mismatch:\ngot  %#v\nwant %#v", r.header, want)
        }
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(r)
    if err != nil {
        t.common.fatalf("ReadAll: %v", err)
    }
    if b.length() != 0 {
        t.common.fatalf("got %d bytes, want 0", b.length())
    }
    {
        let err = r.close()
        if err != nil {
            t.common.fatalf("Reader.Close: %v", err)
        }
    }
}

// test_round_trip tests that gzipping and then gunzipping is the identity
// function.
export function test_round_trip(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    w.header.comment = "comment"
    w.header.extra = "extra" as [byte]
    w.header.mod_time = time::unix(1e8, 0)
    w.header.name = "name"
    {
        let (_, err) = w.write("payload" as [byte])
        if err != nil {
            t.common.fatalf("Write: %v", err)
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatalf("Writer.Close: %v", err)
        }
    }
    let (mutable r, mutable err) = new_reader(buf)
    if err != nil {
        t.common.fatalf("NewReader: %v", err)
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(r)
    if err != nil {
        t.common.fatalf("ReadAll: %v", err)
    }
    if b as string != "payload" {
        t.common.fatalf("payload is %q, want %q", b as string, "payload")
    }
    if r.header.comment != "comment" {
        t.common.fatalf("comment is %q, want %q", r.header.comment, "comment")
    }
    if r.header.extra as string != "extra" {
        t.common.fatalf("extra is %q, want %q", r.header.extra, "extra")
    }
    if r.header.mod_time.unix() != 1e8 {
        t.common.fatalf("mtime is %d, want %d", r.header.mod_time.unix(), 1e8 as uint32)
    }
    if r.header.name != "name" {
        t.common.fatalf("name is %q, want %q", r.header.name, "name")
    }
    {
        let err = r.close()
        if err != nil {
            t.common.fatalf("Reader.Close: %v", err)
        }
    }
}

// test_latin1 tests the internal functions for converting to and from Latin-1.
export function test_latin1(mutable t: &testing::T) {
    let latin1: [byte] = [0xc4, 'u', 0xdf, 'e', 'r', 'u', 'n', 'g', 0]
    let utf8 = "Äußerung"
    let mutable z = Reader { r: bufio::new_reader(bytes::new_reader(latin1)) }
    let (mutable s, mutable err) = z.read_string()
    if err != nil {
        t.common.fatalf("readString: %v", err)
    }
    if s != utf8 {
        t.common.fatalf("read latin-1: got %q, want %q", s, utf8)
    }
    let mutable buf = bytes::new_buffer(([byte])::with_capacity(latin1.length()))
    let mutable c = Writer { w: buf }
    {
        err = c.write_string(utf8)
        if err != nil {
            t.common.fatalf("writeString: %v", err)
        }
    }
    s = buf.string()
    if s != latin1 as string {
        t.common.fatalf("write utf-8: got %q, want %q", s, latin1 as string)
    }
}

// test_latin1_round_trip tests that metadata that is representable in Latin-1
// survives a round trip.
export function test_latin1_round_trip(mutable t: &testing::T) {
    let test_cases: [struct { name: string, ok: boolean }] = [
        struct { name: string, ok: boolean } { name: "", ok: true },
        struct { name: string, ok: boolean } { name: "ASCII is OK", ok: true },
        struct { name: string, ok: boolean } { name: "unless it contains a NUL\x00", ok: false },
        struct { name: string, ok: boolean } { name: "no matter where \x00 occurs", ok: false },
        struct { name: string, ok: boolean } { name: "\x00\x00\x00", ok: false },
        struct { name: string, ok: boolean } { name: "Látin-1 also passes (U+00E1)", ok: true },
        struct { name: string, ok: boolean } { name: "but LĀtin Extended-A (U+0100) does not", ok: false },
        struct { name: string, ok: boolean } { name: "neither does 日本語", ok: false },
        struct { name: string, ok: boolean } { name: "invalid UTF-8 also \xffails", ok: false },
        struct { name: string, ok: boolean } { name: "\x00 as does Látin-1 with NUL", ok: false }
    ]
    for tc in test_cases {
        let buf = &bytes::Buffer {}
        let mutable w = new_writer(buf)
        w.header.name = tc.name
        let mutable err = w.close()
        if (err == nil) != tc.ok {
            t.common.errorf("Writer.Close: name = %q, err = %v", tc.name, err)
            continue
        }
        if not tc.ok {
            continue
        }
        let mutable r: &Reader = nil
        (r, err) = new_reader(buf)
        if err != nil {
            t.common.errorf("NewReader: %v", err)
            continue
        }
        (_, err) = io::read_all(r)
        if err != nil {
            t.common.errorf("ReadAll: %v", err)
            continue
        }
        if r.header.name != tc.name {
            t.common.errorf("name is %q, want %q", r.header.name, tc.name)
            continue
        }
        {
            let err = r.close()
            if err != nil {
                t.common.errorf("Reader.Close: %v", err)
                continue
            }
        }
    }
}

export function test_writer_flush(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    w.header.comment = "comment"
    w.header.extra = "extra" as [byte]
    w.header.mod_time = time::unix(1e8, 0)
    w.header.name = "name"
    let n0 = buf.len()
    if n0 != 0 {
        t.common.fatalf("buffer size = %d before writes; want 0", n0)
    }
    {
        let err = w.flush()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let n1 = buf.len()
    if n1 == 0 {
        t.common.fatal("no data after first flush")
    }
    w.write("x" as [byte])
    let n2 = buf.len()
    if n1 != n2 {
        t.common.fatalf("after writing a single byte, size changed from %d to %d; want no change", n1, n2)
    }
    {
        let err = w.flush()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let n3 = buf.len()
    if n2 == n3 {
        t.common.fatal("Flush didn't flush any data")
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

// Multiple gzip files concatenated form a valid gzip file.
export function test_concat(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable w = new_writer(&buf)
    w.write("hello " as [byte])
    w.close()
    w = new_writer(&buf)
    w.write("world\n" as [byte])
    w.close()
    let (r, mutable err) = new_reader(&buf)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable data: [byte] = nil
    (data, err) = io::read_all(r)
    if data as string != "hello world\n" or err != nil {
        t.common.fatalf("ReadAll = %q, %v, want %q, nil", data, err, "hello world")
    }
}

export function test_writer_reset(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let mutable buf2 = &bytes::Buffer {}
    let mutable z = new_writer(buf)
    let msg = "hello world" as [byte]
    z.write(msg)
    z.close()
    z.reset(buf2)
    z.write(msg)
    z.close()
    if buf.string() != buf2.string() {
        t.common.errorf("buf2 %q != original buf of %q", buf2.string(), buf.string())
    }
}

struct LimitedWriter {
    export n: integer,
}

export function (mutable l: &LimitedWriter).write(p: [byte]) -> (integer, Error) {
    {
        let n = l.n
        if n < p.length() {
            l.n = 0
            return (n, io::err_short_write)
        }
    }
    l.n -= p.length()
    return (p.length(), nil)
}

// Write should never return more bytes than the input slice.
export function test_limited_write(mutable t: &testing::T) {
    let msg = "a" as [byte]
    {
        let mutable lim = 2
        while lim < 20 {
            let mutable z = new_writer(&LimitedWriter { n: lim })
            {
                let (n, _) = z.write(msg)
                if n > msg.length() {
                    t.common.errorf("Write() = %d, want %d or less", n, msg.length())
                }
            }
            z.reset(&LimitedWriter { n: lim })
            z.header = Header { comment: "comment", extra: "extra" as [byte], mod_time: time::now(), name: "name", os: 1 }
            {
                let (n, _) = z.write(msg)
                if n > msg.length() {
                    t.common.errorf("Write() = %d, want %d or less", n, msg.length())
                }
            }
            lim += 1
        }
    }
}
