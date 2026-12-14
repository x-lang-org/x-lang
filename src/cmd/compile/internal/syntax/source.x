// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements source, a buffered rune reader
// specialized for scanning Go code: Reading
// ASCII characters, maintaining current (line, col)
// position information, and recording of the most
// recently read source segment are highly optimized.
// This file is self-contained (go tool compile source.go
// compiles) and thus could be made into its own package.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/source.go
module syntax

import io
import unicode.utf8

struct Source {
    in: io::Reader,
    errh: (uint, uint, string) -> unit,
    buf: [byte],
    ioerr: Error,
    b: integer,
    r: integer,
    e: integer,
    line: uint,
    col: uint,
    ch: character,
    chw: integer,
}

const SENTINEL = utf8::RUNE_SELF

function (mutable s: &Source).init(in: io::Reader, errh: (uint, uint, string) -> unit) {
    s.in = in
    s.errh = errh
    if s.buf == nil {
        s.buf = ([byte])::with_length(next_size(0))
    }
    s.buf[0] = SENTINEL
    s.ioerr = nil
    (s.b, s.r, s.e) = (-1, 0, 0)
    (s.line, s.col) = (0, 0)
    s.ch = ' '
    s.chw = 0
}

// starting points for line and column numbers
const LINEBASE = 1

const COLBASE = 1

// Source.pos returns the (line, col) source position of s.ch.
function (s: &Source).pos() -> (uint, uint) {
    return (LINEBASE + s.line, COLBASE + s.col)
}

// Source.error reports the error msg at source position s.pos().
function (mutable s: &Source).error(msg: string) {
    let (line, col) = s.pos()
    s.errh(line, col, msg)
}

// Source.start starts a new active source segment (including s.ch).
// As long as stop has not been called, the active segment's
// bytes (excluding s.ch) may be retrieved by calling segment.
function (mutable s: &Source).start() {
    s.b = s.r - s.chw
}

function (mutable s: &Source).stop() {
    s.b = -1
}

function (s: &Source).segment() -> [byte] {
    return s.buf[s.b..<s.r - s.chw]
}

// Source.rewind rewinds the scanner's read position and character s.ch
// to the start of the currently active segment, which must not
// contain any newlines (otherwise position information will be
// incorrect). Currently, rewind is only needed for handling the
// source sequence ".."; it must not be called outside an active
// segment.
function (mutable s: &Source).rewind() {
    if s.b < 0 {
        panic("no active segment")
    }
    s.col -= (s.r - s.b) as uint
    s.r = s.b
    s.nextch()
}

function (mutable s: &Source).nextch() {
    label 'redo:
    s.col += s.chw as uint
    if s.ch == '\n' {
        s.line += 1
        s.col = 0
    }
    {
        s.ch = s.buf[s.r] as character
        if s.ch < SENTINEL {
            s.r += 1
            s.chw = 1
            if s.ch == 0 {
                s.error("invalid NUL character")
                jump 'redo
            }
            return
        }
    }
    while s.e - s.r < utf8::UTF_MAX and not utf8::full_rune(s.buf[s.r..<s.e]) and s.ioerr == nil {
        s.fill()
    }
    if s.r == s.e {
        if s.ioerr != io::eof {
            s.error("I/O error: " + s.ioerr.error())
            s.ioerr = nil
        }
        s.ch = -1
        s.chw = 0
        return
    }
    (s.ch, s.chw) = utf8::decode_rune(s.buf[s.r..<s.e])
    s.r += s.chw
    if s.ch == utf8::RUNE_ERROR and s.chw == 1 {
        s.error("invalid UTF-8 encoding")
        jump 'redo
    }
    // BOM's are only allowed as the first character in a file
    const BOM = 0xfeff
    if s.ch == BOM {
        if s.line > 0 or s.col > 0 {
            s.error("invalid BOM in the middle of the file")
        }
        jump 'redo
    }
}

// Source.fill reads more source bytes into s.buf.
// It returns with at least one more byte in the buffer, or with s.ioerr != nil.
function (mutable s: &Source).fill() {
    let mutable b = s.r
    if s.b >= 0 {
        b = s.b
        s.b = 0
    }
    let content = s.buf[b..<s.e]
    if content.length() * 2 > s.buf.length() {
        s.buf = ([byte])::with_length(next_size(s.buf.length()))
        s.buf.copy_from(content)
    } else if b > 0 {
        s.buf.copy_from(content)
    }
    s.r -= b
    s.e -= b
    {
        let mutable i = 0
        while i < 10 {
            let mutable n: integer = 0
            (n, s.ioerr) = s.in.read(s.buf[s.e..<s.buf.length() - 1])
            if n < 0 {
                panic("negative read")
            }
            if n > 0 or s.ioerr != nil {
                s.e += n
                s.buf[s.e] = SENTINEL
                return
            }
            i += 1
        }
    }
    s.buf[s.e] = SENTINEL
    s.ioerr = io::err_no_progress
}

// next_size returns the next bigger size for a buffer of a given size.
function next_size(size: integer) -> integer {
    const MIN = 4 << 10
    const MAX = 1 << 20
    if size < MIN {
        return MIN
    }
    if size <= MAX {
        return size << 1
    }
    return size + MAX
}
