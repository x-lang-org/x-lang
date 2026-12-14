// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bytes/buffer.go
module bytes

import errors
import io
import unicode.utf8

// SMALL_BUFFER_SIZE is an initial allocation minimal capacity.
const SMALL_BUFFER_SIZE = 64

// A Buffer is a variable-sized buffer of bytes with `Buffer.read` and `Buffer.write` methods.
// The zero value for Buffer is an empty buffer ready to use.
export struct Buffer {
    buf: [byte],
    off: integer,
    last_read: ReadOp,
}

// The readOp constants describe the last action performed on
// the buffer, so that UnreadRune and UnreadByte can check for
// invalid usage. opReadRuneX constants are chosen such that
// converted to int they correspond to the character size that was read.
type ReadOp = int8

const OP_READ: ReadOp = -1

const OP_INVALID: ReadOp = 0

const OP_READ_RUNE1: ReadOp = 1

const OP_READ_RUNE2: ReadOp = 2

const OP_READ_RUNE3: ReadOp = 3

const OP_READ_RUNE4: ReadOp = 4

// err_too_large is passed to panic if memory cannot be allocated to store data in a buffer.
export let err_too_large = errors::new("bytes.Buffer: too large")

let err_negative_read = errors::new("bytes.Buffer: reader returned negative count from Read")

const MAX_INT = (~(0 as uint) >> 1) as integer

// Buffer.bytes returns a slice of length b.Len() holding the unread portion of the buffer.
// The slice is valid for use only until the next buffer modification (that is,
// only until the next call to a method like `Buffer.read`, `Buffer.write`, `Buffer.reset`, or `Buffer.truncate`).
// The slice aliases the buffer content at least until the next buffer modification,
// so immediate changes to the slice will affect the result of future reads.
export function (b: &Buffer).bytes() -> [byte] {
    return b.buf[b.off..]
}

// Buffer.available_buffer returns an empty buffer with b.Available() capacity.
// This buffer is intended to be appended to and
// passed to an immediately succeeding `Buffer.write` call.
// The buffer is only valid until the next write operation on b.
export function (b: &Buffer).available_buffer() -> [byte] {
    return b.buf[b.buf.length()..]
}

// Buffer.string returns the contents of the unread portion of the buffer
// as a string. If the `Buffer` is a nil pointer, it returns "<nil>".
// To build strings more efficiently, see the [strings.Builder] type.
export function (b: &Buffer).string() -> string {
    if b == nil {
        return "<nil>"
    }
    return b.buf[b.off..] as string
}

// Buffer.peek returns the next n bytes without advancing the buffer.
// If Peek returns fewer than n bytes, it also returns `io::eof`.
// The slice is only valid until the next call to a read or write method.
// The slice aliases the buffer content at least until the next buffer modification,
// so immediate changes to the slice will affect the result of future reads.
export function (mutable b: &Buffer).peek(n: integer) -> ([byte], Error) {
    if b.len() < n {
        return (b.buf[b.off..], io::eof)
    }
    return (b.buf[b.off..<b.off + n], nil)
}

// Buffer.empty reports whether the unread portion of the buffer is empty.
function (b: &Buffer).empty() -> boolean {
    return b.buf.length() <= b.off
}

// Buffer.len returns the number of bytes of the unread portion of the buffer;
// b.Len() == len(b.Bytes()).
export function (b: &Buffer).len() -> integer {
    return b.buf.length() - b.off
}

// Buffer.cap returns the capacity of the buffer's underlying byte slice, that is, the
// total space allocated for the buffer's data.
export function (b: &Buffer).cap() -> integer {
    return b.buf.capacity()
}

// Buffer.available returns how many bytes are unused in the buffer.
export function (b: &Buffer).available() -> integer {
    return b.buf.capacity() - b.buf.length()
}

// Buffer.truncate discards all but the first n unread bytes from the buffer
// but continues to use the same allocated storage.
// It panics if n is negative or greater than the length of the buffer.
export function (mutable b: &Buffer).truncate(n: integer) {
    if n == 0 {
        b.reset()
        return
    }
    b.last_read = OP_INVALID
    if n < 0 or n > b.len() {
        panic("bytes.Buffer: truncation out of range")
    }
    b.buf = b.buf[..<b.off + n]
}

// Buffer.reset resets the buffer to be empty,
// but it retains the underlying storage for use by future writes.
// Reset is the same as [Buffer.Truncate](0).
export function (mutable b: &Buffer).reset() {
    b.buf = b.buf[..<0]
    b.off = 0
    b.last_read = OP_INVALID
}

