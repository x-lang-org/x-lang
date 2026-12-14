// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/zstd_test.go
module zstd

import bytes
import crypto.sha256
import fmt
import internal.race
import internal.testenv
import io
import os
import os.exec
import path.filepath
import strings
import sync
import testing

// tests holds some simple test cases, including some found by fuzzing.
let tests: [struct { name: string, uncompressed: string, compressed: string }] = [
    struct { name: string, uncompressed: string, compressed: string } { name: "hello", uncompressed: "hello, world\n", compressed: "\x28\xb5\x2f\xfd\x24\x0d\x69\x00\x00\x68\x65\x6c\x6c\x6f\x2c\x20\x77\x6f\x72\x6c\x64\x0a\x4c\x1f\xf9\xf1" },
    struct { name: string, uncompressed: string, compressed: string } { name: "ranges", uncompressed: "\xcc\x11\x00\x00\x00\x00\x00\x00\xd5\x13\x00\x00\x00\x00\x00\x00" + "\x1c\x14\x00\x00\x00\x00\x00\x00\x72\x14\x00\x00\x00\x00\x00\x00" + "\x9d\x14\x00\x00\x00\x00\x00\x00\xd5\x14\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\xfb\x12\x00\x00\x00\x00\x00\x00\x09\x13\x00\x00\x00\x00\x00\x00" + "\x0c\x13\x00\x00\x00\x00\x00\x00\xcb\x13\x00\x00\x00\x00\x00\x00" + "\x29\x14\x00\x00\x00\x00\x00\x00\x4e\x14\x00\x00\x00\x00\x00\x00" + "\x9d\x14\x00\x00\x00\x00\x00\x00\xd5\x14\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\xfb\x12\x00\x00\x00\x00\x00\x00\x09\x13\x00\x00\x00\x00\x00\x00" + "\x67\x13\x00\x00\x00\x00\x00\x00\xcb\x13\x00\x00\x00\x00\x00\x00" + "\x9d\x14\x00\x00\x00\x00\x00\x00\xd5\x14\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x5f\x0b\x00\x00\x00\x00\x00\x00\x6c\x0b\x00\x00\x00\x00\x00\x00" + "\x7d\x0b\x00\x00\x00\x00\x00\x00\x7e\x0c\x00\x00\x00\x00\x00\x00" + "\x38\x0f\x00\x00\x00\x00\x00\x00\x5c\x0f\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x83\x0c\x00\x00\x00\x00\x00\x00\xfa\x0c\x00\x00\x00\x00\x00\x00" + "\xfd\x0d\x00\x00\x00\x00\x00\x00\xef\x0e\x00\x00\x00\x00\x00\x00" + "\x14\x0f\x00\x00\x00\x00\x00\x00\x38\x0f\x00\x00\x00\x00\x00\x00" + "\x9f\x0f\x00\x00\x00\x00\x00\x00\xac\x0f\x00\x00\x00\x00\x00\x00" + "\xdb\x0f\x00\x00\x00\x00\x00\x00\xff\x0f\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\xfd\x0d\x00\x00\x00\x00\x00\x00\xd8\x0e\x00\x00\x00\x00\x00\x00" + "\x9f\x0f\x00\x00\x00\x00\x00\x00\xac\x0f\x00\x00\x00\x00\x00\x00" + "\xdb\x0f\x00\x00\x00\x00\x00\x00\xff\x0f\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\xfa\x0c\x00\x00\x00\x00\x00\x00\xea\x0d\x00\x00\x00\x00\x00\x00" + "\xef\x0e\x00\x00\x00\x00\x00\x00\x14\x0f\x00\x00\x00\x00\x00\x00" + "\x5c\x0f\x00\x00\x00\x00\x00\x00\x9f\x0f\x00\x00\x00\x00\x00\x00" + "\xac\x0f\x00\x00\x00\x00\x00\x00\xdb\x0f\x00\x00\x00\x00\x00\x00" + "\xff\x0f\x00\x00\x00\x00\x00\x00\x2c\x10\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x60\x11\x00\x00\x00\x00\x00\x00\xd1\x16\x00\x00\x00\x00\x00\x00" + "\x40\x0b\x00\x00\x00\x00\x00\x00\x2c\x10\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x7a\x00\x00\x00\x00\x00\x00\x00\xb6\x00\x00\x00\x00\x00\x00\x00" + "\x9f\x01\x00\x00\x00\x00\x00\x00\xa7\x01\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x7a\x00\x00\x00\x00\x00\x00\x00\xa9\x00\x00\x00\x00\x00\x00\x00" + "\x9f\x01\x00\x00\x00\x00\x00\x00\xa7\x01\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00", compressed: "\x28\xb5\x2f\xfd\x64\xa0\x01\x2d\x05\x00\xc4\x04\xcc\x11\x00\xd5" + "\x13\x00\x1c\x14\x00\x72\x9d\xd5\xfb\x12\x00\x09\x0c\x13\xcb\x13" + "\x29\x4e\x67\x5f\x0b\x6c\x0b\x7d\x0b\x7e\x0c\x38\x0f\x5c\x0f\x83" + "\x0c\xfa\x0c\xfd\x0d\xef\x0e\x14\x38\x9f\x0f\xac\x0f\xdb\x0f\xff" + "\x0f\xd8\x9f\xac\xdb\xff\xea\x5c\x2c\x10\x60\xd1\x16\x40\x0b\x7a" + "\x00\xb6\x00\x9f\x01\xa7\x01\xa9\x36\x20\xa0\x83\x14\x34\x63\x4a" + "\x21\x70\x8c\x07\x46\x03\x4e\x10\x62\x3c\x06\x4e\xc8\x8c\xb0\x32" + "\x2a\x59\xad\xb2\xf1\x02\x82\x7c\x33\xcb\x92\x6f\x32\x4f\x9b\xb0" + "\xa2\x30\xf0\xc0\x06\x1e\x98\x99\x2c\x06\x1e\xd8\xc0\x03\x56\xd8" + "\xc0\x03\x0f\x6c\xe0\x01\xf1\xf0\xee\x9a\xc6\xc8\x97\x99\xd1\x6c" + "\xb4\x21\x45\x3b\x10\xe4\x7b\x99\x4d\x8a\x36\x64\x5c\x77\x08\x02" + "\xcb\xe0\xce" },
    struct { name: string, uncompressed: string, compressed: string } { name: "fuzz1", uncompressed: "0\x00\x00\x00\x00\x000\x00\x00\x00\x00\x001\x00\x00\x00\x00\x000000", compressed: "(\xb5/\xfd\x04X\x8d\x00\x00P0\x000\x001\x000000\x03T\x02\x00\x01\x01m\xf9\xb7G" },
    struct { name: string, uncompressed: string, compressed: string } { name: "empty block", uncompressed: "", compressed: "\x28\xb5\x2f\xfd\x00\x00\x15\x00\x00\x00\x00" },
    struct { name: string, uncompressed: string, compressed: string } { name: "single skippable frame", uncompressed: "", compressed: "\x50\x2a\x4d\x18\x00\x00\x00\x00" },
    struct { name: string, uncompressed: string, compressed: string } { name: "two skippable frames", uncompressed: "", compressed: "\x50\x2a\x4d\x18\x00\x00\x00\x00" + "\x50\x2a\x4d\x18\x00\x00\x00\x00" }
]

