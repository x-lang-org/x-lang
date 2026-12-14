// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/zip64_sparse_test.go
module zip

import cmp
import compress.gzip
import errors
import fmt
import io
import os
import slices

// A sparseFile represents an archive as a sequence of non-zero byte spans
// (the LFH headers, the Central Directory, the EOCD records, and any
// non-zero compressed bodies) plus a total length. Bytes outside any span
// are implicitly zero. This is the storage format used for goldens under
// testdata/zip64/ (suffix .zsparse) and the in-memory shape produced by
// the writer-reproduction harness.
// On-disk layout (all little-endian):
// uint64 size
// uint32 numSpans
// for each span:
// uint64 offset
// uint32 dataLen
// dataLen bytes
// Spans are sorted by offset and non-overlapping.
struct SparseFile {
    export size: int64,
    export spans: [SparseSpan],
}

struct SparseSpan {
    export offset: int64,
    export data: [byte],
}

// SparseFile.read_at implements `io::ReaderAt` by serving the underlying spans and
// synthesizing zero bytes for any gap inside [0, Size).
export function (f: &SparseFile).read_at(p: [byte], off: int64) -> (integer, Error) {
    if off < 0 {
        return (0, errors::new("sparseFile: negative offset"))
    }
    if off >= f.size {
        return (0, io::eof)
    }
    let end = min(off + (p.length() as int64), f.size)
    let n = (end - off) as integer
    p[..<n].clear()
    for s in f.spans {
        let s_end = s.offset + (s.data.length() as int64)
        if s_end <= off or s.offset >= end {
            continue
        }
        let from = max(s.offset, off)
        let to = min(s_end, end)
        p[from - off..<to - off].copy_from(s.data[from - s.offset..<to - s.offset])
    }
    if n < p.length() {
        return (n, io::eof)
    }
    return (n, nil)
}

// SparseFile.materialize_tail returns the last keep bytes of the conceptual file as a
// plain byte slice, suitable for `parse_cd`.
function (mutable f: &SparseFile).materialize_tail(mutable keep: int64) -> ([byte], uint64) {
    if keep > f.size {
        keep = f.size
    }
    let base = f.size - keep
    let buf = ([byte])::with_length(keep)
    f.read_at(buf, base)
    return (buf, base as uint64)
}

const SPARSE_CHUNK = 4096

// scan_sparse stream-reads r and builds a sparseFile, treating any contiguous
// run of zero bytes (rounded to sparseChunk boundaries) as a gap. Adjacent
// non-zero chunks are coalesced into one span.
function scan_sparse(r: io::Reader) -> (&SparseFile, Error) {
    let mutable f = &SparseFile {}
    let mutable cur: &SparseSpan = nil
    let buf = ([byte])::with_length(SPARSE_CHUNK)
    loop {
        let (n, err) = io::read_full(r, buf)
        if n > 0 {
            let chunk = buf[..<n]
            if is_all_zero(chunk) {
                if cur != nil {
                    f.spans = f.spans.appending(*cur)
                    cur = nil
                }
            } else {
                if cur == nil {
                    cur = &SparseSpan { offset: f.size }
                }
                cur.data = cur.data.extend(chunk)
            }
            f.size += n as int64
        }
        if err != nil {
            if err == io::eof or err == io::err_unexpected_eof {
                break
            }
            return (nil, err)
        }
    }
    if cur != nil {
        f.spans = f.spans.appending(*cur)
    }
    return (f, nil)
}

