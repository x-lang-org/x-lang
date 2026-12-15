// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package io provides basic interfaces to I/O primitives.
// Its primary job is to wrap existing implementations of such primitives,
// such as those in package os, into shared public interfaces that
// abstract the functionality, plus some other related primitives.
//
// Because these interfaces and primitives wrap lower-level operations with
// various implementations, unless otherwise informed clients should not
// assume they are safe for parallel execution.

// X 0.0.1 — src/io/io.x
module io

import errors
import sync

export const SEEK_START = 0

export const SEEK_CURRENT = 1

export const SEEK_END = 2

// err_short_write means that a write accepted fewer bytes than requested
// but failed to return an explicit error.
export let err_short_write = errors::new("short write")

// err_invalid_write_inner means that a write returned an impossible count.
let err_invalid_write_inner = errors::new("invalid write result")

// err_short_buffer means that a read required a longer buffer than was provided.
export let err_short_buffer = errors::new("short buffer")

// eof is the error returned by Read when no more input is available.
// (Read must return EOF itself, not an error wrapping EOF,
// because callers will test for EOF using ==.)
// Functions should return EOF only to signal a graceful end of input.
// If the EOF occurs unexpectedly in a structured data stream,
// the appropriate error is either `err_unexpected_eof` or some other error
// giving more detail.
export let eof = errors::new("EOF")

// err_unexpected_eof means that EOF was encountered in the
// middle of reading a fixed-size block or data structure.
export let err_unexpected_eof = errors::new("unexpected EOF")

// err_no_progress is returned by some clients of a `Reader` when
// many calls to Read have failed to return any data or error,
// usually the sign of a broken `Reader` implementation.
export let err_no_progress = errors::new("multiple Read calls return no data or error")

// Reader is the interface that wraps the basic Read method.
// Read reads up to p.length() bytes into p. It returns the number of bytes
// read (0 <= n <= p.length()) and any error encountered. Even if Read
// returns n < p.length(), it may use all of p as scratch space during the call.
// If some data is available but not p.length() bytes, Read conventionally
// returns what is available instead of waiting for more.
// When Read encounters an error or end-of-file condition after
// successfully reading n > 0 bytes, it returns the number of
// bytes read. It may return the (non-nil) error from the same call
// or return the error (and n == 0) from a subsequent call.
// An instance of this general case is that a Reader returning
// a non-zero number of bytes at the end of the input stream may
// return either err == EOF or err == nil. The next Read should
// return 0, EOF.
// Callers should always process the n > 0 bytes returned before
// considering the error err. Doing so correctly handles I/O errors
// that happen after reading some bytes and also both of the
// allowed EOF behaviors.
// If p.length() == 0, Read should always return n == 0. It may return a
// non-nil error if some error condition is known, such as EOF.
// Implementations of Read are discouraged from returning a
// zero byte count with a nil error, except when p.length() == 0.
// Callers should treat a return of 0 and nil as indicating that
// nothing happened; in particular it does not indicate EOF.
// Implementations must not retain p.
export interface Reader {
    function read(p: [byte]) -> (integer, Error)
}

// Writer is the interface that wraps the basic Write method.
// Write writes p.length() bytes from p to the underlying data stream.
// It returns the number of bytes written from p (0 <= n <= p.length())
// and any error encountered that caused the write to stop early.
// Write must return a non-nil error if it returns n < p.length().
// Write must not modify the slice data, even temporarily.
// Implementations must not retain p.
export interface Writer {
    function write(p: [byte]) -> (integer, Error)
}

// Closer is the interface that wraps the basic Close method.
// The behavior of Close after the first call is undefined.
// Specific implementations may document their own behavior.
export interface Closer {
    function close() -> Error
}

