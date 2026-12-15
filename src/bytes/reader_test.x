// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/bytes/reader_test.x
module bytes_test

import bytes as .
import fmt
import io
import sync
import testing
import bytes as bytes_pkg

export function test_reader(mutable t: &testing::T) {
    let mutable r = new_reader("0123456789" as [byte])
    let tests: [struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string }] = [struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } {
        seek: io::SEEK_START,
        off: 0,
        n: 20,
        want: "0123456789",
    }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } {
        seek: io::SEEK_START,
        off: 1,
        n: 1,
        want: "1",
    }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } {
        seek: io::SEEK_CURRENT,
        off: 1,
        wantpos: 3,
        n: 2,
        want: "34",
    }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } { seek: io::SEEK_START, off: -1, seekerr: "bytes.Reader.Seek: negative position" }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } {
        seek: io::SEEK_START,
        off: 1 << 33,
        wantpos: 1 << 33,
        readerr: io::eof,
    }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } {
        seek: io::SEEK_CURRENT,
        off: 1,
        wantpos: (1 << 33) + 1,
        readerr: io::eof,
    }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } { seek: io::SEEK_START, n: 5, want: "01234" }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } { seek: io::SEEK_CURRENT, n: 5, want: "56789" }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } {
        seek: io::SEEK_END,
        off: -1,
        n: 1,
        wantpos: 9,
        want: "9",
    }]
    for (i, tt) in tests {
        let (pos, mutable err) = r.seek(tt.off, tt.seek)
        if err == nil and tt.seekerr != "" {
            t.errorf("%d. want seek error %q", i, tt.seekerr)
            continue
        }
        if err != nil and err.error() != tt.seekerr {
            t.errorf("%d. seek error = %q; want %q", i, err.error(), tt.seekerr)
            continue
        }
        if tt.wantpos != 0 and tt.wantpos != pos {
            t.errorf("%d. pos = %d, want %d", i, pos, tt.wantpos)
        }
        let buf = ([byte])::with_length(tt.n)
        let (n, _re_0_1) = r.read(buf)
        err = _re_0_1
        if err != tt.readerr {
            t.errorf("%d. read = %v; want %v", i, err, tt.readerr)
            continue
        }
        let got = buf[..<n] as string
        if got != tt.want {
            t.errorf("%d. got %q; want %q", i, got, tt.want)
        }
    }
}

export function test_read_after_big_seek(mutable t: &testing::T) {
    let mutable r = new_reader("0123456789" as [byte])
    {
        let (_, err) = r.seek((1 << 31) + 5, io::SEEK_START)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (n, err) = r.read(([byte])::with_length(10))
        if n != 0 or err != io::eof {
            t.errorf("Read = %d, %v; want 0, EOF", n, err)
        }
    }
}

export function test_reader_at(mutable t: &testing::T) {
    let mutable r = new_reader("0123456789" as [byte])
    let tests: [struct { off: int64, n: integer, want: string, wanterr: any }] = [struct { off: int64, n: integer, want: string, wanterr: any } { off: 0, n: 10, want: "0123456789", wanterr: nil }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 1, n: 10, want: "123456789", wanterr: io::eof }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 1, n: 9, want: "123456789", wanterr: nil }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 11, n: 10, want: "", wanterr: io::eof }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 0, n: 0, want: "", wanterr: nil }, struct { off: int64, n: integer, want: string, wanterr: any } {
        off: -1,
        n: 0,
        want: "",
        wanterr: "bytes.Reader.ReadAt: negative offset",
    }]
    for (i, tt) in tests {
        let b = ([byte])::with_length(tt.n)
        let (rn, err) = r.read_at(b, tt.off)
        let got = b[..<rn] as string
        if got != tt.want {
            t.errorf("%d. got %q; want %q", i, got, tt.want)
        }
        if fmt::sprintf("%v", err) != fmt::sprintf("%v", tt.wanterr) {
            t.errorf("%d. got error = %v; want %v", i, err, tt.wanterr)
        }
    }
}

