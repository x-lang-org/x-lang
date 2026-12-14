// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The wire protocol for HTTP's "chunked" Transfer-Encoding.
// Package internal contains HTTP internals shared by net/http and
// net/http/httputil.

// Translated from go1.27.5 src/net/http/internal/chunked.go
module internal

import bufio
import bytes
import errors
import fmt
import io

const MAX_LINE_LENGTH = 4096

export let err_line_too_long = errors::new("header line too long")

// new_chunked_reader returns a new chunkedReader that translates the data read from r
// out of HTTP "chunked" format before returning it.
// The chunkedReader returns `io::eof` when the final 0-length chunk is read.
// NewChunkedReader is not needed by normal applications. The http package
// automatically decodes chunking when reading response bodies.
export function new_chunked_reader(r: io::Reader) -> io::Reader {
    let (mutable br, ok) = try_as<&bufio::Reader>(r)
    if not ok {
        br = bufio::new_reader(r)
    }
    return &ChunkedReader { r: br }
}

struct ChunkedReader {
    r: &bufio::Reader,
    n: uint64,
    err: Error,
    buf: [byte; 2],
    check_end: boolean,
    excess: int64,
}

function (mutable cr: &ChunkedReader).begin_chunk() {
    let mutable line: [byte] = nil
    (line, cr.err) = read_chunk_line(cr.r)
    if cr.err != nil {
        return
    }
    cr.excess += (line.length() as int64) + 2
    line = trim_trailing_whitespace(line)
    (line, cr.err) = remove_chunk_extension(line)
    if cr.err != nil {
        return
    }
    (cr.n, cr.err) = parse_hex_uint(line)
    if cr.err != nil {
        return
    }
    cr.excess -= 16 + 2 * (cr.n as int64)
    cr.excess = max(cr.excess, 0)
    if cr.excess > 16 * 1024 {
        cr.err = errors::new("chunked encoding contains too much non-data")
    }
    if cr.n == 0 {
        cr.err = io::eof
    }
}

function (mutable cr: &ChunkedReader).chunk_header_available() -> boolean {
    let n = cr.r.buffered()
    if n > 0 {
        let (peek, _) = cr.r.peek(n)
        return bytes::index_byte(peek, '\n') >= 0
    }
    return false
}

export function (mutable cr: &ChunkedReader).read(mutable b: [uint8]) -> (integer, Error) {
    let mutable n: integer = 0
    while cr.err == nil {
        if cr.check_end {
            if n > 0 and cr.r.buffered() < 2 {
                break
            }
            {
                (_, cr.err) = io::read_full(cr.r, cr.buf[..<2])
                if cr.err == nil {
                    if cr.buf[..] as string != "\r\n" {
                        cr.err = errors::new("malformed chunked encoding")
                        break
                    }
                } else {
                    if cr.err == io::eof {
                        cr.err = io::err_unexpected_eof
                    }
                    break
                }
            }
            cr.check_end = false
        }
        if cr.n == 0 {
            if n > 0 and not cr.chunk_header_available() {
                break
            }
            cr.begin_chunk()
            continue
        }
        if b.length() == 0 {
            break
        }
        let mutable rbuf = b
        if rbuf.length() as uint64 > cr.n {
            rbuf = rbuf[..<cr.n]
        }
        let mutable n0: integer = 0
        (n0, cr.err) = cr.r.read(rbuf)
        n += n0
        b = b[n0..]
        cr.n -= n0 as uint64
        if cr.n == 0 and cr.err == nil {
            cr.check_end = true
        } else if cr.err == io::eof {
            cr.err = io::err_unexpected_eof
        }
    }
    return (n, cr.err)
}

// Read a line of bytes (up to \n) from b.
// Give up if the line exceeds maxLineLength.
// The returned bytes are owned by the bufio.Reader
// so they are only valid until the next bufio read.
function read_chunk_line(mutable b: &bufio::Reader) -> ([byte], Error) {
    let (mutable p, mutable err) = b.read_slice('\n')
    if err != nil {
        if err == io::eof {
            err = io::err_unexpected_eof
        } else if err == bufio::err_buffer_full {
            err = err_line_too_long
        }
        return (nil, err)
    }
    {
        let idx = bytes::index_byte(p, '\r')
        if idx == -1 {
            return (nil, errors::new("chunked line ends with bare LF"))
        } else if idx != p.length() - 2 {
            return (nil, errors::new("invalid CR in chunked line"))
        }
    }
    p = p[..<p.length() - 2]
    if p.length() >= MAX_LINE_LENGTH {
        return (nil, err_line_too_long)
    }
    return (p, nil)
}

function trim_trailing_whitespace(mutable b: [byte]) -> [byte] {
    while b.length() > 0 and is_ows(b[b.length() - 1]) {
        b = b[..<b.length() - 1]
    }
    return b
}

function is_ows(b: byte) -> boolean {
    return b == ' ' or b == '\t'
}