// Seeker is the interface that wraps the basic Seek method.
// Seek sets the offset for the next Read or Write to offset,
// interpreted according to whence:
// `SEEK_START` means relative to the start of the file,
// `SEEK_CURRENT` means relative to the current offset, and
// `SEEK_END` means relative to the end
// (for example, offset = -2 specifies the penultimate byte of the file).
// Seek returns the new offset relative to the start of the
// file or an error, if any.
// Seeking to an offset before the start of the file is an error.
// Seeking to any positive offset may be allowed, but if the new offset exceeds
// the size of the underlying object the behavior of subsequent I/O operations
// is implementation-dependent.
export interface Seeker {
    function seek(offset: int64, whence: integer) -> (int64, Error)
}

// ReadWriter is the interface that groups the basic Read and Write methods.
export interface ReadWriter extends Reader, Writer {}

// ReadCloser is the interface that groups the basic Read and Close methods.
export interface ReadCloser extends Reader, Closer {}

// WriteCloser is the interface that groups the basic Write and Close methods.
export interface WriteCloser extends Writer, Closer {}

// ReadWriteCloser is the interface that groups the basic Read, Write and Close methods.
export interface ReadWriteCloser extends Reader, Writer, Closer {}

// ReadSeeker is the interface that groups the basic Read and Seek methods.
export interface ReadSeeker extends Reader, Seeker {}

// ReadSeekCloser is the interface that groups the basic Read, Seek and Close
// methods.
export interface ReadSeekCloser extends Reader, Seeker, Closer {}

// WriteSeeker is the interface that groups the basic Write and Seek methods.
export interface WriteSeeker extends Writer, Seeker {}

// ReadWriteSeeker is the interface that groups the basic Read, Write and Seek methods.
export interface ReadWriteSeeker extends Reader, Writer, Seeker {}

// ReaderFrom is the interface that wraps the ReadFrom method.
// ReadFrom reads data from r until EOF or error.
// The return value n is the number of bytes read.
// Any error except EOF encountered during the read is also returned.
// The `copy` function uses `ReaderFrom` if available.
export interface ReaderFrom {
    function read_from(r: Reader) -> (int64, Error)
}

// WriterTo is the interface that wraps the WriteTo method.
// WriteTo writes data to w until there's no more data to write or
// when an error occurs. The return value n is the number of bytes
// written. Any error encountered during the write is also returned.
// The Copy function uses WriterTo if available.
export interface WriterTo {
    function write_to(w: Writer) -> (int64, Error)
}

// ReaderAt is the interface that wraps the basic ReadAt method.
// ReadAt reads p.length() bytes into p starting at offset off in the
// underlying input source. It returns the number of bytes
// read (0 <= n <= p.length()) and any error encountered.
// When ReadAt returns n < p.length(), it returns a non-nil error
// explaining why more bytes were not returned. In this respect,
// ReadAt is stricter than Read.
// Even if ReadAt returns n < p.length(), it may use all of p as scratch
// space during the call. If some data is available but not p.length() bytes,
// ReadAt blocks until either all the data is available or an error occurs.
// In this respect ReadAt is different from Read.
// If the n = p.length() bytes returned by ReadAt are at the end of the
// input source, ReadAt may return either err == EOF or err == nil.
// If ReadAt is reading from an input source with a seek offset,
// ReadAt should not affect nor be affected by the underlying
// seek offset.
// Clients of ReadAt can execute parallel ReadAt calls on the
// same input source.
// Implementations must not retain p.
export interface ReaderAt {
    function read_at(p: [byte], off: int64) -> (integer, Error)
}

// WriterAt is the interface that wraps the basic WriteAt method.
// WriteAt writes p.length() bytes from p to the underlying data stream
// at offset off. It returns the number of bytes written from p (0 <= n <= p.length())
// and any error encountered that caused the write to stop early.
// WriteAt must return a non-nil error if it returns n < p.length().
// If WriteAt is writing to a destination with a seek offset,
// WriteAt should not affect nor be affected by the underlying
// seek offset.
// Clients of WriteAt can execute parallel WriteAt calls on the same
// destination if the ranges do not overlap.
// Implementations must not retain p.
export interface WriterAt {
    function write_at(p: [byte], off: int64) -> (integer, Error)
}