export function test_reader_at_concurrent(t: &testing::T) {
    let mutable r = new_reader("0123456789" as [byte])
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 5 {
            wg.add(1)
            concurrently { function(i: integer) {
                defer wg.done()
                let buf: [byte; 1] = ([byte; 1])::zero()
                r.read_at(buf[..], i as int64)
            }(i) }
            i += 1
        }
    }
    wg.wait()
}

export function test_empty_reader_concurrent(t: &testing::T) {
    let mutable r = new_reader(([byte])::with_length(0))
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 5 {
            wg.add(2)
            concurrently { function() {
                defer wg.done()
                let buf: [byte; 1] = ([byte; 1])::zero()
                r.read(buf[..])
            }() }
            concurrently { function() {
                defer wg.done()
                r.read(nil)
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_reader_write_to(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 30 {
            let mutable l: integer = 0
            if i > 0 {
                l = test_string.length() / i
            }
            let s = test_string[..<l]
            let mutable r = new_reader(test_bytes[..<l])
            let mutable b: Buffer = bytes_pkg::Buffer {}
            let (n, err) = r.write_to(&b)
            {
                let expect = s.length() as int64
                if n != expect {
                    t.errorf("got %v; want %v", n, expect)
                }
            }
            if err != nil {
                t.errorf("for length %d: got error = %v; want nil", l, err)
            }
            if b.string() != s {
                t.errorf("got string %q; want %q", b.string(), s)
            }
            if r.len() != 0 {
                t.errorf("reader contains %v bytes; want 0", r.len())
            }
            i += 3
        }
    }
}

export function test_reader_len(mutable t: &testing::T) {
    const DATA = "hello world"
    let mutable r = new_reader(DATA as [byte])
    {
        let got = r.len()
        let want = 11
        if got != want {
            t.errorf("r.Len(): got %d, want %d", got, want)
        }
    }
    {
        let (n, err) = r.read(([byte])::with_length(10))
        if err != nil or n != 10 {
            t.errorf("Read failed: read %d %v", n, err)
        }
    }
    {
        let got = r.len()
        let want = 1
        if got != want {
            t.errorf("r.Len(): got %d, want %d", got, want)
        }
    }
    {
        let (n, err) = r.read(([byte])::with_length(1))
        if err != nil or n != 1 {
            t.errorf("Read failed: read %d %v; want 1, nil", n, err)
        }
    }
    {
        let got = r.len()
        let want = 0
        if got != want {
            t.errorf("r.Len(): got %d, want %d", got, want)
        }
    }
}

export let unread_rune_error_tests: [struct { name: string, f: (&Reader) -> unit }] = [struct { name: string, f: (&bytes_pkg::Reader) -> unit } { name: "Read", f: function(mutable r: &Reader) {
    r.read([0])
} }, struct { name: string, f: (&bytes_pkg::Reader) -> unit } { name: "ReadByte", f: function(mutable r: &Reader) {
    r.read_byte()
} }, struct { name: string, f: (&bytes_pkg::Reader) -> unit } { name: "UnreadRune", f: function(mutable r: &Reader) {
    r.unread_rune()
} }, struct { name: string, f: (&bytes_pkg::Reader) -> unit } { name: "Seek", f: function(mutable r: &Reader) {
    r.seek(0, io::SEEK_CURRENT)
} }, struct { name: string, f: (&bytes_pkg::Reader) -> unit } { name: "WriteTo", f: function(mutable r: &Reader) {
    r.write_to(&Buffer {})
} }]

export function test_unread_rune_error(mutable t: &testing::T) {
    for tt in unread_rune_error_tests {
        let mutable reader = new_reader("0123456789" as [byte])
        {
            let (_, _, err) = reader.read_rune()
            if err != nil {
                t.fatal(err)
            }
        }
        tt.f(reader)
        let err = reader.unread_rune()
        if err == nil {
            t.errorf("Unreading after %s: expected error", tt.name)
        }
    }
}

export function test_reader_double_unread_rune(mutable t: &testing::T) {
    let mutable buf = new_buffer("groucho" as [byte])
    {
        let (_, _, err) = buf.read_rune()
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = buf.unread_byte()
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = buf.unread_byte()
        if err == nil {
            t.fatal("UnreadByte: expected error, got nil")
        }
    }
}

// verify that copying from an empty reader always has the same results,
// regardless of the presence of a WriteTo method.
export function test_reader_copy_nothing(mutable t: &testing::T) {
    struct NErr {
        n: int64,
        err: Error,
    }
    let discard = JustWriter_reader_test_2 { writer: io::discard }
    let mutable with_val = NErr {}
    let mutable with_out = NErr {}
    (with_val.n, with_val.err) = io::copy(discard, new_reader(nil))
    (with_out.n, with_out.err) = io::copy(discard, JustReader_reader_test_1 { reader: new_reader(nil) })
    if with_val != with_out {
        t.errorf("behavior differs: with = %#v; without: %#v", with_val, with_out)
    }
}

// tests that Len is affected by reads, but Size is not.
export function test_reader_len_size(mutable t: &testing::T) {
    let mutable r = new_reader("abc" as [byte])
    io::copy_n(io::discard, r, 1)
    if r.len() != 2 {
        t.errorf("Len = %d; want 2", r.len())
    }
    if r.size() != 3 {
        t.errorf("Size = %d; want 3", r.size())
    }
}

export function test_reader_reset(mutable t: &testing::T) {
    let mutable r = new_reader("世界" as [byte])
    {
        let (_, _, err) = r.read_rune()
        if err != nil {
            t.errorf("ReadRune: unexpected error: %v", err)
        }
    }
    const WANT = "abcdef"
    r.reset(WANT as [byte])
    {
        let err = r.unread_rune()
        if err == nil {
            t.errorf("UnreadRune: expected error, got nil")
        }
    }
    let (buf, err) = io::read_all(r)
    if err != nil {
        t.errorf("ReadAll: unexpected error: %v", err)
    }
    {
        let got = buf as string
        if got != WANT {
            t.errorf("ReadAll: got %q, want %q", got, WANT)
        }
    }
}

export function test_reader_zero(mutable t: &testing::T) {
    {
        let l = (&Reader {}).len()
        if l != 0 {
            t.errorf("Len: got %d, want 0", l)
        }
    }
    {
        let (n, err) = (&Reader {}).read(nil)
        if n != 0 or err != io::eof {
            t.errorf("Read: got %d, %v; want 0, io.EOF", n, err)
        }
    }
    {
        let (n, err) = (&Reader {}).read_at(nil, 11)
        if n != 0 or err != io::eof {
            t.errorf("ReadAt: got %d, %v; want 0, io.EOF", n, err)
        }
    }
    {
        let (b, err) = (&Reader {}).read_byte()
        if b != 0 or err != io::eof {
            t.errorf("ReadByte: got %d, %v; want 0, io.EOF", b, err)
        }
    }
    {
        let (ch, size, err) = (&Reader {}).read_rune()
        if ch != 0 or size != 0 or err != io::eof {
            t.errorf("ReadRune: got %d, %d, %v; want 0, 0, io.EOF", ch, size, err)
        }
    }
    {
        let (offset, err) = (&Reader {}).seek(11, io::SEEK_START)
        if offset != 11 or err != nil {
            t.errorf("Seek: got %d, %v; want 11, nil", offset, err)
        }
    }
    {
        let s = (&Reader {}).size()
        if s != 0 {
            t.errorf("Size: got %d, want 0", s)
        }
    }
    if (&Reader {}).unread_byte() == nil {
        t.errorf("UnreadByte: got nil, want error")
    }
    if (&Reader {}).unread_rune() == nil {
        t.errorf("UnreadRune: got nil, want error")
    }
    {
        let (n, err) = (&Reader {}).write_to(io::discard)
        if n != 0 or err != nil {
            t.errorf("WriteTo: got %d, %v; want 0, nil", n, err)
        }
    }
}

struct JustReader_reader_test_1 {
    export reader: io::Reader,
}

export function (self_recv: JustReader_reader_test_1).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

struct JustWriter_reader_test_2 {
    export writer: io::Writer,
}

export function (self_recv: JustWriter_reader_test_2).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
