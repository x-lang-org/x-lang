// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/reader.go
module strings

import errors
import io
import unicode.utf8

// A Reader implements the `io::Reader`, `io::ReaderAt`, `io::ByteReader`, `io::ByteScanner`,
// `io::RuneReader`, `io::RuneScanner`, `io::Seeker`, and `io::WriterTo` interfaces by reading
// from a string.
// The zero value for Reader operates like a Reader of an empty string.
export struct Reader {
    s: string,
    i: int64,
    prev_rune: integer,
}

// Reader.len returns the number of bytes of the unread portion of the
// string.
export function (r: &Reader).len() -> integer {
    if r.i >= r.s.length() as int64 {
        return 0
    }
    return ((r.s.length() as int64) - r.i) as integer
}

// Reader.size returns the original length of the underlying string.
// Size is the number of bytes available for reading via `Reader.read_at`.
// The returned value is always the same and is not affected by calls
// to any other method.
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
        return (0, errors::new("strings.Reader.ReadAt: negative offset"))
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

// Reader.unread_byte implements the `io::ByteScanner` interface.
export function (mutable r: &Reader).unread_byte() -> Error {
    if r.i <= 0 {
        return errors::new("strings.Reader.UnreadByte: at beginning of string")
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
    (ch, size) = utf8::decode_rune_in_string(r.s[r.i..])
    r.i += size as int64
    return (ch, size, err)
}

// Reader.unread_rune implements the `io::RuneScanner` interface.
export function (mutable r: &Reader).unread_rune() -> Error {
    if r.i <= 0 {
        return errors::new("strings.Reader.UnreadRune: at beginning of string")
    }
    if r.prev_rune < 0 {
        return errors::new("strings.Reader.UnreadRune: previous operation was not ReadRune")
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
            return (0, errors::new("strings.Reader.Seek: invalid whence"))
        }
    }
    if abs < 0 {
        return (0, errors::new("strings.Reader.Seek: negative position"))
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
    let s = r.s[r.i..]
    let mutable m: integer = 0
    (m, err) = io::write_string(w, s)
    if m > s.length() {
        panic("strings.Reader.WriteTo: invalid WriteString count")
    }
    r.i += m as int64
    n = m as int64
    if m != s.length() and err == nil {
        err = io::err_short_write
    }
    return (n, err)
}

// Reader.reset resets the `Reader` to be reading from s.
export function (mutable r: &Reader).reset(s: string) {
    *r = Reader { s: s, i: 0, prev_rune: -1 }
}

// new_reader returns a new `Reader` reading from s.
// It is similar to [bytes.NewBufferString] but more efficient and non-writable.
export function new_reader(s: string) -> &Reader {
    return &Reader { s: s, i: 0, prev_rune: -1 }
}
