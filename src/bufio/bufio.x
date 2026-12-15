// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bufio implements buffered I/O. It wraps an io.Reader or io.Writer
// object, creating another object (Reader or Writer) that also implements
// the interface but provides buffering and some help for textual I/O.

// X 0.0.1 — src/bufio/bufio.x
module bufio

import bytes
import errors
import io
import strings
import unicode.utf8

const DEFAULT_BUF_SIZE_inner = 4096

export let err_invalid_unread_byte = errors::new("bufio: invalid use of UnreadByte")

export let err_invalid_unread_rune = errors::new("bufio: invalid use of UnreadRune")

export let err_buffer_full = errors::new("bufio: buffer full")

export let err_negative_count = errors::new("bufio: negative count")

// Reader implements buffering for an io.Reader object.
// A new Reader is created by calling `new_reader` or `new_reader_size`;
// alternatively the zero value of a Reader may be used after calling `Reader.reset`
// on it.
export struct Reader {
    buf: [byte],
    rd: io::Reader,
    r: integer,
    w: integer,
    err: Error,
    last_byte: integer,
    last_rune_size: integer,
}

const MIN_READ_BUFFER_SIZE = 16

const MAX_CONSECUTIVE_EMPTY_READS = 100

// new_reader_size returns a new `Reader` whose buffer has at least the specified
// size. If the argument io.Reader is already a `Reader` with large enough
// size, it returns the underlying `Reader`.
export function new_reader_size(rd: io::Reader, size: integer) -> &Reader {
    let (b, ok) = try_as<&Reader>(rd)
    if ok and b.buf.length() >= size {
        return b
    }
    let mutable r = &Reader {}
    r.reset_inner(([byte])::with_length(max(size, MIN_READ_BUFFER_SIZE)), rd)
    return r
}

// new_reader returns a new `Reader` whose buffer has the default size.
export function new_reader(rd: io::Reader) -> &Reader {
    return new_reader_size(rd, DEFAULT_BUF_SIZE_inner)
}

// Reader.size returns the size of the underlying buffer in bytes.
export function (b: &Reader).size() -> integer {
    return b.buf.length()
}

// Reader.reset discards any buffered data, resets all state, and switches
// the buffered reader to read from r.
// Calling Reset on the zero value of `Reader` initializes the internal buffer
// to the default size.
// Calling b.Reset(b) (that is, resetting a `Reader` to itself) does nothing.
export function (mutable b: &Reader).reset(r: io::Reader) {
    if b == r {
        return
    }
    if b.buf == nil {
        b.buf = ([byte])::with_length(DEFAULT_BUF_SIZE_inner)
    }
    b.reset_inner(b.buf, r)
}

function (mutable b: &Reader).reset_inner(buf: [byte], r: io::Reader) {
    *b = Reader { buf: buf, rd: r, last_byte: -1, last_rune_size: -1 }
}

let err_negative_read = errors::new("bufio: reader returned negative count from Read")

// Reader.fill reads a new chunk into the buffer.
function (mutable b: &Reader).fill() {
    if b.r > 0 {
        b.buf.copy_from(b.buf[b.r..<b.w])
        b.w -= b.r
        b.r = 0
    }
    if b.w >= b.buf.length() {
        panic("bufio: tried to fill full buffer")
    }
    {
        let mutable i = MAX_CONSECUTIVE_EMPTY_READS
        while i > 0 {
            let (n, err) = b.rd.read(b.buf[b.w..])
            if n < 0 {
                panic(err_negative_read)
            }
            b.w += n
            if err != nil {
                b.err = err
                return
            }
            if n > 0 {
                return
            }
            i -= 1
        }
    }
    b.err = io::err_no_progress
}

function (mutable b: &Reader).read_err() -> Error {
    let err = b.err
    b.err = nil
    return err
}

