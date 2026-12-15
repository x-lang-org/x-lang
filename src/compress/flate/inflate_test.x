// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/compress/flate/inflate_test.x
module flate

import bufio
import bytes
import io
import strings
import testing

export function test_reset(mutable t: &testing::T) {
    let ss = ["lorem ipsum izzle fo rizzle", "the quick brown fox jumped over"]
    let mutable deflated = ([bytes::Buffer])::with_length(2)
    for (i, s) in ss {
        let (mutable w, _) = new_writer(&deflated[i], 1)
        w.write(s as [byte])
        w.close()
    }
    let mutable inflated = ([bytes::Buffer])::with_length(2)
    let f = new_reader(&deflated[0])
    io::copy(&inflated[0], f)
    (assert_as<Resetter>(f)).reset(&deflated[1], nil)
    io::copy(&inflated[1], f)
    f.close()
    for (i, s) in ss {
        if s != inflated[i].string() {
            t.errorf("inflated[%d]:\ngot  %q\nwant %q", i, &inflated[i], s)
        }
    }
}

export function test_reader_truncated(mutable t: &testing::T) {
    let vectors: [struct { input: string, output: string }] = [
        struct { input: string, output: string } { input: "\x00", output: "" },
        struct { input: string, output: string } { input: "\x00\f", output: "" },
        struct { input: string, output: string } { input: "\x00\f\x00", output: "" },
        struct { input: string, output: string } { input: "\x00\f\x00\xf3\xff", output: "" },
        struct { input: string, output: string } { input: "\x00\f\x00\xf3\xffhello", output: "hello" },
        struct { input: string, output: string } { input: "\x00\f\x00\xf3\xffhello, world", output: "hello, world" },
        struct { input: string, output: string } { input: "\x02", output: "" },
        struct { input: string, output: string } { input: "\xf2H\xcd", output: "He" },
        struct { input: string, output: string } { input: "\xf2H͙0a\u0084\t", output: "Hel\x90\x90\x90\x90\x90" },
        struct { input: string, output: string } { input: "\xf2H͙0a\u0084\t\x00", output: "Hel\x90\x90\x90\x90\x90" }
    ]
    for (i, v) in vectors {
        let r = strings::new_reader(v.input)
        let zr = new_reader(r)
        let (b, err) = io::read_all(zr)
        if err != io::err_unexpected_eof {
            t.errorf("test %d, error mismatch: got %v, want io.ErrUnexpectedEOF", i, err)
        }
        if b as string != v.output {
            t.errorf("test %d, output mismatch: got %q, want %q", i, b, v.output)
        }
    }
}

export function test_reset_dict(mutable t: &testing::T) {
    let dict = "the lorem fox" as [byte]
    let ss = ["lorem ipsum izzle fo rizzle", "the quick brown fox jumped over"]
    let mutable deflated = ([bytes::Buffer])::with_length(ss.length())
    for (i, s) in ss {
        let (mutable w, _) = new_writer_dict(&deflated[i], DEFAULT_COMPRESSION, dict)
        w.write(s as [byte])
        w.close()
    }
    let mutable inflated = ([bytes::Buffer])::with_length(ss.length())
    let f = new_reader(nil)
    for i in 0..<inflated.length() {
        (assert_as<Resetter>(f)).reset(&deflated[i], dict)
        io::copy(&inflated[i], f)
    }
    f.close()
    for (i, s) in ss {
        if s != inflated[i].string() {
            t.errorf("inflated[%d]:\ngot  %q\nwant %q", i, &inflated[i], s)
        }
    }
}

export function test_reader_reuses_reader_buffer(mutable t: &testing::T) {
    let encoded_reader = bytes::new_reader(([byte])::with_length(0))
    let encoded_not_byte_reader = Anon_inflate_test_0 { reader: encoded_reader }
    t.run("BufferIsReused", function(mutable t: &testing::T) {
        let mutable f = assert_as<&Decompressor>(new_reader(encoded_not_byte_reader))
        let (bufio_r, ok) = try_as<&bufio::Reader>(f.r)
        if not ok {
            t.fatalf("bufio.Reader should be created")
        }
        f.reset(encoded_not_byte_reader, nil)
        if bufio_r != f.r {
            t.fatalf("bufio.Reader was not reused")
        }
    })
    t.run("BufferIsNotReusedWhenGotByteReader", function(mutable t: &testing::T) {
        let mutable f = assert_as<&Decompressor>(new_reader(encoded_not_byte_reader))
        {
            let (_, ok) = try_as<&bufio::Reader>(f.r)
            if not ok {
                t.fatalf("bufio.Reader should be created")
            }
        }
        f.reset(encoded_reader, nil)
        if f.r != encoded_reader {
            t.fatalf("provided io.ByteReader should be used directly")
        }
    })
    t.run("BufferIsCreatedAfterByteReader", function(mutable t: &testing::T) {
        for (i, r) in (([io::Reader]) { encoded_reader, bufio::new_reader(encoded_reader) }) {
            let mutable f = assert_as<&Decompressor>(new_reader(r))
            if f.r != r {
                t.fatalf("provided io.ByteReader should be used directly, i=%d", i)
            }
            f.reset(encoded_not_byte_reader, nil)
            {
                let (_, ok) = try_as<&bufio::Reader>(f.r)
                if not ok {
                    t.fatalf("bufio.Reader should be created, i=%d", i)
                }
            }
        }
    })
}

struct Anon_inflate_test_0 {
    export reader: io::Reader,
}

export function (self_recv: Anon_inflate_test_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
