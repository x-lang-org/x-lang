// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gzip implements reading and writing of gzip format compressed files,
// as specified in RFC 1952.

// Translated from go1.27.5 src/compress/gzip/gunzip.go
module gzip

import bufio
import compress.flate
import encoding.binary
import errors
import hash.crc32
import io
import time

const GZIP_ID1 = 0x1f

const GZIP_ID2 = 0x8b

const GZIP_DEFLATE = 8

const FLAG_TEXT = 1 << 0

const FLAG_HDR_CRC = 1 << 1

const FLAG_EXTRA = 1 << 2

const FLAG_NAME = 1 << 3

const FLAG_COMMENT = 1 << 4

// err_checksum is returned when reading GZIP data that has an invalid checksum.
export let err_checksum = errors::new("gzip: invalid checksum")

// err_header is returned when reading GZIP data that has an invalid header.
export let err_header = errors::new("gzip: invalid header")

let le = binary::little_endian

// no_eof converts io.EOF to io.ErrUnexpectedEOF.
function no_eof(err: Error) -> Error {
    if err == io::eof {
        return io::err_unexpected_eof
    }
    return err
}

// The gzip file stores a header giving metadata about the compressed file.
// That header is exposed as the fields of the `Writer` and `Reader` structs.
// Strings must be UTF-8 encoded and may only contain Unicode code points
// U+0001 through U+00FF, due to limitations of the GZIP file format.
export struct Header {
    export comment: string,
    export extra: [byte],
    export mod_time: time::Time,
    export name: string,
    export os: byte,
}

// A Reader is an `io::Reader` that can be read to retrieve
// uncompressed data from a gzip-format compressed file.
// In general, a gzip file can be a concatenation of gzip files,
// each with its own header. Reads from the Reader
// return the concatenation of the uncompressed data of each.
// Only the first header is recorded in the Reader fields.
// Gzip files store a length and checksum of the uncompressed data.
// The Reader will return an `err_checksum` when `Reader.read`
// reaches the end of the uncompressed data if it does not
// have the expected length or checksum. Clients should treat data
// returned by `Reader.read` as tentative until they receive the `io::eof`
// marking the end of the data.
export struct Reader {
    export header: Header,
    r: flate::Reader,
    decompressor: io::ReadCloser,
    digest: uint32,
    size: uint32,
    buf: [byte; 512],
    err: Error,
    multistream_field: boolean,
}

// new_reader creates a new `Reader` reading the given reader.
// If r does not also implement `io::ByteReader`,
// the decompressor may read more data than necessary from r.
// It is the caller's responsibility to call `Reader.close` when done.
// The Reader.`Header` fields will be valid in the `Reader` returned.
export function new_reader(r: io::Reader) -> (&Reader, Error) {
    let mutable z = &Reader {}
    {
        let err = z.reset(r)
        if err != nil {
            return (nil, err)
        }
    }
    return (z, nil)
}

// Reader.reset discards the `Reader` z's state and makes it equivalent to the
// result of its original state from `new_reader`, but reading from r instead.
// This permits reusing a `Reader` rather than allocating a new one.
export function (mutable z: &Reader).reset(r: io::Reader) -> Error {
    *z = Reader { decompressor: z.decompressor, multistream_field: true }
    {
        let (rr, ok) = try_as<flate::Reader>(r)
        if ok {
            z.r = rr
        } else {
            z.r = bufio::new_reader(r)
        }
    }
    (z.header, z.err) = z.read_header()
    return z.err
}

// Reader.multistream controls whether the reader supports multistream files.
// If enabled (the default), the `Reader` expects the input to be a sequence
// of individually gzipped data streams, each with its own header and
// trailer, ending at EOF. The effect is that the concatenation of a sequence
// of gzipped files is treated as equivalent to the gzip of the concatenation
// of the sequence. This is standard behavior for gzip readers.
// Calling Multistream(false) disables this behavior; disabling the behavior
// can be useful when reading file formats that distinguish individual gzip
// data streams or mix gzip data streams with other data streams.
// In this mode, when the `Reader` reaches the end of the data stream,
// `Reader.read` returns `io::eof`. The underlying reader must implement `io::ByteReader`
// in order to be left positioned just after the gzip stream.
// To start the next stream, call z.Reset(r) followed by z.Multistream(false).
// If there is no next stream, z.Reset(r) will return `io::eof`.
export function (mutable z: &Reader).multistream(ok: boolean) {
    z.multistream_field = ok
}

