// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package zlib implements reading and writing of zlib format compressed data,
// as specified in RFC 1950.
// 
// The implementation provides filters that uncompress during reading
// and compress during writing.  For example, to write compressed data
// to a buffer:
// 
// var b bytes.Buffer
// w := zlib.NewWriter(&b)
// w.Write([]byte("hello, world\n"))
// w.Close()
// 
// and to read that data back:
// 
// r, err := zlib.NewReader(&b)
// io.Copy(os.Stdout, r)
// r.Close()
// 

// Translated from go1.27.5 src/compress/zlib/reader.go
module zlib

import bufio
import compress.flate
import encoding.binary
import errors
import hash
import hash.adler32
import io

const ZLIB_DEFLATE = 8

const ZLIB_MAX_WINDOW = 7

// err_checksum is returned when reading ZLIB data that has an invalid checksum.
export let err_checksum = errors::new("zlib: invalid checksum")

// err_dictionary is returned when reading ZLIB data that has an invalid dictionary.
export let err_dictionary = errors::new("zlib: invalid dictionary")

// err_header is returned when reading ZLIB data that has an invalid header.
export let err_header = errors::new("zlib: invalid header")

struct Reader {
    r: flate::Reader,
    decompressor: io::ReadCloser,
    digest: hash::Hash32,
    err: Error,
    scratch: [byte; 4],
}

// Resetter resets a ReadCloser returned by `new_reader` or `new_reader_dict`
// to switch to a new underlying Reader. This permits reusing a ReadCloser
// instead of allocating a new one.
export interface Resetter {
    function reset(r: io::Reader, dict: [byte]) -> Error
}

// new_reader creates a new ReadCloser.
// Reads from the returned ReadCloser read and decompress data from r.
// If r does not implement `io::ByteReader`, the decompressor may read more
// data than necessary from r.
// It is the caller's responsibility to call Close on the ReadCloser when done.
// The `io::ReadCloser` returned by NewReader also implements `Resetter`.
export function new_reader(r: io::Reader) -> (io::ReadCloser, Error) {
    return new_reader_dict(r, nil)
}

// new_reader_dict is like `new_reader` but uses a preset dictionary.
// NewReaderDict ignores the dictionary if the compressed data does not refer to it.
// If the compressed data refers to a different dictionary, NewReaderDict returns `err_dictionary`.
// The ReadCloser returned by NewReaderDict also implements `Resetter`.
export function new_reader_dict(r: io::Reader, dict: [byte]) -> (io::ReadCloser, Error) {
    let mutable z = &Reader {}
    let err = z.reset(r, dict)
    if err != nil {
        return (nil, err)
    }
    return (z, nil)
}

export function (mutable z: &Reader).read(p: [byte]) -> (integer, Error) {
    if z.err != nil {
        return (0, z.err)
    }
    let mutable n: integer = 0
    (n, z.err) = z.decompressor.read(p)
    z.digest.write(p[0..<n])
    if z.err != io::eof {
        return (n, z.err)
    }
    {
        let (_, mutable err) = io::read_full(z.r, z.scratch[0..<4])
        if err != nil {
            if err == io::eof {
                err = io::err_unexpected_eof
            }
            z.err = err
            return (n, z.err)
        }
    }
    let checksum = binary::big_endian.uint32(z.scratch[..<4])
    if checksum != z.digest.sum32() {
        z.err = err_checksum
        return (n, z.err)
    }
    return (n, io::eof)
}

// Calling Close does not close the wrapped `io::Reader` originally passed to `new_reader`.
// In order for the ZLIB checksum to be verified, the reader must be
// fully consumed until the `io::eof`.
export function (mutable z: &Reader).close() -> Error {
    if z.err != nil and z.err != io::eof {
        return z.err
    }
    z.err = z.decompressor.close()
    return z.err
}

export function (mutable z: &Reader).reset(r: io::Reader, dict: [byte]) -> Error {
    *z = Reader { decompressor: z.decompressor }
    {
        let (fr, ok) = try_as<flate::Reader>(r)
        if ok {
            z.r = fr
        } else {
            z.r = bufio::new_reader(r)
        }
    }
    (_, z.err) = io::read_full(z.r, z.scratch[0..<2])
    if z.err != nil {
        if z.err == io::eof {
            z.err = io::err_unexpected_eof
        }
        return z.err
    }
    let h = binary::big_endian.uint16(z.scratch[..<2])
    if z.scratch[0] & 0x0f != ZLIB_DEFLATE or z.scratch[0] >> 4 > ZLIB_MAX_WINDOW or h % 31 != 0 {
        z.err = err_header
        return z.err
    }
    let have_dict = z.scratch[1] & 0x20 != 0
    if have_dict {
        (_, z.err) = io::read_full(z.r, z.scratch[0..<4])
        if z.err != nil {
            if z.err == io::eof {
                z.err = io::err_unexpected_eof
            }
            return z.err
        }
        let checksum = binary::big_endian.uint32(z.scratch[..<4])
        if checksum != adler32::checksum(dict) {
            z.err = err_dictionary
            return z.err
        }
    }
    if z.decompressor == nil {
        if have_dict {
            z.decompressor = flate::new_reader_dict(z.r, dict)
        } else {
            z.decompressor = flate::new_reader(z.r)
        }
    } else {
        (assert_as<flate::Resetter>(z.decompressor)).reset(z.r, dict)
    }
    z.digest = adler32::new()
    return nil
}