// Reader.peek returns the next n bytes without advancing the reader. The bytes stop
// being valid at the next read call. If necessary, Peek will read more bytes
// into the buffer in order to make n bytes available. If Peek returns fewer
// than n bytes, it also returns an error explaining why the read is short.
// The error is `err_buffer_full` if n is larger than b's buffer size.
// Calling Peek prevents a `Reader.unread_byte` or `Reader.unread_rune` call from succeeding
// until the next read operation.
export function (mutable b: &Reader).peek(mutable n: integer) -> ([byte], Error) {
    if n < 0 {
        return (nil, err_negative_count)
    }
    b.last_byte = -1
    b.last_rune_size = -1
    while b.w - b.r < n and b.w - b.r < b.buf.length() and b.err == nil {
        b.fill()
    }
    if n > b.buf.length() {
        return (b.buf[b.r..<b.w], err_buffer_full)
    }
    let mutable err: Error = nil
    {
        let avail = b.w - b.r
        if avail < n {
            n = avail
            err = b.read_err()
            if err == nil {
                err = err_buffer_full
            }
        }
    }
    return (b.buf[b.r..<b.r + n], err)
}

// Reader.discard skips the next n bytes, returning the number of bytes discarded.
// If Discard skips fewer than n bytes, it also returns an error.
// If 0 <= n <= b.Buffered(), Discard is guaranteed to succeed without
// reading from the underlying io.Reader.
export function (mutable b: &Reader).discard(n: integer) -> (integer, Error) {
    let discarded: integer = 0
    let err: Error = nil
    if n < 0 {
        return (0, err_negative_count)
    }
    if n == 0 {
        return (discarded, err)
    }
    b.last_byte = -1
    b.last_rune_size = -1
    let mutable remain = n
    loop {
        let mutable skip = b.buffered()
        if skip == 0 {
            b.fill()
            skip = b.buffered()
        }
        if skip > remain {
            skip = remain
        }
        b.r += skip
        remain -= skip
        if remain == 0 {
            return (n, nil)
        }
        if b.err != nil {
            return (n - remain, b.read_err())
        }
    }
}

// Reader.read reads data into p.
// It returns the number of bytes read into p.
// The bytes are taken from at most one Read on the underlying `Reader`,
// hence n may be less than p.length().
// To read exactly p.length() bytes, use io.ReadFull(b, p).
// If the underlying `Reader` can return a non-zero count with io.EOF,
// then this Read method can do so as well; see the `io::Reader` docs.
export function (mutable b: &Reader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    n = p.length()
    if n == 0 {
        if b.buffered() > 0 {
            return (0, nil)
        }
        return (0, b.read_err())
    }
    if b.r == b.w {
        if b.err != nil {
            return (0, b.read_err())
        }
        if p.length() >= b.buf.length() {
            (n, b.err) = b.rd.read(p)
            if n < 0 {
                panic(err_negative_read)
            }
            if n > 0 {
                b.last_byte = p[n - 1] as integer
                b.last_rune_size = -1
            }
            return (n, b.read_err())
        }
        b.r = 0
        b.w = 0
        (n, b.err) = b.rd.read(b.buf)
        if n < 0 {
            panic(err_negative_read)
        }
        if n == 0 {
            return (0, b.read_err())
        }
        b.w += n
    }
    n = p.copy_from(b.buf[b.r..<b.w])
    b.r += n
    b.last_byte = b.buf[b.r - 1] as integer
    b.last_rune_size = -1
    return (n, nil)
}

// Reader.read_byte reads and returns a single byte.
// If no byte is available, returns an error.
export function (mutable b: &Reader).read_byte() -> (byte, Error) {
    b.last_rune_size = -1
    while b.r == b.w {
        if b.err != nil {
            return (0, b.read_err())
        }
        b.fill()
    }
    let c = b.buf[b.r]
    b.r += 1
    b.last_byte = c as integer
    return (c, nil)
}

// Reader.unread_byte unreads the last byte. Only the most recently read byte can be unread.
// UnreadByte returns an error if the most recent method called on the
// `Reader` was not a read operation. Notably, `Reader.peek`, `Reader.discard`, and `Reader.write_to` are not
// considered read operations.
export function (mutable b: &Reader).unread_byte() -> Error {
    if b.last_byte < 0 or (b.r == 0 and b.w > 0) {
        return err_invalid_unread_byte
    }
    if b.r > 0 {
        b.r -= 1
    } else {
        b.w = 1
    }
    b.buf[b.r] = b.last_byte as byte
    b.last_byte = -1
    b.last_rune_size = -1
    return nil
}

