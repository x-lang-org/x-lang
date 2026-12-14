// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_test.go
module ld

import path.filepath
import runtime
import testing

// test_m_map ensures that we can actually mmap on every supported platform.
export function test_m_map(mutable t: &testing::T) {
    when runtime::GOOS is {
        "aix" | "darwin" | "ios" | "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" | "windows" => {
        }
        _ => {
            t.common.skip("unsupported OS")
        }
    }
    let dir = t.common.temp_dir()
    let filename = filepath::join(dir, "foo.out")
    let mutable ob = new_out_buf(nil)
    {
        let err = ob.open(filename)
        if err != nil {
            t.common.fatalf("error opening file: %v", err)
        }
    }
    defer ob.close()
    {
        let err = ob.mmap(1 << 20)
        if err != nil {
            t.common.errorf("error mmapping file %v", err)
        }
    }
    if not ob.is_mmapped() {
        t.common.errorf("should be mmapped")
    }
}

// test_write_loc ensures that the math surrounding writeLoc is correct.
export function test_write_loc(mutable t: &testing::T) {
    let tests: [struct { buf_len: integer, off: int64, heap_len: integer, len_to_write: int64, expected_heap_len: integer, write_pos: int64, address_in_heap: boolean }] = [struct { buf_len: integer, off: int64, heap_len: integer, len_to_write: int64, expected_heap_len: integer, write_pos: int64, address_in_heap: boolean } {
        buf_len: 100,
        off: 0,
        heap_len: 0,
        len_to_write: 100,
        expected_heap_len: 0,
        write_pos: 0,
        address_in_heap: false,
    }, struct { buf_len: integer, off: int64, heap_len: integer, len_to_write: int64, expected_heap_len: integer, write_pos: int64, address_in_heap: boolean } {
        buf_len: 100,
        off: 100,
        heap_len: 0,
        len_to_write: 100,
        expected_heap_len: 100,
        write_pos: 0,
        address_in_heap: true,
    }, struct { buf_len: integer, off: int64, heap_len: integer, len_to_write: int64, expected_heap_len: integer, write_pos: int64, address_in_heap: boolean } {
        buf_len: 10,
        off: 10,
        heap_len: 0,
        len_to_write: 100,
        expected_heap_len: 100,
        write_pos: 0,
        address_in_heap: true,
    }, struct { buf_len: integer, off: int64, heap_len: integer, len_to_write: int64, expected_heap_len: integer, write_pos: int64, address_in_heap: boolean } {
        buf_len: 10,
        off: 20,
        heap_len: 10,
        len_to_write: 100,
        expected_heap_len: 110,
        write_pos: 10,
        address_in_heap: true,
    }, struct { buf_len: integer, off: int64, heap_len: integer, len_to_write: int64, expected_heap_len: integer, write_pos: int64, address_in_heap: boolean } {
        buf_len: 0,
        off: 0,
        heap_len: 0,
        len_to_write: 100,
        expected_heap_len: 100,
        write_pos: 0,
        address_in_heap: true,
    }]
    for (i, test) in tests {
        let mutable ob = &OutBuf { buf: ([byte])::with_length(test.buf_len), off: test.off, heap: ([byte])::with_length(test.heap_len) }
        let (pos, mutable buf) = ob.write_loc(test.len_to_write)
        if pos != test.write_pos {
            t.common.errorf("[%d] position = %d, expected %d", i, pos, test.write_pos)
        }
        let mutable message = "mmapped area"
        let mutable expected = ob.buf
        if test.address_in_heap {
            message = "heap"
            expected = ob.heap
        }
        if &buf[0] != &expected[0] {
            t.common.errorf("[%d] expected position to be %q", i, message)
        }
        if ob.heap.length() != test.expected_heap_len {
            t.common.errorf("[%d] expected len(ob.heap) == %d, got %d", i, test.expected_heap_len, ob.heap.length())
        }
    }
}

export function test_is_mmapped(mutable t: &testing::T) {
    let tests: [struct { length: integer, expected: boolean }] = [struct { length: integer, expected: boolean } { length: 0, expected: false }, struct { length: integer, expected: boolean } { length: 1, expected: true }]
    for (i, test) in tests {
        let mutable ob = &OutBuf { buf: ([byte])::with_length(test.length) }
        {
            let v = ob.is_mmapped()
            if v != test.expected {
                t.common.errorf("[%d] isMmapped == %t, expected %t", i, v, test.expected)
            }
        }
    }
}
