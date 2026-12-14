// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/xxhash_test.go
module zstd

import bytes
import os
import os.exec
import strconv
import testing

let xx_hash_tests: [struct { data: string, hash: uint64 }] = [struct { data: string, hash: uint64 } { data: "hello, world", hash: 0xb33a384e6d1b1242 }, struct { data: string, hash: uint64 } { data: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789$", hash: 0x1032d841e824f998 }]

export function test_xx_hash(mutable t: &testing::T) {
    let mutable xh = Xxhash64 {}
    for (i, test) in xx_hash_tests {
        xh.reset()
        xh.update(test.data as [byte])
        {
            let got = xh.digest()
            if got != test.hash {
                t.common.errorf("#%d: got %#x want %#x", i, got, test.hash)
            }
        }
    }
}

export function test_large_xx_hash(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping expensive test in short mode")
    }
    let (data, err) = os::read_file("../../testdata/Isaac.Newton-Opticks.txt")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable xh = Xxhash64 {}
    xh.reset()
    let mutable i = 0
    while i < data.length() {
        let mutable c = i % 4094 + 1
        if i + c > data.length() {
            c = data.length() - i
        }
        xh.update(data[i..<i + c])
        i += c
    }
    let got = xh.digest()
    let want = 0xf0dd39fd7e063f82 as uint64
    if got != want {
        t.common.errorf("got %#x want %#x", got, want)
    }
}

function find_xxhsum(t: testing::TB) -> string {
    let (xxhsum, err) = exec::look_path("xxhsum")
    if err != nil {
        t.skip("skipping because xxhsum not found")
    }
    return xxhsum
}

export function fuzz_xx_hash(mutable f: &testing::F) {
    let xxhsum = find_xxhsum(f)
    for test in xx_hash_tests {
        f.add(test.data as [byte])
    }
    f.add(bytes::repeat("abcdefghijklmnop" as [byte], 256))
    let mutable buf = bytes::Buffer {}
    {
        let mutable i = 0
        while i < 256 {
            buf.write_byte(i as byte)
            i += 1
        }
    }
    f.add(bytes::repeat(buf.bytes(), 64))
    f.add(big_data(f))
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        let mutable cmd = exec::command(xxhsum, "-H64")
        cmd.stdin = bytes::new_reader(b)
        let mutable hhsum_hash = bytes::Buffer {}
        cmd.stdout = &hhsum_hash
        {
            let err = cmd.run()
            if err != nil {
                t.common.fatalf("running hhsum failed: %v", err)
            }
        }
        let hh_hash_bytes = bytes::fields(bytes::trim_space(hhsum_hash.bytes()))[0]
        let (hh_hash, err) = strconv::parse_uint(hh_hash_bytes as string, 16, 64)
        if err != nil {
            t.common.fatalf("could not parse hash %q: %v", hh_hash_bytes, err)
        }
        let mutable xh = Xxhash64 {}
        xh.reset()
        xh.update(b)
        let go_hash = xh.digest()
        if go_hash != hh_hash {
            t.common.errorf("Go hash %#x != xxhsum hash %#x", go_hash, hh_hash)
        }
    })
}