// ByteReader is the interface that wraps the ReadByte method.
// ReadByte reads and returns the next byte from the input or
// any error encountered. If ReadByte returns an error, no input
// byte was consumed, and the returned byte value is undefined.
// ReadByte provides an efficient interface for byte-at-time
// processing. A `Reader` that does not implement  ByteReader
// can be wrapped using bufio.NewReader to add this method.
export interface ByteReader {
    function read_byte() -> (byte, Error)
}

// ByteScanner is the interface that adds the UnreadByte method to the
// basic ReadByte method.
// UnreadByte causes the next call to ReadByte to return the last byte read.
// If the last operation was not a successful call to ReadByte, UnreadByte may
// return an error, unread the last byte read (or the byte prior to the
// last-unread byte), or (in implementations that support the `Seeker` interface)
// seek to one byte before the current offset.
export interface ByteScanner extends ByteReader {
    function unread_byte() -> Error
}

// ByteWriter is the interface that wraps the WriteByte method.
export interface ByteWriter {
    function write_byte(c: byte) -> Error
}

// RuneReader is the interface that wraps the ReadRune method.
// ReadRune reads a single encoded Unicode character
// and returns the character and its size in bytes. If no character is
// available, err will be set.
export interface RuneReader {
    function read_rune() -> (character, integer, Error)
}

// RuneScanner is the interface that adds the UnreadRune method to the
// basic ReadRune method.
// UnreadRune causes the next call to ReadRune to return the last character read.
// If the last operation was not a successful call to ReadRune, UnreadRune may
// return an error, unread the last character read (or the character prior to the
// last-unread character), or (in implementations that support the `Seeker` interface)
// seek to the start of the character before the current offset.
export interface RuneScanner extends RuneReader {
    function unread_rune() -> Error
}

// StringWriter is the interface that wraps the WriteString method.
export interface StringWriter {
    function write_string(s: string) -> (integer, Error)
}

// write_string writes the contents of the string s to w, which accepts a slice of bytes.
// If w implements `StringWriter`, `StringWriter.write_string` is invoked directly.
// Otherwise, `Writer.write` is called exactly once.
export function write_string(w: Writer, s: string) -> (integer, Error) {
    {
        let (sw, ok) = try_as<StringWriter>(w)
        if ok {
            return sw.write_string(s)
        }
    }
    return w.write(s as [byte])
}

// read_at_least reads from r into buf until it has read at least min bytes.
// It returns the number of bytes copied and an error if fewer bytes were read.
// The error is EOF only if no bytes were read.
// If an EOF happens after reading fewer than min bytes,
// ReadAtLeast returns `err_unexpected_eof`.
// If min is greater than the length of buf, ReadAtLeast returns `err_short_buffer`.
// On return, n >= min if and only if err == nil.
// If r returns an error having read at least min bytes, the error is dropped.
export function read_at_least(r: Reader, buf: [byte], min: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if buf.length() < min {
        return (0, err_short_buffer)
    }
    while n < min and err == nil {
        let mutable nn: integer = 0
        (nn, err) = r.read(buf[n..])
        n += nn
    }
    if n >= min {
        err = nil
    } else if n > 0 and err == eof {
        err = err_unexpected_eof
    }
    return (n, err)
}

// read_full reads exactly buf.length() bytes from r into buf.
// It returns the number of bytes copied and an error if fewer bytes were read.
// The error is EOF only if no bytes were read.
// If an EOF happens after reading some but not all the bytes,
// ReadFull returns `err_unexpected_eof`.
// On return, n == buf.length() if and only if err == nil.
// If r returns an error having read at least buf.length() bytes, the error is dropped.
export function read_full(r: Reader, buf: [byte]) -> (integer, Error) {
    return read_at_least(r, buf, buf.length())
}

