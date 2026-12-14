// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/zlib/writer.go
module zlib

import compress.flate
import encoding.binary
import fmt
import hash
import hash.adler32
import io

export const NO_COMPRESSION = flate::NO_COMPRESSION

export const BEST_SPEED = flate::BEST_SPEED

export const BEST_COMPRESSION = flate::BEST_COMPRESSION

export const DEFAULT_COMPRESSION = flate::DEFAULT_COMPRESSION

export const HUFFMAN_ONLY = flate::HUFFMAN_ONLY

// A Writer takes data written to it and writes the compressed
// form of that data to an underlying writer (see `new_writer`).
export struct Writer {
    w: io::Writer,
    level: integer,
    dict: [byte],
    compressor: &flate::Writer,
    digest: hash::Hash32,
    err: Error,
    scratch: [byte; 4],
    wrote_header: boolean,
}

// new_writer creates a new `Writer`.
// Writes to the returned Writer are compressed and written to w.
// It is the caller's responsibility to call Close on the Writer when done.
// Writes may be buffered and not flushed until Close.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function new_writer(w: io::Writer) -> &Writer {
    let (z, _) = new_writer_level_dict(w, DEFAULT_COMPRESSION, nil)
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
    return new_writer_level_dict(w, level, nil)
}

// new_writer_level_dict is like `new_writer_level` but specifies a dictionary to
// compress with.
// The dictionary may be nil. If not, its contents should not be modified until
// the Writer is closed.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function new_writer_level_dict(w: io::Writer, level: integer, dict: [byte]) -> (&Writer, Error) {
    if level < HUFFMAN_ONLY or level > BEST_COMPRESSION {
        return (nil, fmt::errorf("zlib: invalid compression level: %d", level))
    }
    return (&Writer { w: w, level: level, dict: dict }, nil)
}

// Writer.reset clears the state of the `Writer` z such that it is equivalent to its
// initial state from `new_writer_level` or `new_writer_level_dict`, but instead writing
// to w.
export function (mutable z: &Writer).reset(w: io::Writer) {
    z.w = w
    if z.compressor != nil {
        z.compressor.reset(w)
    }
    if z.digest != nil {
        z.digest.reset()
    }
    z.err = nil
    z.scratch = ([byte; 4])::zero()
    z.wrote_header = false
}

// Writer.write_header writes the ZLIB header.
function (mutable z: &Writer).write_header() -> Error {
    let mutable err: Error = nil
    z.wrote_header = true
    z.scratch[0] = 0x78
    when z.level is {
        -2 | 0 | 1 => {
            z.scratch[1] = 0 << 6
        }
        2 | 3 | 4 | 5 => {
            z.scratch[1] = 1 << 6
        }
        6 | -1 => {
            z.scratch[1] = 2 << 6
        }
        7 | 8 | 9 => {
            z.scratch[1] = 3 << 6
        }
        _ => {
            panic("unreachable")
        }
    }
    if z.dict != nil {
        z.scratch[1] |= 1 << 5
    }
    z.scratch[1] += (31 - binary::big_endian.uint16(z.scratch[..<2]) % 31) as uint8
    {
        (_, err) = z.w.write(z.scratch[0..<2])
        if err != nil {
            return err
        }
    }
    if z.dict != nil {
        binary::big_endian.put_uint32(z.scratch[..], adler32::checksum(z.dict))
        {
            (_, err) = z.w.write(z.scratch[0..<4])
            if err != nil {
                return err
            }
        }
    }
    if z.compressor == nil {
        (z.compressor, err) = flate::new_writer_dict(z.w, z.level, z.dict)
        if err != nil {
            return err
        }
        z.digest = adler32::new()
    }
    return nil
}

// Writer.write writes a compressed form of p to the underlying `io::Writer`. The
// compressed bytes are not necessarily flushed until the `Writer` is closed or
// explicitly flushed.
export function (mutable z: &Writer).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if not z.wrote_header {
        z.err = z.write_header()
    }
    if z.err != nil {
        return (0, z.err)
    }
    if p.length() == 0 {
        return (0, nil)
    }
    (n, err) = z.compressor.write(p)
    if err != nil {
        z.err = err
        return (n, err)
    }
    z.digest.write(p)
    return (n, err)
}

// Writer.flush flushes the Writer to its underlying `io::Writer`.
export function (mutable z: &Writer).flush() -> Error {
    if not z.wrote_header {
        z.err = z.write_header()
    }
    if z.err != nil {
        return z.err
    }
    z.err = z.compressor.flush()
    return z.err
}

// Writer.close closes the Writer, flushing any unwritten data to the underlying
// `io::Writer`, but does not close the underlying io.Writer.
export function (mutable z: &Writer).close() -> Error {
    if not z.wrote_header {
        z.err = z.write_header()
    }
    if z.err != nil {
        return z.err
    }
    z.err = z.compressor.close()
    if z.err != nil {
        return z.err
    }
    let checksum = z.digest.sum32()
    binary::big_endian.put_uint32(z.scratch[..], checksum)
    (_, z.err) = z.w.write(z.scratch[0..<4])
    return z.err
}