// Reader.read_rune reads a single UTF-8 encoded Unicode character and returns the
// character and its size in bytes. If the encoded character is invalid, it consumes one byte
// and returns unicode.ReplacementChar (U+FFFD) with a size of 1.
export function (mutable b: &Reader).read_rune() -> (character, integer, Error) {
    let mutable r: character = '\0'
    let mutable size: integer = 0
    while b.r + utf8::UTF_MAX > b.w and not utf8::full_rune(b.buf[b.r..<b.w]) and b.err == nil and b.w - b.r < b.buf.length() {
        b.fill()
    }
    b.last_rune_size = -1
    if b.r == b.w {
        return (0, 0, b.read_err())
    }
    (r, size) = utf8::decode_rune(b.buf[b.r..<b.w])
    b.r += size
    b.last_byte = b.buf[b.r - 1] as integer
    b.last_rune_size = size
    return (r, size, nil)
}

// Reader.unread_rune unreads the last character. If the most recent method called on
// the `Reader` was not a `Reader.read_rune`, `Reader.unread_rune` returns an error. (In this
// regard it is stricter than `Reader.unread_byte`, which will unread the last byte
// from any read operation.)
export function (mutable b: &Reader).unread_rune() -> Error {
    if b.last_rune_size < 0 or b.r < b.last_rune_size {
        return err_invalid_unread_rune
    }
    b.r -= b.last_rune_size
    b.last_byte = -1
    b.last_rune_size = -1
    return nil
}

// Reader.buffered returns the number of bytes that can be read from the current buffer.
export function (b: &Reader).buffered() -> integer {
    return b.w - b.r
}

// Reader.read_slice reads until the first occurrence of delim in the input,
// returning a slice pointing at the bytes in the buffer.
// The bytes stop being valid at the next read.
// If ReadSlice encounters an error before finding a delimiter,
// it returns all the data in the buffer and the error itself (often io.EOF).
// ReadSlice fails with error `err_buffer_full` if the buffer fills without a delim.
// Because the data returned from ReadSlice will be overwritten
// by the next I/O operation, most clients should use
// `Reader.read_bytes` or ReadString instead.
// ReadSlice returns err != nil if and only if line does not end in delim.
export function (mutable b: &Reader).read_slice(delim: byte) -> ([byte], Error) {
    let mutable line: [byte] = nil
    let mutable err: Error = nil
    let mutable s = 0
    loop {
        {
            let mutable i = bytes::index_byte(b.buf[b.r + s..<b.w], delim)
            if i >= 0 {
                i += s
                line = b.buf[b.r..<b.r + i + 1]
                b.r += i + 1
                break
            }
        }
        if b.err != nil {
            line = b.buf[b.r..<b.w]
            b.r = b.w
            err = b.read_err()
            break
        }
        if b.buffered() >= b.buf.length() {
            b.r = b.w
            line = b.buf
            err = err_buffer_full
            break
        }
        s = b.w - b.r
        b.fill()
    }
    {
        let i = line.length() - 1
        if i >= 0 {
            b.last_byte = line[i] as integer
            b.last_rune_size = -1
        }
    }
    return (line, err)
}

