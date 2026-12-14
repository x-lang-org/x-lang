// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bytes/reader.go
module bytes

import errors
import io
import unicode.utf8

// A Reader implements the `io::Reader`, `io::ReaderAt`, `io::WriterTo`, `io::Seeker`,
// `io::ByteScanner`, and `io::RuneScanner` interfaces by reading from
// a byte slice.
// Unlike a `Buffer`, a Reader is read-only and supports seeking.
// The zero value for Reader operates like a Reader of an empty slice.
export struct Reader {
    s: [byte],
    i: int64,
    prev_rune: integer,
}

// Reader.len returns the number of bytes of the unread portion of the
// slice.
export function (r: &Reader).len() -> integer {
    if r.i >= r.s.length() as int64 {
        return 0
    }
    return ((r.s.length() as int64) - r.i) as integer
}

// Reader.size returns the original length of the underlying byte slice.
// Size is the number of bytes available for reading via `Reader.read_at`.
// The result is unaffected by any method calls except `Reader.reset`.
export function (r: &Reader).size() -> int64 {
    return r.s.length() as int64
}

// Reader.read implements the `io::Reader` interface.
export function (mutable r: &Reader).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if r.i >= r.s.length() as int64 {
        return (0, io::eof)
    }
    r.prev_rune = -1
    n = b.copy_from(r.s[r.i..])
    r.i += n as int64
    return (n, err)
}

// Reader.read_at implements the `io::ReaderAt` interface.
export function (r: &Reader).read_at(b: [byte], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if off < 0 {
        return (0, errors::new("bytes.Reader.ReadAt: negative offset"))
    }
    if off >= r.s.length() as int64 {
        return (0, io::eof)
    }
    n = b.copy_from(r.s[off..])
    if n < b.length() {
        err = io::eof
    }
    return (n, err)
}

// Reader.read_byte implements the `io::ByteReader` interface.
export function (mutable r: &Reader).read_byte() -> (byte, Error) {
    r.prev_rune = -1
    if r.i >= r.s.length() as int64 {
        return (0, io::eof)
    }
    let b = r.s[r.i]
    r.i += 1
    return (b, nil)
}

// Reader.unread_byte complements `Reader.read_byte` in implementing the `io::ByteScanner` interface.
export function (mutable r: &Reader).unread_byte() -> Error {
    if r.i <= 0 {
        return errors::new("bytes.Reader.UnreadByte: at beginning of slice")
    }
    r.prev_rune = -1
    r.i -= 1
    return nil
}

// Reader.read_rune implements the `io::RuneReader` interface.
export function (mutable r: &Reader).read_rune() -> (character, integer, Error) {
    let mutable ch: character = '\0'
    let mutable size: integer = 0
    let err: Error = nil
    if r.i >= r.s.length() as int64 {
        r.prev_rune = -1
        return (0, 0, io::eof)
    }
    r.prev_rune = r.i as integer
    {
        let c = r.s[r.i]
        if c < utf8::RUNE_SELF {
            r.i += 1
            return (c as character, 1, nil)
        }
    }
    (ch, size) = utf8::decode_rune(r.s[r.i..])
    r.i += size as int64
    return (ch, size, err)
}

// Reader.unread_rune complements `Reader.read_rune` in implementing the `io::RuneScanner` interface.
export function (mutable r: &Reader).unread_rune() -> Error {
    if r.i <= 0 {
        return errors::new("bytes.Reader.UnreadRune: at beginning of slice")
    }
    if r.prev_rune < 0 {
        return errors::new("bytes.Reader.UnreadRune: previous operation was not ReadRune")
    }
    r.i = r.prev_rune as int64
    r.prev_rune = -1
    return nil
}

// Reader.seek implements the `io::Seeker` interface.
export function (mutable r: &Reader).seek(offset: int64, whence: integer) -> (int64, Error) {
    r.prev_rune = -1
    let mutable abs: int64 = 0
    when whence is {
        io::SEEK_START => {
            abs = offset
        }
        io::SEEK_CURRENT => {
            abs = r.i + offset
        }
        io::SEEK_END => {
            abs = (r.s.length() as int64) + offset
        }
        _ => {
            return (0, errors::new("bytes.Reader.Seek: invalid whence"))
        }
    }
    if abs < 0 {
        return (0, errors::new("bytes.Reader.Seek: negative position"))
    }
    r.i = abs
    return (abs, nil)
}

// Reader.write_to implements the `io::WriterTo` interface.
export function (mutable r: &Reader).write_to(w: io::Writer) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    r.prev_rune = -1
    if r.i >= r.s.length() as int64 {
        return (0, nil)
    }
    let b = r.s[r.i..]
    let mutable m: integer = 0
    (m, err) = w.write(b)
    if m > b.length() {
        panic("bytes.Reader.WriteTo: invalid Write count")
    }
    r.i += m as int64
    n = m as int64
    if m != b.length() and err == nil {
        err = io::err_short_write
    }
    return (n, err)
}

// Reader.reset resets the `Reader` to be reading from b.
export function (mutable r: &Reader).reset(b: [byte]) {
    *r = Reader { s: b, i: 0, prev_rune: -1 }
}

// new_reader returns a new `Reader` reading from b.
export function new_reader(b: [byte]) -> &Reader {
    return &Reader { s: b, i: 0, prev_rune: -1 }
}
