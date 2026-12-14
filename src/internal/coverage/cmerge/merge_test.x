// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/cmerge/merge_test.go
module cmerge_test

import fmt
import internal.coverage
import internal.coverage.cmerge
import testing

export function test_clash(mutable t: &testing::T) {
    let mutable m = &cmerge::Merger {}
    let mutable err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_SET, coverage::CTR_GRANULARITY_PER_BLOCK)
    if err != nil {
        t.common.fatalf("unexpected clash: %v", err)
    }
    err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_SET, coverage::CTR_GRANULARITY_PER_BLOCK)
    if err != nil {
        t.common.fatalf("unexpected clash: %v", err)
    }
    err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_COUNT, coverage::CTR_GRANULARITY_PER_BLOCK)
    if err == nil {
        t.common.fatalf("expected mode clash, not found")
    }
    err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_SET, coverage::CTR_GRANULARITY_PER_FUNC)
    if err == nil {
        t.common.fatalf("expected granularity clash, not found")
    }
    m.set_mode_merge_policy(cmerge::MODE_MERGE_RELAXED)
    err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_COUNT, coverage::CTR_GRANULARITY_PER_BLOCK)
    if err != nil {
        t.common.fatalf("unexpected clash: %v", err)
    }
    err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_SET, coverage::CTR_GRANULARITY_PER_BLOCK)
    if err != nil {
        t.common.fatalf("unexpected clash: %v", err)
    }
    err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_ATOMIC, coverage::CTR_GRANULARITY_PER_BLOCK)
    if err != nil {
        t.common.fatalf("unexpected clash: %v", err)
    }
    m.reset_mode_and_granularity()
    err = m.set_mode_and_granularity("mdf1.data", coverage::CTR_MODE_COUNT, coverage::CTR_GRANULARITY_PER_FUNC)
    if err != nil {
        t.common.fatalf("unexpected clash after reset: %v", err)
    }
}

export function test_basic(mutable t: &testing::T) {
    let scenarios: [struct { cmode: coverage::CounterMode, cgran: coverage::CounterGranularity, src: [uint32], dst: [uint32], res: [uint32], iters: integer, merr: boolean, overflow: boolean }] = [struct { cmode: coverage::CounterMode, cgran: coverage::CounterGranularity, src: [uint32], dst: [uint32], res: [uint32], iters: integer, merr: boolean, overflow: boolean } {
        cmode: coverage::CTR_MODE_SET,
        cgran: coverage::CTR_GRANULARITY_PER_BLOCK,
        src: [1, 0, 1],
        dst: [1, 1, 0],
        res: [1, 1, 1],
        iters: 2,
        overflow: false,
    }, struct { cmode: coverage::CounterMode, cgran: coverage::CounterGranularity, src: [uint32], dst: [uint32], res: [uint32], iters: integer, merr: boolean, overflow: boolean } {
        cmode: coverage::CTR_MODE_COUNT,
        cgran: coverage::CTR_GRANULARITY_PER_BLOCK,
        src: [1, 0, 3],
        dst: [5, 7, 0],
        res: [6, 7, 3],
        iters: 1,
        overflow: false,
    }, struct { cmode: coverage::CounterMode, cgran: coverage::CounterGranularity, src: [uint32], dst: [uint32], res: [uint32], iters: integer, merr: boolean, overflow: boolean } {
        cmode: coverage::CTR_MODE_COUNT,
        cgran: coverage::CTR_GRANULARITY_PER_BLOCK,
        src: [4294967200, 0, 3],
        dst: [4294967001, 7, 0],
        res: [4294967295, 7, 3],
        iters: 1,
        overflow: true,
    }]
    for (k, scenario) in scenarios {
        let mutable err: Error = nil
        let mutable ovf: boolean = false
        let mutable m = &cmerge::Merger {}
        let mdf = fmt::sprintf("file%d", k)
        err = m.set_mode_and_granularity(mdf, scenario.cmode, scenario.cgran)
        if err != nil {
            t.common.fatalf("case %d SetModeAndGranularity failed: %v", k, err)
        }
        {
            let mutable i = 0
            while i < scenario.iters {
                (err, ovf) = m.merge_counters(scenario.dst, scenario.src)
                if ovf != scenario.overflow {
                    t.common.fatalf("case %d overflow mismatch: got %v want %v", k, ovf, scenario.overflow)
                }
                if not scenario.merr and err != nil {
                    t.common.fatalf("case %d unexpected err %v", k, err)
                }
                if scenario.merr and err == nil {
                    t.common.fatalf("case %d expected err, not received", k)
                }
                for i in 0..<scenario.dst.length() {
                    if scenario.dst[i] != scenario.res[i] {
                        t.common.fatalf("case %d: bad merge at %d got %d want %d", k, i, scenario.dst[i], scenario.res[i])
                    }
                }
                i += 1
            }
        }
    }
}
