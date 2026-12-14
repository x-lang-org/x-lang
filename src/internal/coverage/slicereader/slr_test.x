// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/slicereader/slr_test.go
module slicereader

import encoding.binary
import io
import testing

export function test_slice_reader(mutable t: &testing::T) {
    let mutable b = []
    let mutable bt = ([byte])::with_length(4)
    let e32 = 1030507 as uint32
    binary::little_endian.put_uint32(bt, e32)
    b = b.extend(bt)
    bt = ([byte])::with_length(8)
    let e64 = 907050301 as uint64
    binary::little_endian.put_uint64(bt, e64)
    b = b.extend(bt)
    b = append_uleb128(b, e32 as uint)
    b = append_uleb128(b, e64 as uint)
    b = append_uleb128(b, 6)
    let s1 = "foobar"
    let s1b = s1 as [byte]
    b = b.extend(s1b)
    b = append_uleb128(b, 9)
    let s2 = "bazbasher"
    let s2b = s2 as [byte]
    b = b.extend(s2b)
    let read_str = function(mutable slr: &Reader) -> string {
        let len = slr.read_uleb128()
        return slr.read_string(len as int64)
    }
    {
        let mutable i = 0
        while i < 2 {
            let mutable slr = new_reader(b, i == 0)
            let mutable g32 = slr.read_uint32()
            if g32 != e32 {
                t.common.fatalf("slr.ReadUint32() got %d want %d", g32, e32)
            }
            let mutable g64 = slr.read_uint64()
            if g64 != e64 {
                t.common.fatalf("slr.ReadUint64() got %d want %d", g64, e64)
            }
            g32 = slr.read_uleb128() as uint32
            if g32 != e32 {
                t.common.fatalf("slr.ReadULEB128() got %d want %d", g32, e32)
            }
            g64 = slr.read_uleb128()
            if g64 != e64 {
                t.common.fatalf("slr.ReadULEB128() got %d want %d", g64, e64)
            }
            let gs1 = read_str(slr)
            if gs1 != s1 {
                t.common.fatalf("readStr got %s want %s", gs1, s1)
            }
            let gs2 = read_str(slr)
            if gs2 != s2 {
                t.common.fatalf("readStr got %s want %s", gs2, s2)
            }
            {
                let (_, err) = slr.seek(4, io::SEEK_START)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let off = slr.offset()
            if off != 4 {
                t.common.fatalf("Offset() returned %d wanted 4", off)
            }
            g64 = slr.read_uint64()
            if g64 != e64 {
                t.common.fatalf("post-seek slr.ReadUint64() got %d want %d", g64, e64)
            }
            i += 1
        }
    }
}

function append_uleb128(mutable b: [byte], mutable v: uint) -> [byte] {
    loop {
        let mutable c = (v & 0x7f) as uint8
        v >>= 7
        if v != 0 {
            c |= 0x80
        }
        b = b.appending(c)
        if c & 0x80 == 0 {
            break
        }
    }
    return b
}