// Buffer.try_grow_by_reslice is an inlineable version of grow for the fast-case where the
// internal buffer only needs to be resliced.
// It returns the index where bytes should be written and whether it succeeded.
function (mutable b: &Buffer).try_grow_by_reslice(n: integer) -> (integer, boolean) {
    {
        let l = b.buf.length()
        if n <= b.buf.capacity() - l {
            b.buf = b.buf[..<l + n]
            return (l, true)
        }
    }
    return (0, false)
}

// Buffer.grow_inner grows the buffer to guarantee space for n more bytes.
// It returns the index where bytes should be written.
// If the buffer can't grow it will panic with ErrTooLarge.
function (mutable b: &Buffer).grow_inner(n: integer) -> integer {
    let m = b.len()
    if m == 0 and b.off != 0 {
        b.reset()
    }
    {
        let (i, ok) = b.try_grow_by_reslice(n)
        if ok {
            return i
        }
    }
    if b.buf == nil and n <= SMALL_BUFFER_SIZE {
        b.buf = ([byte])::with_length_and_capacity(n, SMALL_BUFFER_SIZE)
        return 0
    }
    let c = b.buf.capacity()
    if n <= c / 2 - m {
        b.buf.copy_from(b.buf[b.off..])
    } else if c > MAX_INT - c - n {
        panic(err_too_large)
    } else {
        b.buf = grow_slice(b.buf[b.off..], b.off + n)
    }
    b.off = 0
    b.buf = b.buf[..<m + n]
    return m
}

// Buffer.grow grows the buffer's capacity, if necessary, to guarantee space for
// another n bytes. After Grow(n), at least n bytes can be written to the
// buffer without another allocation.
// If n is negative, Grow will panic.
// If the buffer can't grow it will panic with `err_too_large`.
export function (mutable b: &Buffer).grow(n: integer) {
    if n < 0 {
        panic("bytes.Buffer.Grow: negative count")
    }
    let m = b.grow_inner(n)
    b.buf = b.buf[..<m]
}

// Buffer.write appends the contents of p to the buffer, growing the buffer as
// needed. The return value n is the length of p; err is always nil. If the
// buffer becomes too large, Write will panic with `err_too_large`.
export function (mutable b: &Buffer).write(p: [byte]) -> (integer, Error) {
    b.last_read = OP_INVALID
    let (mutable m, ok) = b.try_grow_by_reslice(p.length())
    if not ok {
        m = b.grow_inner(p.length())
    }
    return (b.buf[m..].copy_from(p), nil)
}

// Buffer.write_string appends the contents of s to the buffer, growing the buffer as
// needed. The return value n is the length of s; err is always nil. If the
// buffer becomes too large, WriteString will panic with `err_too_large`.
export function (mutable b: &Buffer).write_string(s: string) -> (integer, Error) {
    b.last_read = OP_INVALID
    let (mutable m, ok) = b.try_grow_by_reslice(s.length())
    if not ok {
        m = b.grow_inner(s.length())
    }
    return (b.buf[m..].copy_from(s), nil)
}

// MIN_READ is the minimum slice size passed to a `Buffer.read` call by
// `Buffer.read_from`. As long as the `Buffer` has at least MinRead bytes beyond
// what is required to hold the contents of r, `Buffer.read_from` will not grow the
// underlying buffer.
export const MIN_READ = 512

// Buffer.read_from reads data from r until EOF and appends it to the buffer, growing
// the buffer as needed. The return value n is the number of bytes read. Any
// error except io.EOF encountered during the read is also returned. If the
// buffer becomes too large, ReadFrom will panic with `err_too_large`.
export function (mutable b: &Buffer).read_from(r: io::Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    b.last_read = OP_INVALID
    loop {
        let i = b.grow_inner(MIN_READ)
        b.buf = b.buf[..<i]
        let (m, e) = r.read(b.buf[i..<b.buf.capacity()])
        if m < 0 {
            panic(err_negative_read)
        }
        b.buf = b.buf[..<i + m]
        n += m as int64
        if e == io::eof {
            return (n, nil)
        }
        if e != nil {
            return (n, e)
        }
    }
}