// Reader.read_line is a low-level line-reading primitive. Most callers should use
// [Reader.ReadBytes]('\n') or [Reader.ReadString]('\n') instead or use a `Scanner`.
// ReadLine tries to return a single line, not including the end-of-line bytes.
// If the line was too long for the buffer then isPrefix is set and the
// beginning of the line is returned. The rest of the line will be returned
// from future calls. isPrefix will be false when returning the last fragment
// of the line. The returned buffer is only valid until the next call to
// ReadLine. ReadLine either returns a non-nil line or it returns an error,
// never both.
// The text returned from ReadLine does not include the line end ("\r\n" or "\n").
// No indication or error is given if the input ends without a final line end.
// Calling `Reader.unread_byte` after ReadLine will always unread the last byte read
// (possibly a character belonging to the line end) even if that byte is not
// part of the line returned by ReadLine.
export function (mutable b: &Reader).read_line() -> ([byte], boolean, Error) {
    let mutable line: [byte] = nil
    let is_prefix: boolean = false
    let mutable err: Error = nil
    (line, err) = b.read_slice('\n')
    if err == err_buffer_full {
        if line.length() > 0 and line[line.length() - 1] == '\r' {
            if b.r == 0 {
                panic("bufio: tried to rewind past start of buffer")
            }
            b.r -= 1
            line = line[..<line.length() - 1]
        }
        return (line, true, nil)
    }
    if line.length() == 0 {
        if err != nil {
            line = nil
        }
        return (line, is_prefix, err)
    }
    err = nil
    if line[line.length() - 1] == '\n' {
        let mutable drop = 1
        if line.length() > 1 and line[line.length() - 2] == '\r' {
            drop = 2
        }
        line = line[..<line.length() - drop]
    }
    return (line, is_prefix, err)
}

// Reader.collect_fragments reads until the first occurrence of delim in the input. It
// returns (slice of full buffers, remaining bytes before delim, total number
// of bytes in the combined first two elements, error).
// The complete result is equal to
// `bytes.Join(append(fullBuffers, finalFragment), nil)`, which has a
// length of `totalLen`. The result is structured in this way to allow callers
// to minimize allocations and copies.
function (mutable b: &Reader).collect_fragments(delim: byte) -> ([[byte]], [byte], integer, Error) {
    let mutable full_buffers: [[byte]] = nil
    let mutable total_len: integer = 0
    let mutable err: Error = nil
    let mutable frag: [byte] = nil
    loop {
        let mutable e: Error = nil
        (frag, e) = b.read_slice(delim)
        if e == nil {
            break
        }
        if e != err_buffer_full {
            err = e
            break
        }
        let buf = bytes::clone(frag)
        full_buffers = full_buffers.appending(buf)
        total_len += buf.length()
    }
    total_len += frag.length()
    return (full_buffers, frag, total_len, err)
}

// Reader.read_bytes reads until the first occurrence of delim in the input,
// returning a slice containing the data up to and including the delimiter.
// If ReadBytes encounters an error before finding a delimiter,
// it returns the data read before the error and the error itself (often io.EOF).
// ReadBytes returns err != nil if and only if the returned data does not end in
// delim.
// For simple uses, a Scanner may be more convenient.
export function (mutable b: &Reader).read_bytes(delim: byte) -> ([byte], Error) {
    let (full, frag, mutable n, err) = b.collect_fragments(delim)
    let buf = ([byte])::with_length(n)
    n = 0
    for i in 0..<full.length() {
        n += buf[n..].copy_from(full[i])
    }
    buf[n..].copy_from(frag)
    return (buf, err)
}

// Reader.read_string reads until the first occurrence of delim in the input,
// returning a string containing the data up to and including the delimiter.
// If ReadString encounters an error before finding a delimiter,
// it returns the data read before the error and the error itself (often io.EOF).
// ReadString returns err != nil if and only if the returned data does not end in
// delim.
// For simple uses, a Scanner may be more convenient.
export function (mutable b: &Reader).read_string(delim: byte) -> (string, Error) {
    let (full, frag, n, err) = b.collect_fragments(delim)
    let mutable buf = strings::Builder {}
    buf.grow(n)
    for fb in full {
        buf.write(fb)
    }
    buf.write(frag)
    return (buf.string(), err)
}

