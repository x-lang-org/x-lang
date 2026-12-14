// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/pipe.go
module quic

import sync

// A pipe is a byte buffer used in implementing streams.
// A pipe contains a window of stream data.
// Random access reads and writes are supported within the window.
// Writing past the end of the window extends it.
// Data may be discarded from the start of the pipe, advancing the window.
struct Pipe {
    start: int64,
    end: int64,
    head: &Pipebuf,
    tail: &Pipebuf,
}

struct Pipebuf {
    off: int64,
    b: [byte],
    next: &Pipebuf,
}

function (pb: &Pipebuf).end() -> int64 {
    return pb.off + (pb.b.length() as int64)
}

let mutable pipebuf_pool = sync::Pool { new: function() -> any {
    return &Pipebuf { b: ([byte])::with_length(4096) }
} }

function new_pipebuf() -> &Pipebuf {
    return assert_as<&Pipebuf>(pipebuf_pool.get())
}

function (mutable b: &Pipebuf).recycle() {
    b.off = 0
    b.next = nil
    pipebuf_pool.put(b)
}

// Pipe.write_at writes b.length() bytes to the pipe at offset off.
// Writes to offsets before p.start are discarded.
// Writes to offsets after p.end extend the pipe window.
function (mutable p: &Pipe).write_at(mutable b: [byte], mutable off: int64) {
    let end = off + (b.length() as int64)
    if end > p.end {
        p.end = end
    } else if end <= p.start {
        return
    }
    if off < p.start {
        let trim = p.start - off
        b = b[trim..]
        off = p.start
    }
    if p.head == nil {
        p.head = new_pipebuf()
        p.head.off = p.start
        p.tail = p.head
    }
    let mutable pb = p.head
    if off >= p.tail.off {
        pb = p.tail
    }
    loop {
        let pboff = off - pb.off
        if pboff < pb.b.length() as int64 {
            let n = pb.b[pboff..].copy_from(b)
            if n == b.length() {
                return
            }
            off += n as int64
            b = b[n..]
        }
        if pb.next == nil {
            pb.next = new_pipebuf()
            pb.next.off = pb.off + (pb.b.length() as int64)
            p.tail = pb.next
        }
        pb = pb.next
    }
}

// Pipe.copy copies b.length() bytes into b starting from off.
// The pipe must contain [off, off+b.length()).
function (mutable p: &Pipe).copy(off: int64, b: [byte]) {
    let mutable dst = b[..<0]
    p.read(off, b.length(), function(c: [byte]) -> Error {
        dst = dst.extend(c)
        return nil
    })
}

// Pipe.read calls f with the data in [off, off+n)
// The data may be provided sequentially across multiple calls to f.
// Note that read (unlike an io.Reader) does not consume the read data.
function (p: &Pipe).read(mutable off: int64, mutable n: integer, f: ([byte]) -> Error) -> Error {
    if off < p.start {
        panic("invalid read range")
    }
    {
        let mutable pb = p.head
        while pb != nil and n > 0 {
            if off >= pb.end() {
                pb = pb.next
                continue
            }
            let mutable b = pb.b[off - pb.off..]
            if b.length() > n {
                b = b[..<n]
            }
            off += b.length() as int64
            n -= b.length()
            {
                let err = f(b)
                if err != nil {
                    return err
                }
            }
            pb = pb.next
        }
    }
    if n > 0 {
        panic("invalid read range")
    }
    return nil
}

// Pipe.peek returns a reference to up to n bytes of internal data buffer, starting at p.start.
// The returned slice is valid until the next call to discardBefore.
// The length of the returned slice will be in the range [0,n].
function (p: &Pipe).peek(n: int64) -> [byte] {
    let pb = p.head
    if pb == nil {
        return nil
    }
    let b = pb.b[p.start - pb.off..]
    return b[..<min(b.length() as int64, n)]
}

// Pipe.available_buffer returns the available contiguous, allocated buffer space
// following the pipe window.
// This is used by the stream write fast path, which makes multiple writes into the pipe buffer
// without a lock, and then adjusts p.end at a later time with a lock held.
function (p: &Pipe).available_buffer() -> [byte] {
    if p.tail == nil {
        return nil
    }
    return p.tail.b[p.end - p.tail.off..]
}

// Pipe.discard_before discards all data prior to off.
function (mutable p: &Pipe).discard_before(off: int64) {
    while p.head != nil and p.head.end() < off {
        let mutable head = p.head
        p.head = p.head.next
        head.recycle()
    }
    if p.head == nil {
        p.tail = nil
    }
    p.start = off
    p.end = max(p.end, off)
}