// grow_slice grows b by n, preserving the original content of b.
// If the allocation fails, it panics with ErrTooLarge.
function grow_slice(b: [byte], n: integer) -> [byte] {
    defer function() {
        if recover() != nil {
            panic(err_too_large)
        }
    }()
    let mutable c = b.length() + n
    if c < 2 * b.capacity() {
        c = 2 * b.capacity()
    }
    let b2 = (nil as [byte]).extend(([byte])::with_length(c))
    let i = b2.copy_from(b)
    return b2[..<i]
}

// Buffer.write_to writes data to w until the buffer is drained or an error occurs.
// The return value n is the number of bytes written; it always fits into an
// int, but it is int64 to match the `io::WriterTo` interface. Any error
// encountered during the write is also returned.
export function (mutable b: &Buffer).write_to(w: io::Writer) -> (int64, Error) {
    let mutable n: int64 = 0
    b.last_read = OP_INVALID
    {
        let n_bytes = b.len()
        if n_bytes > 0 {
            let (m, e) = w.write(b.buf[b.off..])
            if m > n_bytes {
                panic("bytes.Buffer.WriteTo: invalid Write count")
            }
            b.off += m
            n = m as int64
            if e != nil {
                return (n, e)
            }
            if m != n_bytes {
                return (n, io::err_short_write)
            }
        }
    }
    b.reset()
    return (n, nil)
}

// Buffer.write_byte appends the byte c to the buffer, growing the buffer as needed.
// The returned error is always nil, but is included to match [bufio.Writer]'s
// WriteByte. If the buffer becomes too large, WriteByte will panic with
// `err_too_large`.
export function (mutable b: &Buffer).write_byte(c: byte) -> Error {
    b.last_read = OP_INVALID
    let (mutable m, ok) = b.try_grow_by_reslice(1)
    if not ok {
        m = b.grow_inner(1)
    }
    b.buf[m] = c
    return nil
}

// Buffer.write_rune appends the UTF-8 encoding of Unicode code point r to the
// buffer, returning the number of bytes written and a nil error. The nil
// error is included to match [bufio.Writer]'s WriteRune. The buffer is grown
// as needed; if it becomes too large, WriteRune will panic with `err_too_large`.
export function (mutable b: &Buffer).write_rune(r: character) -> (integer, Error) {
    if r as uint32 < utf8::RUNE_SELF {
        b.write_byte(r as byte)
        return (1, nil)
    }
    b.last_read = OP_INVALID
    let (mutable m, ok) = b.try_grow_by_reslice(utf8::UTF_MAX)
    if not ok {
        m = b.grow_inner(utf8::UTF_MAX)
    }
    b.buf = utf8::append_rune(b.buf[..<m], r)
    return (b.buf.length() - m, nil)
}

// Buffer.read reads the next p.length() bytes from the buffer or until the buffer
// is drained. The return value n is the number of bytes read. If the
// buffer has no data to return, err is `io::eof` (unless p.length() is zero);
// otherwise it is nil.
export function (mutable b: &Buffer).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    b.last_read = OP_INVALID
    if b.empty() {
        b.reset()
        if p.length() == 0 {
            return (0, nil)
        }
        return (0, io::eof)
    }
    n = p.copy_from(b.buf[b.off..])
    b.off += n
    if n > 0 {
        b.last_read = OP_READ
    }
    return (n, nil)
}

// Buffer.next returns a slice containing the next n bytes from the buffer,
// advancing the buffer as if the bytes had been returned by `Buffer.read`.
// If there are fewer than n bytes in the buffer, Next returns the entire buffer.
// The slice is only valid until the next call to a read or write method.
export function (mutable b: &Buffer).next(mutable n: integer) -> [byte] {
    b.last_read = OP_INVALID
    let m = b.len()
    if n > m {
        n = m
    }
    let data = b.buf[b.off..<b.off + n]
    b.off += n
    if n > 0 {
        b.last_read = OP_READ
    }
    return data
}

// Buffer.read_byte reads and returns the next byte from the buffer.
// If no byte is available, it returns error `io::eof`.
export function (mutable b: &Buffer).read_byte() -> (byte, Error) {
    if b.empty() {
        b.reset()
        return (0, io::eof)
    }
    let c = b.buf[b.off]
    b.off += 1
    b.last_read = OP_READ
    return (c, nil)
}