// write_sparse serializes f to w in the on-disk format described on
// `SparseFile`.
function write_sparse(w: io::Writer, f: &SparseFile) -> Error {
    let hdr: [byte; 12] = ([byte; 12])::zero()
    le.put_uint64(hdr[..<8], f.size as uint64)
    le.put_uint32(hdr[8..<12], f.spans.length() as uint32)
    {
        let (_, err) = w.write(hdr[..])
        if err != nil {
            return err
        }
    }
    for s in f.spans {
        let b: [byte; 12] = ([byte; 12])::zero()
        le.put_uint64(b[..<8], s.offset as uint64)
        le.put_uint32(b[8..<12], s.data.length() as uint32)
        {
            let (_, err) = w.write(b[..])
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = w.write(s.data)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// read_sparse parses the on-disk format from r.
function read_sparse(r: io::Reader) -> (&SparseFile, Error) {
    let hdr: [byte; 12] = ([byte; 12])::zero()
    {
        let (_, err) = io::read_full(r, hdr[..])
        if err != nil {
            return (nil, err)
        }
    }
    let mutable f = &SparseFile { size: le.uint64(hdr[..<8]) as int64 }
    let n = le.uint32(hdr[8..<12])
    if n > 1 << 20 {
        return (nil, fmt::errorf("sparseFile: implausible span count %d", n))
    }
    f.spans = ([SparseSpan])::with_length(n)
    for i in 0..<f.spans.length() {
        let b: [byte; 12] = ([byte; 12])::zero()
        {
            let (_, err) = io::read_full(r, b[..])
            if err != nil {
                return (nil, err)
            }
        }
        f.spans[i].offset = le.uint64(b[..<8]) as int64
        let sz = le.uint32(b[8..<12])
        f.spans[i].data = ([byte])::with_length(sz)
        {
            let (_, err) = io::read_full(r, f.spans[i].data)
            if err != nil {
                return (nil, err)
            }
        }
    }
    if not slices::is_sorted_func(f.spans, function(a: SparseSpan, b: SparseSpan) -> integer {
        return cmp::compare(a.offset, b.offset)
    }) {
        return (nil, errors::new("sparseFile: spans not sorted"))
    }
    return (f, nil)
}

// read_sparse_file reads a sparse file from path. The file is expected to be
// gzip-compressed; the outer gzip wrap shrinks goldens that contain non-zero
// compressed bodies (e.g., the deflate-zeros entries) by 100x because
// deflate-of-zeros is highly repetitive. Small Store goldens benefit too:
// gzip's header overhead is ~30 bytes, well under the bytes saved on a 4 KB
// sparse representation.
function read_sparse_file(path: string) -> (&SparseFile, Error) {
    let (mutable f, mutable err) = os::open(path)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let mutable zr: &gzip::Reader = nil
    (zr, err) = gzip::new_reader(f)
    if err != nil {
        return (nil, err)
    }
    defer zr.close()
    return read_sparse(zr)
}

// is_all_zero reports whether every byte in b is 0.
function is_all_zero(b: [byte]) -> boolean {
    for c in b {
        if c != 0 {
            return false
        }
    }
    return true
}

// SparseBuffer accumulates writes into a `SparseFile`, dropping any
// chunkSize-byte chunk that is all-zero. This makes capturing the result
// of pushing multi-GiB streams of zeros through the writer almost free —
// the only bytes that end up retained are the LFHs, the Central
// Directory, the EOCD records, and any non-zero compressed body.
struct SparseBuffer {
    f: SparseFile,
    cur: &SparseSpan,
}

export function (mutable t: &SparseBuffer).write(mutable p: [byte]) -> (integer, Error) {
    let n = p.length()
    while p.length() > 0 {
        let mutable k = p.length()
        if k > SPARSE_CHUNK {
            k = SPARSE_CHUNK
        }
        let chunk = p[..<k]
        if is_all_zero(chunk) {
            t.cur = nil
        } else {
            if t.cur == nil {
                t.f.spans = t.f.spans.appending(SparseSpan { offset: t.f.size })
                t.cur = &t.f.spans[t.f.spans.length() - 1]
            }
            t.cur.data = t.cur.data.extend(chunk)
        }
        t.f.size += k as int64
        p = p[k..]
    }
    return (n, nil)
}