let semi = ";" as [byte]

// remove_chunk_extension removes any chunk-extension from p.
// For example,
// "0" => "0"
// "0;token" => "0"
// "0;token=val" => "0"
// `0;token="quoted string"` => "0"
function remove_chunk_extension(mutable p: [byte]) -> ([byte], Error) {
    (p, _, _) = bytes::cut(p, semi)
    return (p, nil)
}

// new_chunked_writer returns a new chunkedWriter that translates writes into HTTP
// "chunked" format before writing them to w. Closing the returned chunkedWriter
// sends the final 0-length chunk that marks the end of the stream but does
// not send the final CRLF that appears after trailers; trailers and the last
// CRLF must be written separately.
// NewChunkedWriter is not needed by normal applications. The http
// package adds chunking automatically if handlers don't set a
// Content-Length header. Using newChunkedWriter inside a handler
// would result in double chunking or chunking with a Content-Length
// length, both of which are wrong.
export function new_chunked_writer(w: io::Writer) -> io::WriteCloser {
    return &ChunkedWriter { wire: w }
}

// Writing to chunkedWriter translates to writing in HTTP chunked Transfer
// Encoding wire format to the underlying Wire chunkedWriter.
struct ChunkedWriter {
    export wire: io::Writer,
}

// ChunkedWriter.write the contents of data as one chunk to Wire.
// NOTE: Note that the corresponding chunk-writing procedure in Conn.Write has
// a bug since it does not check for success of `io::write_string`
export function (cw: &ChunkedWriter).write(data: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if data.length() == 0 {
        return (0, nil)
    }
    {
        (_, err) = fmt::fprintf(cw.wire, "%x\r\n", data.length())
        if err != nil {
            return (0, err)
        }
    }
    {
        (n, err) = cw.wire.write(data)
        if err != nil {
            return (n, err)
        }
    }
    if n != data.length() {
        err = io::err_short_write
        return (n, err)
    }
    {
        (_, err) = io::write_string(cw.wire, "\r\n")
        if err != nil {
            return (n, err)
        }
    }
    {
        let (mutable bw, ok) = try_as<&FlushAfterChunkWriter>(cw.wire)
        if ok {
            err = bw.writer.flush()
        }
    }
    return (n, err)
}

export function (cw: &ChunkedWriter).close() -> Error {
    let (_, err) = io::write_string(cw.wire, "0\r\n")
    return err
}

// FlushAfterChunkWriter signals from the caller of `new_chunked_writer`
// that each chunk should be followed by a flush. It is used by the
// [net/http.Transport] code to keep the buffering behavior for headers and
// trailers, but flush out chunks aggressively in the middle for
// request bodies which may be generated slowly. See Issue 6574.
export struct FlushAfterChunkWriter {
    export writer: &bufio::Writer,
}

export function (self_recv: FlushAfterChunkWriter).available() -> integer {
    return self_recv.writer.available()
}

export function (self_recv: FlushAfterChunkWriter).available_buffer() -> [byte] {
    return self_recv.writer.available_buffer()
}

export function (self_recv: FlushAfterChunkWriter).buffered() -> integer {
    return self_recv.writer.buffered()
}

export function (self_recv: FlushAfterChunkWriter).flush() -> Error {
    return self_recv.writer.flush()
}

export function (self_recv: FlushAfterChunkWriter).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.writer.read_from(r)
}

export function (self_recv: FlushAfterChunkWriter).reset(w: io::Writer) {
    self_recv.writer.reset(w)
}

export function (self_recv: FlushAfterChunkWriter).size() -> integer {
    return self_recv.writer.size()
}

export function (self_recv: FlushAfterChunkWriter).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (self_recv: FlushAfterChunkWriter).write_byte(c: byte) -> Error {
    return self_recv.writer.write_byte(c)
}

export function (self_recv: FlushAfterChunkWriter).write_rune(r: int32) -> (integer, Error) {
    return self_recv.writer.write_rune(r)
}

export function (self_recv: FlushAfterChunkWriter).write_string(s: string) -> (integer, Error) {
    return self_recv.writer.write_string(s)
}

function parse_hex_uint(v: [byte]) -> (uint64, Error) {
    let mutable n: uint64 = 0
    let err: Error = nil
    if v.length() == 0 {
        return (0, errors::new("empty hex number for chunk length"))
    }
    for (i, b) in v {
        when {
            '0' <= b and b <= '9' => {
                b = b - '0'
            }
            'a' <= b and b <= 'f' => {
                b = b - 'a' + 10
            }
            'A' <= b and b <= 'F' => {
                b = b - 'A' + 10
            }
            _ => {
                return (0, errors::new("invalid byte in chunk length"))
            }
        }
        if i == 16 {
            return (0, errors::new("http chunk length too large"))
        }
        n <<= 4
        n |= b as uint64
    }
    return (n, err)
}
