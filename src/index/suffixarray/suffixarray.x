// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package suffixarray implements substring search in logarithmic time using
// an in-memory suffix array.
//
// Example use:
//
//	// create index for some data
//	index := suffixarray.New(data)
//
//	// lookup byte slice s
//	offsets1 := index.Lookup(s, -1) // the list of all indices where s occurs in data
//	offsets2 := index.Lookup(s, 3)  // the list of at most 3 indices where s occurs in data

// Translated from go1.27.5 src/index/suffixarray/suffixarray.go
module suffixarray

import bytes
import encoding.binary
import errors
import io
import math
import regexp
import slices
import sort

// Can change for testing
let max_data32: integer = REAL_MAX_DATA32

const REAL_MAX_DATA32 = math::MAX_INT32

// Index implements a suffix array for fast substring search.
export struct Index {
    data: [byte],
    sa: Ints,
}

// An ints is either an []int32 or an []int64.
// That is, one of them is empty, and one is the real data.
// The int64 form is used when data.length() > maxData32
struct Ints {
    int32: [int32],
    int64: [int64],
}

function (a: &Ints).len() -> integer {
    return a.int32.length() + a.int64.length()
}

function (a: &Ints).get(i: integer) -> int64 {
    if a.int32 != nil {
        return a.int32[i] as int64
    }
    return a.int64[i]
}

function (mutable a: &Ints).set(i: integer, v: int64) {
    if a.int32 != nil {
        a.int32[i] = v as int32
    } else {
        a.int64[i] = v
    }
}

function (a: &Ints).slice(i: integer, j: integer) -> Ints {
    if a.int32 != nil {
        return Ints { int32: a.int32[i..<j], int64: nil }
    }
    return Ints { int32: nil, int64: a.int64[i..<j] }
}

// new creates a new `Index` for data.
// `Index` creation time is O(N) for N = data.length().
export function new(data: [byte]) -> &Index {
    let mutable ix = &Index { data: data }
    if data.length() <= max_data32 {
        ix.sa.int32 = ([int32])::with_length(data.length())
        text_32(data, ix.sa.int32)
    } else {
        ix.sa.int64 = ([int64])::with_length(data.length())
        text_64(data, ix.sa.int64)
    }
    return ix
}

// write_int writes an int x to w using buf to buffer the write.
function write_int(w: io::Writer, buf: [byte], x: integer) -> Error {
    binary::put_varint(buf, x as int64)
    let (_, err) = w.write(buf[0..<binary::MAX_VARINT_LEN64])
    return err
}

// read_int reads an int x from r using buf to buffer the read and returns x.
function read_int(r: io::Reader, buf: [byte]) -> (int64, Error) {
    let (_, err) = io::read_full(r, buf[0..<binary::MAX_VARINT_LEN64])
    let (x, _) = binary::varint(buf)
    return (x, err)
}

// write_slice writes data[:n] to w and returns n.
// It uses buf to buffer the write.
function write_slice(w: io::Writer, buf: [byte], mutable data: Ints) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p = binary::MAX_VARINT_LEN64
    let m = data.len()
    while n < m and p + binary::MAX_VARINT_LEN64 <= buf.length() {
        p += binary::put_uvarint(buf[p..], data.get(n) as uint64)
        n += 1
    }
    binary::put_varint(buf, p as int64)
    (_, err) = w.write(buf[0..<p])
    return (n, err)
}

let err_corrupted = errors::new("suffixarray: data corrupted")

// read_slice reads data[:n] from r and returns n; maxIndex is the length of the suffix array.
// It uses buf to buffer the read.
function read_slice(r: io::Reader, buf: [byte], mutable data: Ints, max_index: uint64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable size64: int64 = 0
    (size64, err) = read_int(r, buf)
    if err != nil {
        return (n, err)
    }
    if size64 as integer as int64 != size64 or size64 as integer < 0 {
        return (0, err_corrupted)
    }
    let size = size64 as integer
    {
        (_, err) = io::read_full(r, buf[binary::MAX_VARINT_LEN64..<size])
        if err != nil {
            return (n, err)
        }
    }
    let len = data.len()
    {
        let mutable p = binary::MAX_VARINT_LEN64
        while p < size {
            let (x, w) = binary::uvarint(buf[p..])
            if n >= len or x >= max_index {
                return (n, err_corrupted)
            }
            data.set(n, x as int64)
            p += w
            n += 1
        }
    }
    return (n, err)
}

const BUF_SIZE = 16 << 10

// Index.read reads the index from r into x; x must not be nil.
export function (mutable x: &Index).read(r: io::Reader) -> Error {
    let buf = ([byte])::with_length(BUF_SIZE)
    let (n64, err) = read_int(r, buf)
    if err != nil {
        return err
    }
    if n64 as integer as int64 != n64 or n64 as integer < 0 {
        return err_corrupted
    }
    let n = n64 as integer
    if 2 * n < x.data.capacity() or x.data.capacity() < n or (x.sa.int32 != nil and n > max_data32) or (x.sa.int64 != nil and n <= max_data32) {
        x.data = ([byte])::with_length(n)
        x.sa.int32 = nil
        x.sa.int64 = nil
        if n <= max_data32 {
            x.sa.int32 = ([int32])::with_length(n)
        } else {
            x.sa.int64 = ([int64])::with_length(n)
        }
    } else {
        x.data = x.data[0..<n]
        x.sa = x.sa.slice(0, n)
    }
    {
        let (_, err) = io::read_full(r, x.data)
        if err != nil {
            return err
        }
    }
    let mutable sa = x.sa
    while sa.len() > 0 {
        let (n, err) = read_slice(r, buf, sa, n as uint64)
        if err != nil {
            return err
        }
        sa = sa.slice(n, sa.len())
    }
    return nil
}

