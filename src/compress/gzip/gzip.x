// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/gzip/gzip.go
module gzip

import compress.flate
import errors
import fmt
import hash.crc32
import io
import time

export const NO_COMPRESSION = flate::NO_COMPRESSION

export const BEST_SPEED = flate::BEST_SPEED

export const BEST_COMPRESSION = flate::BEST_COMPRESSION

export const DEFAULT_COMPRESSION = flate::DEFAULT_COMPRESSION

export const HUFFMAN_ONLY = flate::HUFFMAN_ONLY

// A Writer is an `io::WriteCloser`.
// Writes to a Writer are compressed and written to w.
export struct Writer {
    export header: Header,
    w: io::Writer,
    level: integer,
    wrote_header: boolean,
    closed: boolean,
    buf: [byte; 10],
    compressor: &flate::Writer,
    digest: uint32,
    size: uint32,
    err: Error,
}

// new_writer returns a new `Writer`.
// Writes to the returned writer are compressed and written to w.
// It is the caller's responsibility to call Close on the `Writer` when done.
// Writes may be buffered and not flushed until Close.
// Callers that wish to set the fields in Writer.`Header` must do so before
// the first call to Write, Flush, or Close.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function new_writer(w: io::Writer) -> &Writer {
    let (z, _) = new_writer_level(w, DEFAULT_COMPRESSION)
    return z
}

// new_writer_level is like `new_writer` but specifies the compression level instead
// of assuming `DEFAULT_COMPRESSION`.
// The compression level can be `DEFAULT_COMPRESSION`, `NO_COMPRESSION`, `HUFFMAN_ONLY`
// or any integer value between `BEST_SPEED` and `BEST_COMPRESSION` inclusive.
// The error returned will be nil if the level is valid.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function new_writer_level(w: io::Writer, level: integer) -> (&Writer, Error) {
    if level < HUFFMAN_ONLY or level > BEST_COMPRESSION {
        return (nil, fmt::errorf("gzip: invalid compression level: %d", level))
    }
    let mutable z = &Writer {}
    z.init(w, level)
    return (z, nil)
}

function (mutable z: &Writer).init(w: io::Writer, level: integer) {
    let mutable compressor = z.compressor
    if compressor != nil {
        compressor.reset(w)
    }
    *z = Writer { header: Header { os: 255 }, w: w, level: level, compressor: compressor }
}

// Writer.reset discards the `Writer` z's state and makes it equivalent to the
// result of its original state from `new_writer` or `new_writer_level`, but
// writing to w instead. This permits reusing a `Writer` rather than
// allocating a new one.
export function (mutable z: &Writer).reset(w: io::Writer) {
    z.init(w, z.level)
}

// Writer.write_bytes writes a length-prefixed byte slice to z.w.
function (z: &Writer).write_bytes(b: [byte]) -> Error {
    if b.length() > 0xffff {
        return errors::new("gzip.Write: Extra data is too large")
    }
    le.put_uint16(z.buf[..<2], b.length() as uint16)
    let (_, mutable err) = z.w.write(z.buf[..<2])
    if err != nil {
        return err
    }
    (_, err) = z.w.write(b)
    return err
}

// Writer.write_string writes a UTF-8 string s in GZIP's format to z.w.
// GZIP (RFC 1952) specifies that strings are NUL-terminated ISO 8859-1 (Latin-1).
function (mutable z: &Writer).write_string(s: string) -> Error {
    let mutable err: Error = nil
    let mutable needconv = false
    for v in s {
        if v == 0 or v > 0xff {
            return errors::new("gzip.Write: non-Latin-1 header string")
        }
        if v > 0x7f {
            needconv = true
        }
    }
    if needconv {
        let mutable b = ([byte])::with_capacity(s.length())
        for v in s {
            b = b.appending(v as byte)
        }
        (_, err) = z.w.write(b)
    } else {
        (_, err) = io::write_string(z.w, s)
    }
    if err != nil {
        return err
    }
    z.buf[0] = 0
    (_, err) = z.w.write(z.buf[..<1])
    return err
}

// Writer.write writes a compressed form of p to the underlying `io::Writer`. The
// compressed bytes are not necessarily flushed until the `Writer` is closed.
export function (mutable z: &Writer).write(p: [byte]) -> (integer, Error) {
    if z.err != nil {
        return (0, z.err)
    }
    let mutable n: integer = 0
    if not z.wrote_header {
        z.wrote_header = true
        z.buf = ([byte; 10]) { GZIP_ID1, GZIP_ID2, GZIP_DEFLATE, 0, 0, 0, 0, 0, 0, 0 }
        if z.header.extra != nil {
            z.buf[3] |= 0x04
        }
        if z.header.name != "" {
            z.buf[3] |= 0x08
        }
        if z.header.comment != "" {
            z.buf[3] |= 0x10
        }
        if z.header.mod_time.after(time::unix(0, 0)) {
            le.put_uint32(z.buf[4..<8], z.header.mod_time.unix() as uint32)
        }
        if z.level == BEST_COMPRESSION {
            z.buf[8] = 2
        } else if z.level == BEST_SPEED {
            z.buf[8] = 4
        }
        z.buf[9] = z.header.os
        (_, z.err) = z.w.write(z.buf[..<10])
        if z.err != nil {
            return (0, z.err)
        }
        if z.header.extra != nil {
            z.err = z.write_bytes(z.header.extra)
            if z.err != nil {
                return (0, z.err)
            }
        }
        if z.header.name != "" {
            z.err = z.write_string(z.header.name)
            if z.err != nil {
                return (0, z.err)
            }
        }
        if z.header.comment != "" {
            z.err = z.write_string(z.header.comment)
            if z.err != nil {
                return (0, z.err)
            }
        }
        if z.compressor == nil {
            (z.compressor, _) = flate::new_writer(z.w, z.level)
        }
    }
    z.size += p.length() as uint32
    z.digest = crc32::update(z.digest, crc32::ieee_table, p)
    (n, z.err) = z.compressor.write(p)
    return (n, z.err)
}

// Writer.flush flushes any pending compressed data to the underlying writer.
// It is useful mainly in compressed network protocols, to ensure that
// a remote reader has enough data to reconstruct a packet. Flush does
// not return until the data has been written. If the underlying
// writer returns an error, Flush returns that error.
// In the terminology of the zlib library, Flush is equivalent to Z_SYNC_FLUSH.
export function (mutable z: &Writer).flush() -> Error {
    if z.err != nil {
        return z.err
    }
    if z.closed {
        return nil
    }
    if not z.wrote_header {
        z.write(nil)
        if z.err != nil {
            return z.err
        }
    }
    z.err = z.compressor.flush()
    return z.err
}

// Writer.close closes the `Writer` by flushing any unwritten data to the underlying
// `io::Writer` and writing the GZIP footer.
// It does not close the underlying `io::Writer`.
export function (mutable z: &Writer).close() -> Error {
    if z.err != nil {
        return z.err
    }
    if z.closed {
        return nil
    }
    z.closed = true
    if not z.wrote_header {
        z.write(nil)
        if z.err != nil {
            return z.err
        }
    }
    z.err = z.compressor.close()
    if z.err != nil {
        return z.err
    }
    le.put_uint32(z.buf[..<4], z.digest)
    le.put_uint32(z.buf[4..<8], z.size)
    (_, z.err) = z.w.write(z.buf[..<8])
    return z.err
}
