// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/databuffer_test.go
module http2

import bytes
import fmt
import reflect
import strings
import testing

function fmt_data_chunk(chunk: [byte]) -> string {
    let mutable out = strings::Builder {}
    let mutable last: byte = 0
    let mutable count: integer = 0
    for c in chunk {
        if c != last {
            if count > 0 {
                out.write_string(fmt::sprintf(" x %d ", count))
                count = 0
            }
            out.write_string([c] as string)
            last = c
        }
        count += 1
    }
    if count > 0 {
        out.write_string(fmt::sprintf(" x %d", count))
    }
    return out.string()
}

function fmt_data_chunks(chunks: [[byte]]) -> string {
    let mutable out = strings::Builder {}
    for chunk in chunks {
        out.write_string(fmt::sprintf("{%q}", fmt_data_chunk(chunk)))
    }
    return out.string()
}

function test_data_buffer(mutable t: &testing::T, want_bytes: [byte], setup: (&testing::T) -> &DataBuffer) {
    for read_size in [1, 2, 1 * 1024, 32 * 1024] {
        t.run(fmt::sprintf("ReadSize=%d", read_size), function(mutable t: &testing::T) {
            let mutable b = setup(t)
            let buf = ([byte])::with_length(read_size)
            let mutable got_read = bytes::Buffer {}
            loop {
                let (n, err) = b.read(buf)
                got_read.write(buf[..<n])
                if err == err_read_empty {
                    break
                }
                if err != nil {
                    t.common.fatalf("error after %v bytes: %v", got_read.len(), err)
                }
            }
            {
                let got = got_read.bytes()
                let want = want_bytes
                if not bytes::equal(got, want) {
                    t.common.errorf("FinalRead=%q, want %q", fmt_data_chunk(got), fmt_data_chunk(want))
                }
            }
        })
    }
}

export function test_data_buffer_allocation(t: &testing::T) {
    let writes: [[byte]] = [
        bytes::repeat("a" as [byte], 1 * 1024 - 1), "a" as [byte],
        bytes::repeat("b" as [byte], 4 * 1024 - 1), "b" as [byte],
        bytes::repeat("c" as [byte], 8 * 1024 - 1), "c" as [byte],
        bytes::repeat("d" as [byte], 16 * 1024 - 1), "d" as [byte],
        bytes::repeat("e" as [byte], 32 * 1024)
    ]
    let mutable want_read = bytes::Buffer {}
    for p in writes {
        want_read.write(p)
    }
    test_data_buffer(t, want_read.bytes(), function(mutable t: &testing::T) -> &DataBuffer {
        let mutable b = &DataBuffer {}
        for p in writes {
            {
                let (n, err) = b.write(p)
                if n != p.length() or err != nil {
                    t.common.fatalf("Write(%q x %d)=%v,%v want %v,nil", p[..<1], p.length(), n, err, p.length())
                }
            }
        }
        let want: [[byte]] = [
            bytes::repeat("a" as [byte], 1 * 1024), bytes::repeat("b" as [byte], 4 * 1024),
            bytes::repeat("c" as [byte], 8 * 1024), bytes::repeat("d" as [byte], 16 * 1024),
            bytes::repeat("e" as [byte], 16 * 1024), bytes::repeat("e" as [byte], 16 * 1024)
        ]
        if not reflect::deep_equal(b.chunks, want) {
            t.common.errorf("dataBuffer.chunks\ngot:  %s\nwant: %s", fmt_data_chunks(b.chunks), fmt_data_chunks(want))
        }
        return b
    })
}

export function test_data_buffer_allocation_with_expected(t: &testing::T) {
    let writes: [[byte]] = [
        bytes::repeat("a" as [byte], 1 * 1024), bytes::repeat("b" as [byte], 14 * 1024),
        bytes::repeat("c" as [byte], 15 * 1024), bytes::repeat("d" as [byte], 2 * 1024),
        bytes::repeat("e" as [byte], 1 * 1024)
    ]
    let mutable want_read = bytes::Buffer {}
    for p in writes {
        want_read.write(p)
    }
    test_data_buffer(t, want_read.bytes(), function(mutable t: &testing::T) -> &DataBuffer {
        let mutable b = &DataBuffer { expected: 32 * 1024 }
        for p in writes {
            {
                let (n, err) = b.write(p)
                if n != p.length() or err != nil {
                    t.common.fatalf("Write(%q x %d)=%v,%v want %v,nil", p[..<1], p.length(), n, err, p.length())
                }
            }
        }
        let want: [[byte]] = [bytes::repeat("a" as [byte], 1 * 1024).extend(bytes::repeat("b" as [byte], 14 * 1024).extend(bytes::repeat("c" as [byte], 1 * 1024))), bytes::repeat("c" as [byte], 14 * 1024).extend(bytes::repeat("d" as [byte], 2 * 1024)), bytes::repeat("e" as [byte], 1 * 1024)]
        if not reflect::deep_equal(b.chunks, want) {
            t.common.errorf("dataBuffer.chunks\ngot:  %s\nwant: %s", fmt_data_chunks(b.chunks), fmt_data_chunks(want))
        }
        return b
    })
}

export function test_data_buffer_write_after_partial_read(t: &testing::T) {
    test_data_buffer(t, "cdxyz" as [byte], function(mutable t: &testing::T) -> &DataBuffer {
        let mutable b = &DataBuffer {}
        {
            let (n, err) = b.write("abcd" as [byte])
            if n != 4 or err != nil {
                t.common.fatalf("Write(\"abcd\")=%v,%v want 4,nil", n, err)
            }
        }
        let p = ([byte])::with_length(2)
        {
            let (n, err) = b.read(p)
            if n != 2 or err != nil or not bytes::equal(p, "ab" as [byte]) {
                t.common.fatalf("Read()=%q,%v,%v want \"ab\",2,nil", p, n, err)
            }
        }
        {
            let (n, err) = b.write("xyz" as [byte])
            if n != 3 or err != nil {
                t.common.fatalf("Write(\"xyz\")=%v,%v want 3,nil", n, err)
            }
        }
        return b
    })
}
