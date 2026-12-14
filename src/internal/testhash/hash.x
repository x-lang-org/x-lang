// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/testhash/hash.go
module testhash

import bytes
import hash
import io
import math.rand
import testing
import time

export type MakeHash = () -> hash::Hash

// test_hash performs a set of tests on hash.Hash implementations, checking the
// documented requirements of Write, Sum, Reset, Size, and BlockSize.
export function test_hash(mutable t: &testing::T, mh: MakeHash) {
    test_hash_without_clone(t, mh)
    t.run("Clone", function(mutable t: &testing::T) {
        let (h, ok) = try_as<hash::Cloner>(mh())
        if not ok {
            t.common.fatalf("%T does not implement hash.Cloner", mh)
        }
        let (h3, mutable err) = h.clone()
        if err != nil {
            t.common.fatalf("Clone failed: %v", err)
        }
        let prefix = "tmp" as [byte]
        write_to_hash(t, h, prefix)
        let mutable h2: hash::Cloner = nil
        (h2, err) = h.clone()
        if err != nil {
            t.common.fatalf("Clone failed: %v", err)
        }
        let prefix_sum = h.sum(nil)
        if not bytes::equal(prefix_sum, h2.sum(nil)) {
            t.common.fatalf("%T Clone results are inconsistent", h)
        }
        let suffix = "tmp2" as [byte]
        write_to_hash(t, h, suffix)
        write_to_hash(t, h3, prefix.extend(suffix))
        let composite_sum = h3.sum(nil)
        if not bytes::equal(h.sum(nil), composite_sum) {
            t.common.fatalf("%T Clone results are inconsistent", h)
        }
        if not bytes::equal(h2.sum(nil), prefix_sum) {
            t.common.fatalf("%T Clone results are inconsistent", h)
        }
        write_to_hash(t, h2, suffix)
        if not bytes::equal(h.sum(nil), composite_sum) {
            t.common.fatalf("%T Clone results are inconsistent", h)
        }
        if not bytes::equal(h2.sum(nil), composite_sum) {
            t.common.fatalf("%T Clone results are inconsistent", h)
        }
    })
}

export function test_hash_without_clone(mutable t: &testing::T, mh: MakeHash) {
    t.run("SumAppend", function(mutable t: &testing::T) {
        let h = mh()
        let rng = new_rand_reader(t)
        let empty_buff = "" as [byte]
        let short_buff = "a" as [byte]
        let long_buff = ([byte])::with_length(h.block_size() + 1)
        rng.read(long_buff)
        let prefixes: [[byte]] = [nil, empty_buff, short_buff, long_buff]
        for prefix in prefixes {
            h.reset()
            let sum = get_sum(t, h, prefix)
            if not bytes::equal(sum[..<prefix.length()], prefix) {
                t.common.errorf("Sum alters passed buffer instead of appending; got %x, want %x", sum[..<prefix.length()], prefix)
            }
            {
                let expected_sum = get_sum(t, h, nil)
                if not bytes::equal(sum[prefix.length()..], expected_sum) {
                    t.common.errorf("Sum behavior affected by data in the input buffer; got %x, want %x", sum[prefix.length()..], expected_sum)
                }
            }
            {
                let got = sum.length() - prefix.length()
                let want = h.size()
                if got != want {
                    t.common.errorf("Sum appends number of bytes != Size; got %v , want %v", got, want)
                }
            }
        }
    })
    t.run("WriteWithoutError", function(t: &testing::T) {
        let h = mh()
        let rng = new_rand_reader(t)
        let empty_slice = "" as [byte]
        let short_slice = "a" as [byte]
        let long_slice = ([byte])::with_length(h.block_size() + 1)
        rng.read(long_slice)
        let slices: [[byte]] = [empty_slice, short_slice, long_slice]
        for slice in slices {
            write_to_hash(t, h, slice)
        }
    })
    t.run("ResetState", function(mutable t: &testing::T) {
        let h = mh()
        let rng = new_rand_reader(t)
        let empty_sum = get_sum(t, h, nil)
        let write_ex = ([byte])::with_length(h.block_size())
        rng.read(write_ex)
        write_to_hash(t, h, write_ex)
        h.reset()
        let reset_sum = get_sum(t, h, nil)
        if not bytes::equal(empty_sum, reset_sum) {
            t.common.errorf("Reset hash yields different Sum than new hash; got %x, want %x", empty_sum, reset_sum)
        }
    })
    t.run("OutOfBoundsRead", function(mutable t: &testing::T) {
        let h = mh()
        let block_size = h.block_size()
        let rng = new_rand_reader(t)
        let msg = ([byte])::with_length(block_size)
        rng.read(msg)
        write_to_hash(t, h, msg)
        let expected_digest = get_sum(t, h, nil)
        h.reset()
        let buff = ([byte])::with_length(block_size * 3)
        let end_of_prefix = block_size
        let start_of_suffix = block_size * 2
        buff[end_of_prefix..<start_of_suffix].copy_from(msg)
        rng.read(buff[..<end_of_prefix])
        rng.read(buff[start_of_suffix..])
        write_to_hash(t, h, buff[end_of_prefix..<start_of_suffix])
        let test_digest = get_sum(t, h, nil)
        if not bytes::equal(test_digest, expected_digest) {
            t.common.errorf("Write affected by data outside of input slice bounds; got %x, want %x", test_digest, expected_digest)
        }
    })
    t.run("StatefulWrite", function(mutable t: &testing::T) {
        let h = mh()
        let rng = new_rand_reader(t)
        let prefix = ([byte])::with_length(h.block_size())
        let suffix = ([byte])::with_length(h.block_size())
        rng.read(prefix)
        rng.read(suffix)
        write_to_hash(t, h, prefix)
        write_to_hash(t, h, suffix)
        let serial_sum = get_sum(t, h, nil)
        h.reset()
        write_to_hash(t, h, prefix.extend(suffix))
        let composite_sum = get_sum(t, h, nil)
        if not bytes::equal(composite_sum, serial_sum) {
            t.common.errorf("two successive Write calls resulted in a different Sum than a single one; got %x, want %x", composite_sum, serial_sum)
        }
    })
}

// Helper function for writing. Verifies that Write does not error.
function write_to_hash(mutable t: &testing::T, h: hash::Hash, p: [byte]) {
    t.common.helper()
    let before = ([byte])::with_length(p.length())
    before.copy_from(p)
    let (n, err) = h.write(p)
    if err != nil or n != p.length() {
        t.common.errorf("Write returned error; got (%v, %v), want (nil, %v)", err, n, p.length())
    }
    if not bytes::equal(p, before) {
        t.common.errorf("Write modified input slice; got %x, want %x", p, before)
    }
}

// Helper function for getting Sum. Checks that Sum doesn't change hash state.
function get_sum(mutable t: &testing::T, h: hash::Hash, buff: [byte]) -> [byte] {
    t.common.helper()
    let test_buff = ([byte])::with_length(buff.length())
    test_buff.copy_from(buff)
    let sum = h.sum(buff)
    let test_sum = h.sum(test_buff)
    if not bytes::equal(sum, test_sum) {
        t.common.errorf("successive calls to Sum yield different results; got %x, want %x", sum, test_sum)
    }
    return sum
}

function new_rand_reader(mutable t: &testing::T) -> io::Reader {
    let seed = time::now().unix_nano()
    t.common.logf("Deterministic RNG seed: 0x%x", seed)
    return rand::new(rand::new_source(seed))
}
