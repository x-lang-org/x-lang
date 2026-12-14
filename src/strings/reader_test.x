// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/reader_test.go
module strings_test

import bytes
import fmt
import io
import strings
import sync
import testing

export function test_reader(mutable t: &testing::T) {
    let mutable r = strings::new_reader("0123456789")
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
    }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } { seek: io::SEEK_START, off: -1, seekerr: "strings.Reader.Seek: negative position" }, struct { off: int64, seek: integer, n: integer, want: string, wantpos: int64, readerr: Error, seekerr: string } {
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
            t.common.errorf("%d. want seek error %q", i, tt.seekerr)
            continue
        }
        if err != nil and err.error() != tt.seekerr {
            t.common.errorf("%d. seek error = %q; want %q", i, err.error(), tt.seekerr)
            continue
        }
        if tt.wantpos != 0 and tt.wantpos != pos {
            t.common.errorf("%d. pos = %d, want %d", i, pos, tt.wantpos)
        }
        let buf = ([byte])::with_length(tt.n)
        let mutable n: integer = 0
        (n, err) = r.read(buf)
        if err != tt.readerr {
            t.common.errorf("%d. read = %v; want %v", i, err, tt.readerr)
            continue
        }
        let got = buf[..<n] as string
        if got != tt.want {
            t.common.errorf("%d. got %q; want %q", i, got, tt.want)
        }
    }
}

export function test_read_after_big_seek(mutable t: &testing::T) {
    let mutable r = strings::new_reader("0123456789")
    {
        let (_, err) = r.seek((1 << 31) + 5, io::SEEK_START)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (n, err) = r.read(([byte])::with_length(10))
        if n != 0 or err != io::eof {
            t.common.errorf("Read = %d, %v; want 0, EOF", n, err)
        }
    }
}

export function test_reader_at(mutable t: &testing::T) {
    let mutable r = strings::new_reader("0123456789")
    let tests: [struct { off: int64, n: integer, want: string, wanterr: any }] = [struct { off: int64, n: integer, want: string, wanterr: any } { off: 0, n: 10, want: "0123456789", wanterr: nil }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 1, n: 10, want: "123456789", wanterr: io::eof }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 1, n: 9, want: "123456789", wanterr: nil }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 11, n: 10, want: "", wanterr: io::eof }, struct { off: int64, n: integer, want: string, wanterr: any } { off: 0, n: 0, want: "", wanterr: nil }, struct { off: int64, n: integer, want: string, wanterr: any } {
        off: -1,
        n: 0,
        want: "",
        wanterr: "strings.Reader.ReadAt: negative offset",
    }]
    for (i, tt) in tests {
        let b = ([byte])::with_length(tt.n)
        let (rn, err) = r.read_at(b, tt.off)
        let got = b[..<rn] as string
        if got != tt.want {
            t.common.errorf("%d. got %q; want %q", i, got, tt.want)
        }
        if fmt::sprintf("%v", err) != fmt::sprintf("%v", tt.wanterr) {
            t.common.errorf("%d. got error = %v; want %v", i, err, tt.wanterr)
        }
    }
}

export function test_reader_at_concurrent(t: &testing::T) {
    let mutable r = strings::new_reader("0123456789")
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
    let mutable r = strings::new_reader("")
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

export function test_write_to(mutable t: &testing::T) {
    const STR = "0123456789"
    {
        let mutable i = 0
        while i <= STR.length() {
            let s = STR[i..]
            let mutable r = strings::new_reader(s)
            let mutable b = bytes::Buffer {}
            let (n, err) = r.write_to(&b)
            {
                let expect = s.length() as int64
                if n != expect {
                    t.common.errorf("got %v; want %v", n, expect)
                }
            }
            if err != nil {
                t.common.errorf("for length %d: got error = %v; want nil", s.length(), err)
            }
            if b.string() != s {
                t.common.errorf("got string %q; want %q", b.string(), s)
            }
            if r.len() != 0 {
                t.common.errorf("reader contains %v bytes; want 0", r.len())
            }
            i += 1
        }
    }
}

// tests that Len is affected by reads, but Size is not.
export function test_reader_len_size(mutable t: &testing::T) {
    let mutable r = strings::new_reader("abc")
    io::copy_n(io::discard, r, 1)
    if r.len() != 2 {
        t.common.errorf("Len = %d; want 2", r.len())
    }
    if r.size() != 3 {
        t.common.errorf("Size = %d; want 3", r.size())
    }
}

export function test_reader_reset(mutable t: &testing::T) {
    let mutable r = strings::new_reader("世界")
    {
        let (_, _, err) = r.read_rune()
        if err != nil {
            t.common.errorf("ReadRune: unexpected error: %v", err)
        }
    }
    const WANT = "abcdef"
    r.reset(WANT)
    {
        let err = r.unread_rune()
        if err == nil {
            t.common.errorf("UnreadRune: expected error, got nil")
        }
    }
    let (buf, err) = io::read_all(r)
    if err != nil {
        t.common.errorf("ReadAll: unexpected error: %v", err)
    }
    {
        let got = buf as string
        if got != WANT {
            t.common.errorf("ReadAll: got %q, want %q", got, WANT)
        }
    }
}

export function test_reader_zero(mutable t: &testing::T) {
    {
        let l = (&strings::Reader {}).len()
        if l != 0 {
            t.common.errorf("Len: got %d, want 0", l)
        }
    }
    {
        let (n, err) = (&strings::Reader {}).read(nil)
        if n != 0 or err != io::eof {
            t.common.errorf("Read: got %d, %v; want 0, io.EOF", n, err)
        }
    }
    {
        let (n, err) = (&strings::Reader {}).read_at(nil, 11)
        if n != 0 or err != io::eof {
            t.common.errorf("ReadAt: got %d, %v; want 0, io.EOF", n, err)
        }
    }
    {
        let (b, err) = (&strings::Reader {}).read_byte()
        if b != 0 or err != io::eof {
            t.common.errorf("ReadByte: got %d, %v; want 0, io.EOF", b, err)
        }
    }
    {
        let (ch, size, err) = (&strings::Reader {}).read_rune()
        if ch != 0 or size != 0 or err != io::eof {
            t.common.errorf("ReadRune: got %d, %d, %v; want 0, 0, io.EOF", ch, size, err)
        }
    }
    {
        let (offset, err) = (&strings::Reader {}).seek(11, io::SEEK_START)
        if offset != 11 or err != nil {
            t.common.errorf("Seek: got %d, %v; want 11, nil", offset, err)
        }
    }
    {
        let s = (&strings::Reader {}).size()
        if s != 0 {
            t.common.errorf("Size: got %d, want 0", s)
        }
    }
    if (&strings::Reader {}).unread_byte() == nil {
        t.common.errorf("UnreadByte: got nil, want error")
    }
    if (&strings::Reader {}).unread_rune() == nil {
        t.common.errorf("UnreadRune: got nil, want error")
    }
    {
        let (n, err) = (&strings::Reader {}).write_to(io::discard)
        if n != 0 or err != nil {
            t.common.errorf("WriteTo: got %d, %v; want 0, nil", n, err)
        }
    }
}