// copy_n copies n bytes (or until an error) from src to dst.
// It returns the number of bytes copied and the earliest
// error encountered while copying.
// On return, written == n if and only if err == nil.
// If dst implements `ReaderFrom`, the copy is implemented using it.
export function copy_n(dst: Writer, src: Reader, n: int64) -> (int64, Error) {
    let mutable written: int64 = 0
    let mutable err: Error = nil
    (written, err) = copy(dst, limit_reader(src, n))
    if written == n {
        return (n, nil)
    }
    if written < n and err == nil {
        err = eof
    }
    return (written, err)
}

// copy copies from src to dst until either EOF is reached
// on src or an error occurs. It returns the number of bytes
// copied and the first error encountered while copying, if any.
// A successful Copy returns err == nil, not err == EOF.
// Because Copy is defined to read from src until EOF, it does
// not treat an EOF from Read as an error to be reported.
// If src implements `WriterTo`,
// the copy is implemented by calling src.WriteTo(dst).
// Otherwise, if dst implements `ReaderFrom`,
// the copy is implemented by calling dst.ReadFrom(src).
export function copy(dst: Writer, src: Reader) -> (int64, Error) {
    return copy_buffer_inner(dst, src, nil)
}

// copy_buffer is identical to Copy except that it stages through the
// provided buffer (if one is required) rather than allocating a
// temporary one. If buf is nil, one is allocated; otherwise if it has
// zero length, CopyBuffer panics.
// If either src implements `WriterTo` or dst implements `ReaderFrom`,
// buf will not be used to perform the copy.
export function copy_buffer(dst: Writer, src: Reader, buf: [byte]) -> (int64, Error) {
    if buf != nil and buf.length() == 0 {
        panic("empty buffer in CopyBuffer")
    }
    return copy_buffer_inner(dst, src, buf)
}

// copy_buffer_inner is the actual implementation of Copy and CopyBuffer.
// if buf is nil, one is allocated.
function copy_buffer_inner(dst: Writer, src: Reader, mutable buf: [byte]) -> (int64, Error) {
    let mutable written: int64 = 0
    let mutable err: Error = nil
    {
        let (wt, ok) = try_as<WriterTo>(src)
        if ok {
            return wt.write_to(dst)
        }
    }
    {
        let (rf, ok) = try_as<ReaderFrom>(dst)
        if ok {
            return rf.read_from(src)
        }
    }
    if buf == nil {
        let mutable size = 32 * 1024
        {
            let (l, ok) = try_as<&LimitedReader>(src)
            if ok and size as int64 > l.n {
                if l.n < 1 {
                    size = 1
                } else {
                    size = l.n as integer
                }
            }
        }
        buf = ([byte])::with_length(size)
    }
    loop {
        let (nr, er) = src.read(buf)
        if nr > 0 {
            let (mutable nw, mutable ew) = dst.write(buf[0..<nr])
            if nw < 0 or nr < nw {
                nw = 0
                if ew == nil {
                    ew = err_invalid_write_inner
                }
            }
            written += nw as int64
            if ew != nil {
                err = ew
                break
            }
            if nr != nw {
                err = err_short_write
                break
            }
        }
        if er != nil {
            if er != eof {
                err = er
            }
            break
        }
    }
    return (written, err)
}

// limit_reader returns a Reader that reads from r
// but stops with EOF after n bytes.
// The underlying implementation is a *LimitedReader.
export function limit_reader(r: Reader, n: int64) -> Reader {
    return &LimitedReader { r: r, n: n }
}

// A LimitedReader reads from R but limits the amount of
// data returned to just N bytes. Each call to Read
// updates N to reflect the new amount remaining.
// Read returns EOF when N <= 0 or when the underlying R returns EOF.
export struct LimitedReader {
    export r: Reader,
    export n: int64,
}