export function test_samples(mutable t: &testing::T) {
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let r = new_reader(strings::new_reader(test.compressed))
            let (got, err) = io::read_all(r)
            if err != nil {
                t.common.fatal(err)
            }
            let gotstr = got as string
            if gotstr != test.uncompressed {
                t.common.errorf("got %q want %q", gotstr, test.uncompressed)
            }
        })
    }
}

export function test_reset(mutable t: &testing::T) {
    let mutable input = strings::new_reader("")
    let mutable r = new_reader(input)
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            input.reset(test.compressed)
            r.reset(input)
            let (got, err) = io::read_all(r)
            if err != nil {
                t.common.fatal(err)
            }
            let gotstr = got as string
            if gotstr != test.uncompressed {
                t.common.errorf("got %q want %q", gotstr, test.uncompressed)
            }
        })
    }
}

let mutable big_data_once = sync::Once {}

let mutable big_data_bytes: [byte] = nil

let mutable big_data_err: Error = nil

// big_data returns the contents of our large test file repeated multiple times.
function big_data(t: testing::TB) -> [byte] {
    big_data_once.do(function() {
        (big_data_bytes, big_data_err) = os::read_file("../../testdata/Isaac.Newton-Opticks.txt")
        if big_data_err == nil {
            big_data_bytes = bytes::repeat(big_data_bytes, 20)
        }
    })
    if big_data_err != nil {
        t.fatal(big_data_err)
    }
    return big_data_bytes
}