// Reader.write_to implements io.WriterTo.
// This may make multiple calls to the `Reader.read` method of the underlying `Reader`.
// If the underlying reader supports the `Reader.write_to` method,
// this calls the underlying `Reader.write_to` without buffering.
export function (mutable b: &Reader).write_to(w: io::Writer) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    b.last_byte = -1
    b.last_rune_size = -1
    if b.r < b.w {
        (n, err) = b.write_buf(w)
        if err != nil {
            return (n, err)
        }
    }
    {
        let (r, ok) = try_as<io::WriterTo>(b.rd)
        if ok {
            let (m, err) = r.write_to(w)
            n += m
            return (n, err)
        }
    }
    {
        let (w, ok) = try_as<io::ReaderFrom>(w)
        if ok {
            let (m, err) = w.read_from(b.rd)
            n += m
            return (n, err)
        }
    }
    if b.w - b.r < b.buf.length() {
        b.fill()
    }
    while b.r < b.w {
        let (m, err) = b.write_buf(w)
        n += m
        if err != nil {
            return (n, err)
        }
        b.fill()
    }
    if b.err == io::eof {
        b.err = nil
    }
    return (n, b.read_err())
}

let err_negative_write = errors::new("bufio: writer returned negative count from Write")

// Reader.write_buf writes the `Reader`'s buffer to the writer.
function (mutable b: &Reader).write_buf(w: io::Writer) -> (int64, Error) {
    let (n, err) = w.write(b.buf[b.r..<b.w])
    if n < 0 {
        panic(err_negative_write)
    }
    b.r += n
    return (n as int64, err)
}

// Writer implements buffering for an `io::Writer` object.
// If an error occurs writing to a `Writer`, no more data will be
// accepted and all subsequent writes, and `Writer.flush`, will return the error.
// After all data has been written, the client should call the
// `Writer.flush` method to guarantee all data has been forwarded to
// the underlying `io::Writer`.
export struct Writer {
    err: Error,
    buf: [byte],
    n: integer,
    wr: io::Writer,
}

// new_writer_size returns a new `Writer` whose buffer has at least the specified
// size. If the argument io.Writer is already a `Writer` with large enough
// size, it returns the underlying `Writer`.
export function new_writer_size(w: io::Writer, mutable size: integer) -> &Writer {
    let (b, ok) = try_as<&Writer>(w)
    if ok and b.buf.length() >= size {
        return b
    }
    if size <= 0 {
        size = DEFAULT_BUF_SIZE_inner
    }
    return &Writer { buf: ([byte])::with_length(size), wr: w }
}

// new_writer returns a new `Writer` whose buffer has the default size.
// If the argument io.Writer is already a `Writer` with large enough buffer size,
// it returns the underlying `Writer`.
export function new_writer(w: io::Writer) -> &Writer {
    return new_writer_size(w, DEFAULT_BUF_SIZE_inner)
}

// Writer.size returns the size of the underlying buffer in bytes.
export function (b: &Writer).size() -> integer {
    return b.buf.length()
}

// Writer.reset discards any unflushed buffered data, clears any error, and
// resets b to write its output to w.
// Calling Reset on the zero value of `Writer` initializes the internal buffer
// to the default size.
// Calling w.Reset(w) (that is, resetting a `Writer` to itself) does nothing.
export function (mutable b: &Writer).reset(w: io::Writer) {
    if b == w {
        return
    }
    if b.buf == nil {
        b.buf = ([byte])::with_length(DEFAULT_BUF_SIZE_inner)
    }
    b.err = nil
    b.n = 0
    b.wr = w
}

// Writer.flush writes any buffered data to the underlying `io::Writer`.
export function (mutable b: &Writer).flush() -> Error {
    if b.err != nil {
        return b.err
    }
    if b.n == 0 {
        return nil
    }
    let (n, mutable err) = b.wr.write(b.buf[0..<b.n])
    if n < b.n and err == nil {
        err = io::err_short_write
    }
    if err != nil {
        if n > 0 and n < b.n {
            b.buf[0..<b.n - n].copy_from(b.buf[n..<b.n])
        }
        b.n -= n
        b.err = err
        return err
    }
    b.n = 0
    return nil
}

// Writer.available returns how many bytes are unused in the buffer.
export function (b: &Writer).available() -> integer {
    return b.buf.length() - b.n
}

