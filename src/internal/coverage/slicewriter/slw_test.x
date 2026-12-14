// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/slicewriter/slw_test.go
module slicewriter

import io
import testing

export function test_slice_writer(mutable t: &testing::T) {
    let sleq = function(mutable t: &testing::T, got: [byte], want: [byte]) {
        t.common.helper()
        if got.length() != want.length() {
            t.common.fatalf("bad length got %d want %d", got.length(), want.length())
        }
        for i in 0..<got.length() {
            if got[i] != want[i] {
                t.common.fatalf("bad read at %d got %d want %d", i, got[i], want[i])
            }
        }
    }
    let wf = function(mutable t: &testing::T, mutable ws: &WriteSeeker, p: [byte]) {
        t.common.helper()
        let (nw, werr) = ws.write(p)
        if werr != nil {
            t.common.fatalf("unexpected write error: %v", werr)
        }
        if nw != p.length() {
            t.common.fatalf("wrong amount written want %d got %d", p.length(), nw)
        }
    }
    let rf = function(mutable t: &testing::T, mutable ws: &WriteSeeker, p: [byte]) {
        t.common.helper()
        let b = ([byte])::with_length(p.length())
        let (nr, rerr) = ws.read(b)
        if rerr != nil {
            t.common.fatalf("unexpected read error: %v", rerr)
        }
        if nr != p.length() {
            t.common.fatalf("wrong amount read want %d got %d", p.length(), nr)
        }
        sleq(t, b, p)
    }
    let sk = function(mutable t: &testing::T, mutable ws: &WriteSeeker, offset: int64, whence: integer) -> int64 {
        t.common.helper()
        let (off, err) = ws.seek(offset, whence)
        if err != nil {
            t.common.fatalf("unexpected seek error: %v", err)
        }
        return off
    }
    let wp1: [byte] = [1, 2]
    let mutable ws = &WriteSeeker {}
    wf(t, ws, wp1)
    sleq(t, ws.bytes_written(), wp1)
    rf(t, ws, [])
    let wp2: [byte] = [7, 8, 9]
    wf(t, ws, wp2)
    let mutable wpex: [byte] = [1, 2, 7, 8, 9]
    sleq(t, ws.bytes_written(), wpex)
    rf(t, ws, [])
    sk(t, ws, 1, io::SEEK_START)
    rf(t, ws, [2, 7])
    sk(t, ws, -2, io::SEEK_CURRENT)
    rf(t, ws, [2, 7])
    sk(t, ws, -4, io::SEEK_END)
    rf(t, ws, [2, 7])
    let off = sk(t, ws, 0, io::SEEK_END)
    sk(t, ws, off, io::SEEK_START)
    sk(t, ws, 1, io::SEEK_START)
    wf(t, ws, [9, 11])
    wpex = [1, 9, 11, 8, 9]
    sleq(t, ws.bytes_written(), wpex)
    let ws2 = &WriteSeeker {}
    sk(t, ws2, 0, io::SEEK_START)
    sk(t, ws2, 0, io::SEEK_CURRENT)
    sk(t, ws2, 0, io::SEEK_END)
    let (_, mutable err) = ws.seek(-1, io::SEEK_START)
    if err == nil {
        t.common.fatalf("expected error on invalid -1 seek")
    }
    (_, err) = ws.seek((ws.bytes_written().length() + 1) as int64, io::SEEK_START)
    if err == nil {
        t.common.fatalf("expected error on invalid %d seek", ws.bytes_written().length())
    }
    ws.seek(0, io::SEEK_START)
    (_, err) = ws.seek(-1, io::SEEK_CURRENT)
    if err == nil {
        t.common.fatalf("expected error on invalid -1 seek")
    }
    (_, err) = ws.seek((ws.bytes_written().length() + 1) as int64, io::SEEK_CURRENT)
    if err == nil {
        t.common.fatalf("expected error on invalid %d seek", ws.bytes_written().length())
    }
    (_, err) = ws.seek(1, io::SEEK_END)
    if err == nil {
        t.common.fatalf("expected error on invalid 1 seek")
    }
    let bsamt = (-1 * ws.bytes_written().length() - 1) as int64
    (_, err) = ws.seek(bsamt, io::SEEK_END)
    if err == nil {
        t.common.fatalf("expected error on invalid %d seek", bsamt)
    }
    (_, err) = ws.seek(-1, io::SEEK_START + 9)
    if err == nil {
        t.common.fatalf("expected error on invalid seek mode")
    }
}