// Reader.read_string reads a NUL-terminated string from z.r.
// It treats the bytes read as being encoded as ISO 8859-1 (Latin-1) and
// will output a string encoded using UTF-8.
// This method always updates z.digest with the data read.
function (mutable z: &Reader).read_string() -> (string, Error) {
    let mutable err: Error = nil
    let mutable need_conv = false
    {
        let mutable i = 0
        loop {
            if i >= z.buf.length() {
                return ("", err_header)
            }
            (z.buf[i], err) = z.r.read_byte()
            if err != nil {
                return ("", err)
            }
            if z.buf[i] > 0x7f {
                need_conv = true
            }
            if z.buf[i] == 0 {
                z.digest = crc32::update(z.digest, crc32::ieee_table, z.buf[..<i + 1])
                if need_conv {
                    let mutable s = ([character])::with_capacity(i)
                    for v in z.buf[..<i] {
                        s = s.appending(v as character)
                    }
                    return (s as string, nil)
                }
                return (z.buf[..<i] as string, nil)
            }
            i += 1
        }
    }
}

// Reader.read_header reads the GZIP header according to section 2.3.1.
// This method does not set z.err.
function (mutable z: &Reader).read_header() -> (Header, Error) {
    let mutable hdr = Header {}
    let mutable err: Error = nil
    {
        (_, err) = io::read_full(z.r, z.buf[..<10])
        if err != nil {
            return (hdr, err)
        }
    }
    if z.buf[0] != GZIP_ID1 or z.buf[1] != GZIP_ID2 or z.buf[2] != GZIP_DEFLATE {
        return (hdr, err_header)
    }
    let flg = z.buf[3]
    {
        let t = le.uint32(z.buf[4..<8]) as int64
        if t > 0 {
            hdr.mod_time = time::unix(t, 0)
        }
    }
    hdr.os = z.buf[9]
    z.digest = crc32::checksum_ieee(z.buf[..<10])
    if flg & FLAG_EXTRA != 0 {
        {
            (_, err) = io::read_full(z.r, z.buf[..<2])
            if err != nil {
                return (hdr, no_eof(err))
            }
        }
        z.digest = crc32::update(z.digest, crc32::ieee_table, z.buf[..<2])
        let data = ([byte])::with_length(le.uint16(z.buf[..<2]))
        {
            (_, err) = io::read_full(z.r, data)
            if err != nil {
                return (hdr, no_eof(err))
            }
        }
        z.digest = crc32::update(z.digest, crc32::ieee_table, data)
        hdr.extra = data
    }
    let mutable s: string = ""
    if flg & FLAG_NAME != 0 {
        {
            (s, err) = z.read_string()
            if err != nil {
                return (hdr, no_eof(err))
            }
        }
        hdr.name = s
    }
    if flg & FLAG_COMMENT != 0 {
        {
            (s, err) = z.read_string()
            if err != nil {
                return (hdr, no_eof(err))
            }
        }
        hdr.comment = s
    }
    if flg & FLAG_HDR_CRC != 0 {
        {
            (_, err) = io::read_full(z.r, z.buf[..<2])
            if err != nil {
                return (hdr, no_eof(err))
            }
        }
        let digest = le.uint16(z.buf[..<2])
        if digest != z.digest as uint16 {
            return (hdr, err_header)
        }
    }
    z.digest = 0
    if z.decompressor == nil {
        z.decompressor = flate::new_reader(z.r)
    } else {
        (assert_as<flate::Resetter>(z.decompressor)).reset(z.r, nil)
    }
    return (hdr, nil)
}

// Reader.read implements `io::Reader`, reading uncompressed bytes from its underlying reader.
export function (mutable z: &Reader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if z.err != nil {
        return (0, z.err)
    }
    while n == 0 {
        (n, z.err) = z.decompressor.read(p)
        z.digest = crc32::update(z.digest, crc32::ieee_table, p[..<n])
        z.size += n as uint32
        if z.err != io::eof {
            return (n, z.err)
        }
        {
            let (_, err) = io::read_full(z.r, z.buf[..<8])
            if err != nil {
                z.err = no_eof(err)
                return (n, z.err)
            }
        }
        let digest = le.uint32(z.buf[..<4])
        let size = le.uint32(z.buf[4..<8])
        if digest != z.digest or size != z.size {
            z.err = err_checksum
            return (n, z.err)
        }
        (z.digest, z.size) = (0, 0)
        if not z.multistream_field {
            return (n, io::eof)
        }
        z.err = nil
        {
            (_, z.err) = z.read_header()
            if z.err != nil {
                return (n, z.err)
            }
        }
    }
    return (n, nil)
}

// Reader.close closes the `Reader`. It does not close the underlying reader.
// In order for the GZIP checksum to be verified, the reader must be
// fully consumed until the `io::eof`.
export function (z: &Reader).close() -> Error {
    return z.decompressor.close()
}
