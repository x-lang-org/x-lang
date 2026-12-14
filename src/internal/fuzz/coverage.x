// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/coverage.go
module fuzz

import fmt
import math.bits

// reset_coverage sets all of the counters for each edge of the instrumented
// source code to 0.
export function reset_coverage() {
    let cov = coverage()
    cov.clear()
}

// snapshot_coverage copies the current counter values into coverageSnapshot,
// preserving them for later inspection. SnapshotCoverage also rounds each
// counter down to the nearest power of two. This lets the coordinator store
// multiple values for each counter by OR'ing them together.
export function snapshot_coverage() {
    let cov = coverage()
    for (i, b) in cov {
        coverage_snapshot[i] = pow2_table[b]
    }
}

// diff_coverage returns a set of bits set in snapshot but not in base.
// If there are no new bits set, diffCoverage returns nil.
function diff_coverage(base: [byte], snapshot: [byte]) -> [byte] {
    if base.length() != snapshot.length() {
        panic(fmt::sprintf("the number of coverage bits changed: before=%d, after=%d", base.length(), snapshot.length()))
    }
    let mutable found = false
    for i in 0..<snapshot.length() {
        if snapshot[i] & ~base[i] != 0 {
            found = true
            break
        }
    }
    if not found {
        return nil
    }
    let mutable diff = ([byte])::with_length(snapshot.length())
    for i in 0..<diff.length() {
        diff[i] = snapshot[i] & ~base[i]
    }
    return diff
}

// count_new_coverage_bits returns the number of bits set in snapshot that are not
// set in base.
function count_new_coverage_bits(base: [byte], snapshot: [byte]) -> integer {
    let mutable n = 0
    for i in 0..<snapshot.length() {
        n += bits::ones_count8(snapshot[i] & ~base[i])
    }
    return n
}

// is_coverage_subset returns true if all the base coverage bits are set in
// snapshot.
function is_coverage_subset(base: [byte], snapshot: [byte]) -> boolean {
    for (i, v) in base {
        if v & snapshot[i] != v {
            return false
        }
    }
    return true
}

// has_coverage_bit returns true if snapshot has at least one bit set that is
// also set in base.
function has_coverage_bit(base: [byte], snapshot: [byte]) -> boolean {
    for i in 0..<snapshot.length() {
        if snapshot[i] & base[i] != 0 {
            return true
        }
    }
    return false
}

function count_bits(cov: [byte]) -> integer {
    let mutable n = 0
    for c in cov {
        n += bits::ones_count8(c)
    }
    return n
}

let coverage_enabled = coverage().length() > 0

let mutable coverage_snapshot = ([byte])::with_length(coverage().length())

// counters and _ecounters mark the start and end, respectively, of where
// the 8-bit coverage counters reside in memory. They're known to cmd/link,
// which specially assigns their addresses for this purpose.
let mutable counters: [byte; 0] = ([byte; 0])::zero()

let mutable ecounters: [byte; 0] = ([byte; 0])::zero()

// lookup table for faster power of two rounding
let mutable pow2_table: [byte; 256] = ([byte; 256])::zero()

function init() {
    for i in 0..<pow2_table.length() {
        let mutable b = i as byte
        b |= b >> 1
        b |= b >> 2
        b |= b >> 4
        b -= b >> 1
        pow2_table[i] = b
    }
}
