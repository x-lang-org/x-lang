// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/cmerge/merge.go
module cmerge

import fmt
import internal.coverage
import math

export type ModeMergePolicy = uint8

export const MODE_MERGE_STRICT: ModeMergePolicy = 0

export const MODE_MERGE_RELAXED: ModeMergePolicy = 1

// Merger provides state and methods to help manage the process of
// merging together coverage counter data for a given function, for
// tools that need to implicitly merge counter as they read multiple
// coverage counter data files.
export struct Merger {
    cmode: coverage::CounterMode,
    cgran: coverage::CounterGranularity,
    policy: ModeMergePolicy,
    overflow: boolean,
}

export function (mutable cm: &Merger).set_mode_merge_policy(policy: ModeMergePolicy) {
    cm.policy = policy
}

// Merger.merge_counters takes the counter values in 'src' and merges them
// into 'dst' according to the correct counter mode.
export function (mutable m: &Merger).merge_counters(mutable dst: [uint32], src: [uint32]) -> (Error, boolean) {
    if src.length() != dst.length() {
        return (fmt::errorf("merging counters: len(dst)=%d len(src)=%d", dst.length(), src.length()), false)
    }
    if m.cmode == coverage::CTR_MODE_SET {
        {
            let mutable i = 0
            while i < src.length() {
                if src[i] != 0 {
                    dst[i] = 1
                }
                i += 1
            }
        }
    } else {
        {
            let mutable i = 0
            while i < src.length() {
                dst[i] = m.saturating_add(dst[i], src[i])
                i += 1
            }
        }
    }
    let ovf = m.overflow
    m.overflow = false
    return (nil, ovf)
}

// Merger.saturating_add does a saturating addition of 'dst' and 'src',
// returning added value or math.MaxUint32 if there is an overflow.
// Overflows are recorded in case the client needs to track them.
export function (mutable m: &Merger).saturating_add(dst: uint32, src: uint32) -> uint32 {
    let (result, overflow) = saturating_add(dst, src)
    if overflow {
        m.overflow = true
    }
    return result
}

// saturating_add does a saturating addition of 'dst' and 'src',
// returning added value or math.MaxUint32 plus an overflow flag.
export function saturating_add(dst: uint32, src: uint32) -> (uint32, boolean) {
    let d = dst as uint64
    let s = src as uint64
    let mutable sum = d + s
    let mutable overflow = false
    if sum as uint32 as uint64 != sum {
        overflow = true
        sum = math::MAX_UINT32
    }
    return (sum as uint32, overflow)
}

// Merger.set_mode_and_granularity records the counter mode and granularity for
// the current merge. In the specific case of merging across coverage
// data files from different binaries, where we're combining data from
// more than one meta-data file, we need to check for and resolve
// mode/granularity clashes.
export function (mutable cm: &Merger).set_mode_and_granularity(mdf: string, cmode: coverage::CounterMode, cgran: coverage::CounterGranularity) -> Error {
    if cm.cmode == coverage::CTR_MODE_INVALID {
        cm.cmode = cmode
        cm.cgran = cgran
    } else {
        if cm.cgran != cgran {
            return fmt::errorf("counter granularity clash while reading meta-data file %s: previous file had %s, new file has %s", mdf, cm.cgran.string(), cgran.string())
        }
        if cm.cmode != cmode {
            if cm.policy == MODE_MERGE_STRICT {
                return fmt::errorf("counter mode clash while reading meta-data file %s: previous file had %s, new file has %s", mdf, cm.cmode.string(), cmode.string())
            }
            if cm.cmode < cmode {
                cm.cmode = cmode
            }
        }
    }
    return nil
}

export function (mutable cm: &Merger).reset_mode_and_granularity() {
    cm.cmode = coverage::CTR_MODE_INVALID
    cm.cgran = coverage::CTR_GRANULARITY_INVALID
    cm.overflow = false
}

export function (cm: &Merger).mode() -> coverage::CounterMode {
    return cm.cmode
}

export function (cm: &Merger).granularity() -> coverage::CounterGranularity {
    return cm.cgran
}