// Index.write writes the index x to w.
export function (x: &Index).write(w: io::Writer) -> Error {
    let buf = ([byte])::with_length(BUF_SIZE)
    {
        let err = write_int(w, buf, x.data.length())
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = w.write(x.data)
        if err != nil {
            return err
        }
    }
    let mutable sa = x.sa
    while sa.len() > 0 {
        let (n, err) = write_slice(w, buf, sa)
        if err != nil {
            return err
        }
        sa = sa.slice(n, sa.len())
    }
    return nil
}

// Index.bytes returns the data over which the index was created.
// It must not be modified.
export function (x: &Index).bytes() -> [byte] {
    return x.data
}

function (mutable x: &Index).at(i: integer) -> [byte] {
    return x.data[x.sa.get(i)..]
}

// Index.lookup_all returns a slice into the matching region of the index.
// The runtime is O(log(N)*s.length()).
function (mutable x: &Index).lookup_all(s: [byte]) -> Ints {
    let i = sort::search(x.sa.len(), function(i: integer) -> boolean {
        return bytes::compare(x.at(i), s) >= 0
    })
    let j = i + sort::search(x.sa.len() - i, function(j: integer) -> boolean {
        return not bytes::has_prefix(x.at(j + i), s)
    })
    return x.sa.slice(i, j)
}

// Index.lookup returns an unsorted list of at most n indices where the byte string s
// occurs in the indexed data. If n < 0, all occurrences are returned.
// The result is nil if s is empty, s is not found, or n == 0.
// Lookup time is O(log(N)*s.length() + result.length()) where N is the
// size of the indexed data.
export function (mutable x: &Index).lookup(s: [byte], mutable n: integer) -> [integer] {
    let mutable result: [integer] = nil
    if s.length() > 0 and n != 0 {
        let mutable matches = x.lookup_all(s)
        let count = matches.len()
        if n < 0 or count < n {
            n = count
        }
        if n > 0 {
            result = ([integer])::with_length(n)
            if matches.int32 != nil {
                for i in 0..<result.length() {
                    result[i] = matches.int32[i] as integer
                }
            } else {
                for i in 0..<result.length() {
                    result[i] = matches.int64[i] as integer
                }
            }
        }
    }
    return result
}

// Index.find_all_index returns a sorted list of non-overlapping matches of the
// regular expression r, where a match is a pair of indices specifying
// the matched slice of x.Bytes(). If n < 0, all matches are returned
// in successive order. Otherwise, at most n matches are returned and
// they may not be successive. The result is nil if there are no matches,
// or if n == 0.
export function (mutable x: &Index).find_all_index(mutable r: &regexp::Regexp, n: integer) -> [[integer]] {
    let mutable result: [[integer]] = nil
    let (prefix, complete) = r.literal_prefix()
    let lit = prefix as [byte]
    if prefix == "" {
        return r.find_all_index(x.data, n)
    }
    if complete {
        {
            let mutable n1 = n
            loop {
                let indices = x.lookup(lit, n1)
                if indices.length() == 0 {
                    return result
                }
                slices::sort(indices)
                let mutable pairs = ([integer])::with_length(2 * indices.length())
                result = ([[integer]])::with_length(indices.length())
                let mutable count = 0
                let mutable prev = 0
                for i in indices {
                    if count == n {
                        break
                    }
                    if prev <= i {
                        let j = 2 * count
                        pairs[j + 0] = i
                        pairs[j + 1] = i + lit.length()
                        result[count] = pairs[j..<j + 2]
                        count += 1
                        prev = i + lit.length()
                    }
                }
                result = result[0..<count]
                if result.length() >= n or indices.length() != n1 {
                    break
                }
                n1 += 2 * (n - result.length())
            }
        }
        if result.length() == 0 {
            result = nil
        }
        return result
    }
    r = regexp::must_compile("^" + r.string())
    {
        let mutable n1 = n
        loop {
            let indices = x.lookup(lit, n1)
            if indices.length() == 0 {
                return result
            }
            slices::sort(indices)
            result = result[0..<0]
            let mutable prev = 0
            for i in indices {
                if result.length() == n {
                    break
                }
                let mutable m = r.find_index(x.data[i..])
                if m != nil and prev <= i {
                    m[0] = i
                    m[1] += i
                    result = result.appending(m)
                    prev = m[1]
                }
            }
            if result.length() >= n or indices.length() != n1 {
                break
            }
            n1 += 2 * (n - result.length())
        }
    }
    if result.length() == 0 {
        result = nil
    }
    return result
}