// Writer.available_buffer returns an empty buffer with b.Available() capacity.
// This buffer is intended to be appended to and
// passed to an immediately succeeding `Writer.write` call.
// The buffer is only valid until the next write operation on b.
export function (b: &Writer).available_buffer() -> [byte] {
    return b.buf[b.n..][..<0]
}

// Writer.buffered returns the number of bytes that have been written into the current buffer.
export function (b: &Writer).buffered() -> integer {
    return b.n
}

// Writer.write writes the contents of p into the buffer.
// It returns the number of bytes written.
// If nn < p.length(), it also returns an error explaining
// why the write is short.
export function (mutable b: &Writer).write(mutable p: [byte]) -> (integer, Error) {
    let mutable nn: integer = 0
    while p.length() > b.available() and b.err == nil {
        let mutable n: integer = 0
        if b.buffered() == 0 {
            (n, b.err) = b.wr.write(p)
        } else {
            n = b.buf[b.n..].copy_from(p)
            b.n += n
            b.flush()
        }
        nn += n
        p = p[n..]
    }
    if b.err != nil {
        return (nn, b.err)
    }
    let n = b.buf[b.n..].copy_from(p)
    b.n += n
    nn += n
    return (nn, nil)
}

// Writer.write_byte writes a single byte.
export function (mutable b: &Writer).write_byte(c: byte) -> Error {
    if b.err != nil {
        return b.err
    }
    if b.available() <= 0 and b.flush() != nil {
        return b.err
    }
    b.buf[b.n] = c
    b.n += 1
    return nil
}

// Writer.write_rune writes a single Unicode code point, returning
// the number of bytes written and any error.
export function (mutable b: &Writer).write_rune(r: character) -> (integer, Error) {
    let mutable size: integer = 0
    let mutable err: Error = nil
    if r as uint32 < utf8::RUNE_SELF {
        err = b.write_byte(r as byte)
        if err != nil {
            return (0, err)
        }
        return (1, nil)
    }
    if b.err != nil {
        return (0, b.err)
    }
    let mutable n = b.available()
    if n < utf8::UTF_MAX {
        {
            b.flush()
            if b.err != nil {
                return (0, b.err)
            }
        }
        n = b.available()
        if n < utf8::UTF_MAX {
            return b.write_string(r as string)
        }
    }
    size = utf8::encode_rune(b.buf[b.n..], r)
    b.n += size
    return (size, nil)
}

// Writer.write_string writes a string.
// It returns the number of bytes written.
// If the count is less than s.length(), it also returns an error explaining
// why the write is short.
export function (mutable b: &Writer).write_string(mutable s: string) -> (integer, Error) {
    let mutable sw: io::StringWriter = nil
    let mutable try_string_writer = true
    let mutable nn = 0
    while s.length() > b.available() and b.err == nil {
        let mutable n: integer = 0
        if b.buffered() == 0 and sw == nil and try_string_writer {
            (sw, try_string_writer) = try_as<io::StringWriter>(b.wr)
        }
        if b.buffered() == 0 and try_string_writer {
            (n, b.err) = sw.write_string(s)
        } else {
            n = b.buf[b.n..].copy_from(s)
            b.n += n
            b.flush()
        }
        nn += n
        s = s[n..]
    }
    if b.err != nil {
        return (nn, b.err)
    }
    let n = b.buf[b.n..].copy_from(s)
    b.n += n
    nn += n
    return (nn, nil)
}

