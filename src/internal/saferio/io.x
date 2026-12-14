// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package saferio provides I/O functions that avoid allocating large
// amounts of memory unnecessarily. This is intended for packages that
// read data from an [io.Reader] where the size is part of the input
// data but the input may be corrupt, or may be provided by an
// untrustworthy attacker.

// Translated from go1.27.5 src/internal/saferio/io.go
module saferio

import io
import unsafe

// CHUNK is an arbitrary limit on how much memory we are willing
// to allocate without concern.
const CHUNK = 10 << 20

// read_data reads n bytes from the input stream, but avoids allocating
// all n bytes if n is large. This avoids crashing the program by
// allocating all n bytes in cases where n is incorrect.
// The error is io.EOF only if no bytes were read.
// If an io.EOF happens after reading some but not all the bytes,
// ReadData returns io.ErrUnexpectedEOF.
export function read_data(r: io::Reader, mutable n: uint64) -> ([byte], Error) {
    if n as int64 < 0 or n != n as integer as uint64 {
        return (nil, io::err_unexpected_eof)
    }
    if n < CHUNK {
        let buf = ([byte])::with_length(n)
        let (_, err) = io::read_full(r, buf)
        if err != nil {
            return (nil, err)
        }
        return (buf, nil)
    }
    let mutable buf: [byte] = nil
    let buf1 = ([byte])::with_length(CHUNK)
    while n > 0 {
        let mutable next = n
        if next > CHUNK {
            next = CHUNK
        }
        let (_, mutable err) = io::read_full(r, buf1[..<next])
        if err != nil {
            if buf.length() > 0 and err == io::eof {
                err = io::err_unexpected_eof
            }
            return (nil, err)
        }
        buf = buf.extend(buf1[..<next])
        n -= next
    }
    return (buf, nil)
}

// read_data_at reads n bytes from the input stream at off, but avoids
// allocating all n bytes if n is large. This avoids crashing the program
// by allocating all n bytes in cases where n is incorrect.
export function read_data_at(r: io::ReaderAt, mutable n: uint64, mutable off: int64) -> ([byte], Error) {
    if n as int64 < 0 or n != n as integer as uint64 {
        return (nil, io::err_unexpected_eof)
    }
    if n < CHUNK {
        let buf = ([byte])::with_length(n)
        let (_, err) = r.read_at(buf, off)
        if err != nil {
            if err != io::eof or n > 0 {
                return (nil, err)
            }
        }
        return (buf, nil)
    }
    let mutable buf: [byte] = nil
    let buf1 = ([byte])::with_length(CHUNK)
    while n > 0 {
        let mutable next = n
        if next > CHUNK {
            next = CHUNK
        }
        let (_, err) = r.read_at(buf1[..<next], off)
        if err != nil {
            return (nil, err)
        }
        buf = buf.extend(buf1[..<next])
        n -= next
        off += next as int64
    }
    return (buf, nil)
}

// slice_cap_with_size returns the capacity to use when allocating a slice.
// After the slice is allocated with the capacity, it should be
// built using append. This will avoid allocating too much memory
// if the capacity is large and incorrect.
// A negative result means that the value is always too big.
export function slice_cap_with_size(size: uint64, mutable c: uint64) -> integer {
    if c as int64 < 0 or c != c as integer as uint64 {
        return -1
    }
    if size > 0 and c > ((1 << 64) - 1) / size {
        return -1
    }
    if c * size > CHUNK {
        c = CHUNK / size
        if c == 0 {
            c = 1
        }
    }
    return c as integer
}

// slice_cap is like SliceCapWithSize but using generics.
export function slice_cap<E>(c: uint64) -> integer {
    let v: E = E::zero()
    let size = unsafe::sizeof(v) as uint64
    return slice_cap_with_size(size, c)
}