export function (mutable l: &LimitedReader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if l.n <= 0 {
        return (0, eof)
    }
    if p.length() as int64 > l.n {
        p = p[0..<l.n]
    }
    (n, err) = l.r.read(p)
    l.n -= n as int64
    return (n, err)
}

// new_section_reader returns a `SectionReader` that reads from r
// starting at offset off and stops with EOF after n bytes.
export function new_section_reader(r: ReaderAt, off: int64, n: int64) -> &SectionReader {
    let mutable remaining: int64 = 0
    const MAXINT64 = (1 << 63) - 1
    if off <= MAXINT64 - n {
        remaining = n + off
    } else {
        remaining = MAXINT64
    }
    return &SectionReader { r: r, base: off, off: off, limit: remaining, n: n }
}

// SectionReader implements Read, Seek, and ReadAt on a section
// of an underlying `ReaderAt`.
export struct SectionReader {
    r: ReaderAt,
    base: int64,
    off: int64,
    limit: int64,
    n: int64,
}

export function (mutable s: &SectionReader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if s.off >= s.limit {
        return (0, eof)
    }
    {
        let max = s.limit - s.off
        if p.length() as int64 > max {
            p = p[0..<max]
        }
    }
    (n, err) = s.r.read_at(p, s.off)
    s.off += n as int64
    return (n, err)
}

let err_whence_inner = errors::new("Seek: invalid whence")

let err_offset_inner = errors::new("Seek: invalid offset")

export function (mutable s: &SectionReader).seek(mutable offset: int64, whence: integer) -> (int64, Error) {
    when whence is {
        SEEK_START => {
            offset += s.base
        }
        SEEK_CURRENT => {
            offset += s.off
        }
        SEEK_END => {
            offset += s.limit
        }
        _ => {
            return (0, err_whence_inner)
        }
    }
    if offset < s.base {
        return (0, err_offset_inner)
    }
    s.off = offset
    return (offset - s.base, nil)
}

export function (mutable s: &SectionReader).read_at(mutable p: [byte], mutable off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if off < 0 or off >= s.size() {
        return (0, eof)
    }
    off += s.base
    {
        let max = s.limit - off
        if p.length() as int64 > max {
            p = p[0..<max]
            (n, err) = s.r.read_at(p, off)
            if err == nil {
                err = eof
            }
            return (n, err)
        }
    }
    return s.r.read_at(p, off)
}

// SectionReader.size returns the size of the section in bytes.
export function (s: &SectionReader).size() -> int64 {
    return s.limit - s.base
}

// SectionReader.outer returns the underlying `ReaderAt` and offsets for the section.
// The returned values are the same that were passed to `new_section_reader`
// when the `SectionReader` was created.
export function (s: &SectionReader).outer() -> (ReaderAt, int64, int64) {
    return (s.r, s.base, s.n)
}

// An OffsetWriter maps writes at offset base to offset base+off in the underlying writer.
export struct OffsetWriter {
    w: WriterAt,
    base: int64,
    off: int64,
}

// new_offset_writer returns an `OffsetWriter` that writes to w
// starting at offset off.
export function new_offset_writer(w: WriterAt, off: int64) -> &OffsetWriter {
    return &OffsetWriter { w: w, base: off, off: off }
}

export function (mutable o: &OffsetWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = o.w.write_at(p, o.off)
    o.off += n as int64
    return (n, err)
}

export function (o: &OffsetWriter).write_at(p: [byte], mutable off: int64) -> (integer, Error) {
    if off < 0 {
        return (0, err_offset_inner)
    }
    off += o.base
    return o.w.write_at(p, off)
}

export function (mutable o: &OffsetWriter).seek(mutable offset: int64, whence: integer) -> (int64, Error) {
    when whence is {
        SEEK_START => {
            offset += o.base
        }
        SEEK_CURRENT => {
            offset += o.off
        }
        _ => {
            return (0, err_whence_inner)
        }
    }
    if offset < o.base {
        return (0, err_offset_inner)
    }
    o.off = offset
    return (offset - o.base, nil)
}