// Writer.read_from implements `io::ReaderFrom`. If the underlying writer
// supports the ReadFrom method, this calls the underlying ReadFrom.
// If there is buffered data and an underlying ReadFrom, this fills
// the buffer and writes it before calling ReadFrom.
export function (mutable b: &Writer).read_from(r: io::Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    if b.err != nil {
        return (0, b.err)
    }
    let (reader_from, reader_from_ok) = try_as<io::ReaderFrom>(b.wr)
    let mutable m: integer = 0
    loop {
        if b.available() == 0 {
            {
                let err1 = b.flush()
                if err1 != nil {
                    return (n, err1)
                }
            }
        }
        if reader_from_ok and b.buffered() == 0 {
            let (nn, err) = reader_from.read_from(r)
            b.err = err
            n += nn
            return (n, err)
        }
        let mutable nr = 0
        while nr < MAX_CONSECUTIVE_EMPTY_READS {
            (m, err) = r.read(b.buf[b.n..])
            if m != 0 or err != nil {
                break
            }
            nr += 1
        }
        if nr == MAX_CONSECUTIVE_EMPTY_READS {
            return (n, io::err_no_progress)
        }
        b.n += m
        n += m as int64
        if err != nil {
            break
        }
    }
    if err == io::eof {
        if b.available() == 0 {
            err = b.flush()
        } else {
            err = nil
        }
    }
    return (n, err)
}

// ReadWriter stores pointers to a `Reader` and a `Writer`.
// It implements `io::ReadWriter`.
export struct ReadWriter {
    export reader: &Reader,
    export writer: &Writer,
}

export function (self_recv: ReadWriter).available() -> integer {
    return self_recv.writer.available()
}

export function (self_recv: ReadWriter).available_buffer() -> [byte] {
    return self_recv.writer.available_buffer()
}

export function (self_recv: ReadWriter).discard(n: integer) -> (integer, Error) {
    return self_recv.reader.discard(n)
}

export function (self_recv: ReadWriter).flush() -> Error {
    return self_recv.writer.flush()
}

export function (self_recv: ReadWriter).peek(n: integer) -> ([byte], Error) {
    return self_recv.reader.peek(n)
}

export function (self_recv: ReadWriter).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: ReadWriter).read_byte() -> (byte, Error) {
    return self_recv.reader.read_byte()
}

export function (self_recv: ReadWriter).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.reader.read_bytes(delim)
}

export function (self_recv: ReadWriter).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.writer.read_from(r)
}

export function (self_recv: ReadWriter).read_line() -> ([byte], boolean, Error) {
    return self_recv.reader.read_line()
}

export function (self_recv: ReadWriter).read_rune() -> (int32, integer, Error) {
    return self_recv.reader.read_rune()
}

export function (self_recv: ReadWriter).read_slice(delim: byte) -> ([byte], Error) {
    return self_recv.reader.read_slice(delim)
}

export function (self_recv: ReadWriter).read_string(delim: byte) -> (string, Error) {
    return self_recv.reader.read_string(delim)
}

export function (self_recv: ReadWriter).unread_byte() -> Error {
    return self_recv.reader.unread_byte()
}

export function (self_recv: ReadWriter).unread_rune() -> Error {
    return self_recv.reader.unread_rune()
}

export function (self_recv: ReadWriter).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (self_recv: ReadWriter).write_byte(c: byte) -> Error {
    return self_recv.writer.write_byte(c)
}

export function (self_recv: ReadWriter).write_rune(r: int32) -> (integer, Error) {
    return self_recv.writer.write_rune(r)
}

export function (self_recv: ReadWriter).write_string(s: string) -> (integer, Error) {
    return self_recv.writer.write_string(s)
}

export function (self_recv: ReadWriter).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.reader.write_to(w)
}

function (self_recv: ReadWriter).collect_fragments(delim: byte) -> ([[byte]], [byte], integer, Error) {
    return self_recv.reader.collect_fragments(delim)
}

function (self_recv: ReadWriter).fill() {
    self_recv.reader.fill()
}

function (self_recv: ReadWriter).read_err() -> Error {
    return self_recv.reader.read_err()
}

function (self_recv: ReadWriter).reset_inner(buf: [byte], r: io::Reader) {
    self_recv.reader.reset_inner(buf, r)
}

function (self_recv: ReadWriter).write_buf(w: io::Writer) -> (int64, Error) {
    return self_recv.reader.write_buf(w)
}

// new_read_writer allocates a new `ReadWriter` that dispatches to r and w.
export function new_read_writer(r: &Reader, w: &Writer) -> &ReadWriter {
    return &ReadWriter { reader: r, writer: w }
}