// Buffer.read_rune reads and returns the next UTF-8-encoded
// Unicode code point from the buffer.
// If no bytes are available, the error returned is io.EOF.
// If the bytes are an erroneous UTF-8 encoding, it
// consumes one byte and returns U+FFFD, 1.
export function (mutable b: &Buffer).read_rune() -> (character, integer, Error) {
    let mutable r: character = '\0'
    if b.empty() {
        b.reset()
        return (0, 0, io::eof)
    }
    let c = b.buf[b.off]
    if c < utf8::RUNE_SELF {
        b.off += 1
        b.last_read = OP_READ_RUNE1
        return (c as character, 1, nil)
    }
    let mutable n: integer = 0
    (r, n) = utf8::decode_rune(b.buf[b.off..])
    b.off += n
    b.last_read = n as ReadOp
    return (r, n, nil)
}

// Buffer.unread_rune unreads the last character returned by `Buffer.read_rune`.
// If the most recent read or write operation on the buffer was
// not a successful `Buffer.read_rune`, UnreadRune returns an error.  (In this regard
// it is stricter than `Buffer.unread_byte`, which will unread the last byte
// from any read operation.)
export function (mutable b: &Buffer).unread_rune() -> Error {
    if b.last_read <= OP_INVALID {
        return errors::new("bytes.Buffer: UnreadRune: previous operation was not a successful ReadRune")
    }
    if b.off >= b.last_read as integer {
        b.off -= b.last_read as integer
    }
    b.last_read = OP_INVALID
    return nil
}

let err_unread_byte = errors::new("bytes.Buffer: UnreadByte: previous operation was not a successful read")

// Buffer.unread_byte unreads the last byte returned by the most recent successful
// read operation that read at least one byte. If a write has happened since
// the last read, if the last read returned an error, or if the read read zero
// bytes, UnreadByte returns an error.
export function (mutable b: &Buffer).unread_byte() -> Error {
    if b.last_read == OP_INVALID {
        return err_unread_byte
    }
    b.last_read = OP_INVALID
    if b.off > 0 {
        b.off -= 1
    }
    return nil
}

// Buffer.read_bytes reads until the first occurrence of delim in the input,
// returning a slice containing the data up to and including the delimiter.
// If ReadBytes encounters an error before finding a delimiter,
// it returns the data read before the error and the error itself (often `io::eof`).
// ReadBytes returns err != nil if and only if the returned data does not end in
// delim.
export function (mutable b: &Buffer).read_bytes(delim: byte) -> ([byte], Error) {
    let mutable line: [byte] = nil
    let mutable err: Error = nil
    let mutable slice: [byte] = nil
    (slice, err) = b.read_slice(delim)
    line = line.extend(slice)
    return (line, err)
}

// Buffer.read_slice is like ReadBytes but returns a reference to internal buffer data.
function (mutable b: &Buffer).read_slice(delim: byte) -> ([byte], Error) {
    let mutable line: [byte] = nil
    let mutable err: Error = nil
    let i = index_byte(b.buf[b.off..], delim)
    let mutable end = b.off + i + 1
    if i < 0 {
        end = b.buf.length()
        err = io::eof
    }
    line = b.buf[b.off..<end]
    b.off = end
    b.last_read = OP_READ
    return (line, err)
}

// Buffer.read_string reads until the first occurrence of delim in the input,
// returning a string containing the data up to and including the delimiter.
// If ReadString encounters an error before finding a delimiter,
// it returns the data read before the error and the error itself (often `io::eof`).
// ReadString returns err != nil if and only if the returned data does not end
// in delim.
export function (mutable b: &Buffer).read_string(delim: byte) -> (string, Error) {
    let mutable err: Error = nil
    let mutable slice: [byte] = nil
    (slice, err) = b.read_slice(delim)
    return (slice as string, err)
}

// new_buffer creates and initializes a new `Buffer` using buf as its
// initial contents. The new `Buffer` takes ownership of buf, and the
// caller should not use buf after this call. NewBuffer is intended to
// prepare a `Buffer` to read existing data. It can also be used to set
// the initial size of the internal buffer for writing. To do that,
// buf should have the desired capacity but a length of zero.
// In most cases, new(`Buffer`) (or just declaring a `Buffer` variable) is
// sufficient to initialize a `Buffer`.
export function new_buffer(buf: [byte]) -> &Buffer {
    return &Buffer { buf: buf }
}

// new_buffer_string creates and initializes a new `Buffer` using string s as its
// initial contents. It is intended to prepare a buffer to read an existing
// string.
// In most cases, new(`Buffer`) (or just declaring a `Buffer` variable) is
// sufficient to initialize a `Buffer`.
export function new_buffer_string(s: string) -> &Buffer {
    return &Buffer { buf: s as [byte] }
}