function find_zstd(t: testing::TB) -> string {
    let (zstd, err) = exec::look_path("zstd")
    if err != nil {
        t.skip("skipping because zstd not found")
    }
    return zstd
}

let mutable zstd_big_once = sync::Once {}

let mutable zstd_big_bytes: [byte] = nil

let mutable zstd_big_err: Error = nil

// zstd_big_data returns the compressed contents of our large test file.
// This will only run on Unix systems with zstd installed.
// That's OK as the package is GOOS-independent.
function zstd_big_data(t: testing::TB) -> [byte] {
    let input = big_data(t)
    let zstd = find_zstd(t)
    zstd_big_once.do(function() {
        let mutable cmd = exec::command(zstd, "-z")
        cmd.stdin = bytes::new_reader(input)
        let mutable compressed = bytes::Buffer {}
        cmd.stdout = &compressed
        cmd.stderr = os::stderr
        {
            let err = cmd.run()
            if err != nil {
                zstd_big_err = fmt::errorf("running zstd failed: %v", err)
                return
            }
        }
        zstd_big_bytes = compressed.bytes()
    })
    if zstd_big_err != nil {
        t.fatal(zstd_big_err)
    }
    return zstd_big_bytes
}

// Test decompressing a large file. We don't have a compressor,
// so this test only runs on systems with zstd installed.
export function test_large(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping expensive test in short mode")
    }
    let data = big_data(t)
    let compressed = zstd_big_data(t)
    t.common.logf("zstd compressed %d bytes to %d", data.length(), compressed.length())
    let r = new_reader(bytes::new_reader(compressed))
    let (got, err) = io::read_all(r)
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(got, data) {
        show_diffs(t, got, data)
    }
}

// show_diffs reports the first few differences in two [byte].
function show_diffs(mutable t: &testing::T, got: [byte], want: [byte]) {
    t.common.error("data mismatch")
    if got.length() != want.length() {
        t.common.errorf("got data length %d, want %d", got.length(), want.length())
    }
    let mutable diffs = 0
    for (i, b) in got {
        if i >= want.length() {
            break
        }
        if b != want[i] {
            diffs += 1
            if diffs > 20 {
                break
            }
            t.common.logf("%d: %#x != %#x", i, b, want[i])
        }
    }
}

export function test_alloc(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if race::ENABLED {
        t.common.skip("skipping allocation test under race detector")
    }
    let compressed = zstd_big_data(t)
    let mutable input = bytes::new_reader(compressed)
    let mutable r = new_reader(input)
    let c = testing::allocs_per_run(10, function() {
        input.reset(compressed)
        r.reset(input)
        io::copy(io::discard, r)
    })
    if c != 0 {
        t.common.errorf("got %v allocs, want 0", c)
    }
}

export function test_file_samples(mutable t: &testing::T) {
    let (samples, err) = os::read_dir("testdata")
    if err != nil {
        t.common.fatal(err)
    }
    for sample in samples {
        let name = sample.name()
        if not strings::has_suffix(name, ".zst") {
            continue
        }
        t.run(name, function(mutable t: &testing::T) {
            let (f, err) = os::open(filepath::join("testdata", name))
            if err != nil {
                t.common.fatal(err)
            }
            let r = new_reader(f)
            let h = sha256::new()
            {
                let (_, err) = io::copy(h, r)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let got = fmt::sprintf("%x", h.sum(nil))[..<8]
            let (want, _, _) = strings::cut(name, ".")
            if got != want {
                t.common.errorf("Wrong uncompressed content hash: got %s, want %s", got, want)
            }
        })
    }
}

export function test_reader_bad(mutable t: &testing::T) {
    for (i, s) in bad_strings {
        t.run(fmt::sprintf("badStrings#%d", i), function(mutable t: &testing::T) {
            let (_, err) = io::copy(io::discard, new_reader(strings::new_reader(s)))
            if err == nil {
                t.common.error("expected error")
            }
        })
    }
}

export function benchmark_large(mutable b: &testing::B) {
    b.stop_timer()
    b.report_allocs()
    let compressed = zstd_big_data(b)
    b.set_bytes(compressed.length() as int64)
    let mutable input = bytes::new_reader(compressed)
    let mutable r = new_reader(input)
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            input.reset(compressed)
            r.reset(input)
            io::copy(io::discard, r)
            i += 1
        }
    }
}