// tee_reader returns a `Reader` that writes to w what it reads from r.
// All reads from r performed through it are matched with
// corresponding writes to w. There is no internal buffering -
// the write must complete before the read completes.
// Any error encountered while writing is reported as a read error.
export function tee_reader(r: Reader, w: Writer) -> Reader {
    return &TeeReader { r: r, w: w }
}

struct TeeReader {
    r: Reader,
    w: Writer,
}

export function (t: &TeeReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = t.r.read(p)
    if n > 0 {
        {
            let (n, err) = t.w.write(p[..<n])
            if err != nil {
                return (n, err)
            }
        }
    }
    return (n, err)
}

// discard is a `Writer` on which all Write calls succeed
// without doing anything.
export let discard: Writer = Discard {}

struct Discard {}

export function (Discard).write(p: [byte]) -> (integer, Error) {
    return (p.length(), nil)
}

export function (Discard).write_string(s: string) -> (integer, Error) {
    return (s.length(), nil)
}

let mutable black_hole_pool = sync::Pool { new: function() -> any {
    let mutable b = ([byte])::with_length(8192)
    return &b
} }

export function (Discard).read_from(r: Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    let bufp = assert_as<&[byte]>(black_hole_pool.get())
    let mutable read_size = 0
    loop {
        (read_size, err) = r.read(*bufp)
        n += read_size as int64
        if err != nil {
            black_hole_pool.put(bufp)
            if err == eof {
                return (n, nil)
            }
            return (n, err)
        }
    }
}

// nop_closer returns a `ReadCloser` with a no-op Close method wrapping
// the provided `Reader` r.
// If r implements `WriterTo`, the returned `ReadCloser` will implement `WriterTo`
// by forwarding calls to r.
export function nop_closer(r: Reader) -> ReadCloser {
    {
        let (_, ok) = try_as<WriterTo>(r)
        if ok {
            return NopCloserWriterTo { reader: r }
        }
    }
    return NopCloser { reader: r }
}

struct NopCloser {
    export reader: Reader,
}

export function (self_recv: NopCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (NopCloser).close() -> Error {
    return nil
}

struct NopCloserWriterTo {
    export reader: Reader,
}

export function (self_recv: NopCloserWriterTo).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (NopCloserWriterTo).close() -> Error {
    return nil
}

export function (c: NopCloserWriterTo).write_to(w: Writer) -> (int64, Error) {
    return (assert_as<WriterTo>(c.reader)).write_to(w)
}

// read_all reads from r until an error or EOF and returns the data it read.
// A successful call returns err == nil, not err == EOF. Because ReadAll is
// defined to read from src until EOF, it does not treat an EOF from Read
// as an error to be reported.
export function read_all(r: Reader) -> ([byte], Error) {
    let mutable b = ([byte])::with_capacity(512)
    let mutable next = 256
    let mutable chunks = ([[byte]])::with_capacity(4)
    let mutable final_size: integer = 0
    loop {
        let (n, mutable err) = r.read(b[b.length()..<b.capacity()])
        b = b[..<b.length() + n]
        if err != nil {
            if err == eof {
                err = nil
            }
            if chunks.length() == 0 {
                return (b, err)
            }
            final_size += b.length()
            let mutable final = (nil as [byte]).extend(([byte])::with_length(final_size))[..<0]
            for chunk in chunks {
                final = final.extend(chunk)
            }
            final = final.extend(b)
            return (final, err)
        }
        if b.capacity() - b.length() < b.capacity() / 16 {
            chunks = chunks.appending(b)
            final_size += b.length()
            b = (nil as [byte]).extend(([byte])::with_length(next))[..<0]
            next += next / 2
        }
    }
}
