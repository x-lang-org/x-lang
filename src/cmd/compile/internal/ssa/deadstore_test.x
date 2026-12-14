// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/deadstore_test.go
module ssa

import cmd.compile.internal.types
import cmd.internal.src
import fmt
import sort
import testing
import unsafe as _

//go:linkname test_dead_store cmd/compile/internal/ssa.TestDeadStore
export function test_dead_store(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    t.logf("PTRTYPE %v", ptr_type)
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, c.config.types.bool, 1, nil), valu("addr1", OP_ADDR, ptr_type, 0, nil, "sb"), valu("addr2", OP_ADDR, ptr_type, 0, nil, "sb"), valu("addr3", OP_ADDR, ptr_type, 0, nil, "sb"), valu("zero1", OP_ZERO, types::type_mem, 1, c.config.types.bool, "addr3", "start"), valu("store1", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr1", "v", "zero1"), valu("store2", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr2", "v", "store1"), valu("store3", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr1", "v", "store2"), valu("store4", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr3", "v", "store3"), goto("exit")), bloc("exit", exit("store3")))
    check_func(fun.f)
    dse(fun.f)
    check_func(fun.f)
    let v1 = fun.values["store1"]
    if v1.op != OP_COPY {
        t.errorf("dead store not removed")
    }
    let v2 = fun.values["zero1"]
    if v2.op != OP_COPY {
        t.errorf("dead store (zero) not removed")
    }
}

//go:linkname test_dead_store_phi cmd/compile/internal/ssa.TestDeadStorePhi
export function test_dead_store_phi(t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, c.config.types.bool, 1, nil), valu("addr", OP_ADDR, ptr_type, 0, nil, "sb"), goto("loop")), bloc("loop", valu("phi", OP_PHI, types::type_mem, 0, nil, "start", "store"), valu("store", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr", "v", "phi"), if_cond("v", "loop", "exit")), bloc("exit", exit("store")))
    check_func(fun.f)
    dse(fun.f)
    check_func(fun.f)
}

//go:linkname test_dead_store_types cmd/compile/internal/ssa.TestDeadStoreTypes
export function test_dead_store_types(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let t1 = c.config.types.u_int64.ptr_to()
    let t2 = c.config.types.u_int32.ptr_to()
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, c.config.types.bool, 1, nil), valu("addr1", OP_ADDR, t1, 0, nil, "sb"), valu("addr2", OP_ADDR, t2, 0, nil, "sb"), valu("store1", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr1", "v", "start"), valu("store2", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr2", "v", "store1"), goto("exit")), bloc("exit", exit("store2")))
    check_func(fun.f)
    cse(fun.f)
    dse(fun.f)
    check_func(fun.f)
    let v = fun.values["store1"]
    if v.op == OP_COPY {
        t.errorf("store %s incorrectly removed", v)
    }
}

//go:linkname test_dead_store_unsafe cmd/compile/internal/ssa.TestDeadStoreUnsafe
export function test_dead_store_unsafe(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.u_int64.ptr_to()
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, c.config.types.bool, 1, nil), valu("addr1", OP_ADDR, ptr_type, 0, nil, "sb"), valu("store1", OP_STORE, types::type_mem, 0, c.config.types.int64, "addr1", "v", "start"), valu("store2", OP_STORE, types::type_mem, 0, c.config.types.bool, "addr1", "v", "store1"), goto("exit")), bloc("exit", exit("store2")))
    check_func(fun.f)
    cse(fun.f)
    dse(fun.f)
    check_func(fun.f)
    let v = fun.values["store1"]
    if v.op == OP_COPY {
        t.errorf("store %s incorrectly removed", v)
    }
}

//go:linkname test_dead_store_small_struct_init cmd/compile/internal/ssa.TestDeadStoreSmallStructInit
export function test_dead_store_small_struct_init(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let typ = types::new_struct([types::new_field(src::no_x_pos, &types::Sym { name: "A" }, c.config.types.int), types::new_field(src::no_x_pos, &types::Sym { name: "B" }, c.config.types.int)])
    let name = c.temp(typ)
    let mutable fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("zero", OP_CONST64, c.config.types.int, 0, nil), valu("v6", OP_LOCAL_ADDR, ptr_type, 0, name, "sp", "start"), valu("v3", OP_OFF_PTR, ptr_type, 8, nil, "v6"), valu("v22", OP_OFF_PTR, ptr_type, 0, nil, "v6"), valu("zerostore1", OP_STORE, types::type_mem, 0, c.config.types.int, "v22", "zero", "start"), valu("zerostore2", OP_STORE, types::type_mem, 0, c.config.types.int, "v3", "zero", "zerostore1"), valu("v8", OP_LOCAL_ADDR, ptr_type, 0, name, "sp", "zerostore2"), valu("v23", OP_OFF_PTR, ptr_type, 8, nil, "v8"), valu("v25", OP_OFF_PTR, ptr_type, 0, nil, "v8"), valu("zerostore3", OP_STORE, types::type_mem, 0, c.config.types.int, "v25", "zero", "zerostore2"), valu("zerostore4", OP_STORE, types::type_mem, 0, c.config.types.int, "v23", "zero", "zerostore3"), goto("exit")), bloc("exit", exit("zerostore4")))
    fun.f.name = "smallstructinit"
    check_func(fun.f)
    cse(fun.f)
    dse(fun.f)
    check_func(fun.f)
    let v1 = fun.values["zerostore1"]
    if v1.op != OP_COPY {
        t.errorf("dead store not removed")
    }
    let v2 = fun.values["zerostore2"]
    if v2.op != OP_COPY {
        t.errorf("dead store not removed")
    }
}

//go:linkname test_dead_store_array_gap cmd/compile/internal/ssa.TestDeadStoreArrayGap
export function test_dead_store_array_gap(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr = c.config.types.byte_ptr
    let i64 = c.config.types.int64
    let typ = types::new_array(i64, 5)
    let tmp = c.temp(typ)
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("base", OP_LOCAL_ADDR, ptr, 0, tmp, "sp", "start"), valu("p0", OP_OFF_PTR, ptr, 0, nil, "base"), valu("p1", OP_OFF_PTR, ptr, 8, nil, "base"), valu("p2", OP_OFF_PTR, ptr, 16, nil, "base"), valu("p3", OP_OFF_PTR, ptr, 24, nil, "base"), valu("p4", OP_OFF_PTR, ptr, 32, nil, "base"), valu("one", OP_CONST64, i64, 1, nil), valu("seven", OP_CONST64, i64, 7, nil), valu("zero", OP_CONST64, i64, 0, nil), valu("mem0", OP_ZERO, types::type_mem, 40, typ, "base", "start"), valu("s0", OP_STORE, types::type_mem, 0, i64, "p0", "one", "mem0"), valu("s1", OP_STORE, types::type_mem, 0, i64, "p1", "seven", "s0"), valu("s2", OP_STORE, types::type_mem, 0, i64, "p3", "one", "s1"), valu("s3", OP_STORE, types::type_mem, 0, i64, "p4", "one", "s2"), valu("s4", OP_STORE, types::type_mem, 0, i64, "p2", "zero", "s3"), goto("exit")), bloc("exit", exit("s4")))
    check_func(fun.f)
    dse(fun.f)
    check_func(fun.f)
    {
        let op = fun.values["mem0"].op
        if op != OP_COPY {
            t.fatalf("dead Zero not removed: got %s, want OpCopy", op)
        }
    }
}

//go:linkname test_shadow_ranges cmd/compile/internal/ssa.TestShadowRanges
export function test_shadow_ranges(mutable t: &testing::T) {
    t.run("simple insert & contains", function(mutable t: &testing::T) {
        let mutable sr = ShadowRanges {}
        sr.add(10, 20)
        want_ranges(t, sr.ranges, [([uint16; 2]) { 10, 20 }])
        if not sr.contains(12, 18) or not sr.contains(10, 20) {
            t.fatalf("contains failed after simple add")
        }
        if sr.contains(9, 11) or sr.contains(11, 21) {
            t.fatalf("contains erroneously true for non-contained range")
        }
    })
    t.run("merge overlapping", function(mutable t: &testing::T) {
        let mutable sr = ShadowRanges {}
        sr.add(10, 20)
        sr.add(15, 25)
        want_ranges(t, sr.ranges, [([uint16; 2]) { 10, 25 }])
        if not sr.contains(13, 24) {
            t.fatalf("contains should be true after merge")
        }
    })
    t.run("merge touching boundary", function(t: &testing::T) {
        let mutable sr = ShadowRanges {}
        sr.add(100, 150)
        sr.add(150, 180)
        want_ranges(t, sr.ranges, [([uint16; 2]) { 100, 180 }])
    })
    t.run("union across several ranges", function(t: &testing::T) {
        let mutable sr = ShadowRanges {}
        sr.add(10, 20)
        sr.add(30, 40)
        sr.add(25, 35)
        want_ranges(t, sr.ranges, [([uint16; 2]) { 10, 20 }, ([uint16; 2]) { 25, 40 }])
        sr.add(5, 50)
        want_ranges(t, sr.ranges, [([uint16; 2]) { 5, 50 }])
    })
    t.run("disjoint intervals stay separate", function(mutable t: &testing::T) {
        let mutable sr = ShadowRanges {}
        sr.add(10, 20)
        sr.add(22, 30)
        want_ranges(t, sr.ranges, [([uint16; 2]) { 10, 20 }, ([uint16; 2]) { 22, 30 }])
        if sr.contains(15, 25) {
            t.fatalf("contains across two disjoint ranges should be false")
        }
    })
    t.run("large uint16 offsets still work", function(mutable t: &testing::T) {
        let mutable sr = ShadowRanges {}
        sr.add(40000, 45000)
        if not sr.contains(42000, 43000) {
            t.fatalf("contains failed for large uint16 values")
        }
    })
    t.run("out-of-bounds inserts ignored", function(t: &testing::T) {
        let mutable sr = ShadowRanges {}
        sr.add(10, 20)
        sr.add(-5, 5)
        sr.add(70000, 70010)
        want_ranges(t, sr.ranges, [([uint16; 2]) { 10, 20 }])
    })
}

//go:linkname sort_ranges cmd/compile/internal/ssa.sortRanges
// canonicalise order for comparisons
function sort_ranges(r: [ShadowRange]) {
    sort::slice(r, function(i: integer, j: integer) -> boolean {
        return r[i].lo < r[j].lo
    })
}

//go:linkname want_ranges cmd/compile/internal/ssa.wantRanges
// compare actual slice with expected pairs
function want_ranges(mutable t: &testing::T, got: [ShadowRange], want: [[uint16; 2]]) {
    t.helper()
    sort_ranges(got)
    if got.length() != want.length() {
        t.fatalf("len(ranges)=%d, want %d (got=%v)", got.length(), want.length(), got)
    }
    for (i, w) in want {
        if got[i].lo != w[0] or got[i].hi != w[1] {
            t.fatalf("range %d = [%d,%d], want [%d,%d] (full=%v)", i, got[i].lo, got[i].hi, w[0], w[1], got)
        }
    }
}

//go:linkname benchmark_dead_store cmd/compile/internal/ssa.BenchmarkDeadStore
export function benchmark_dead_store(b: &testing::B) {
    let mutable cfg = test_config(b)
    let ptr = cfg.config.types.byte_ptr
    let f = cfg.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, cfg.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, cfg.config.types.bool, 1, nil), valu("a1", OP_ADDR, ptr, 0, nil, "sb"), valu("a2", OP_ADDR, ptr, 0, nil, "sb"), valu("a3", OP_ADDR, ptr, 0, nil, "sb"), valu("z1", OP_ZERO, types::type_mem, 1, cfg.config.types.bool, "a3", "start"), valu("s1", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "a1", "v", "z1"), valu("s2", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "a2", "v", "s1"), valu("s3", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "a1", "v", "s2"), valu("s4", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "a3", "v", "s3"), goto("exit")), bloc("exit", exit("s3")))
    run_bench(b, function() {
        dse(f.f)
    })
}

//go:linkname benchmark_dead_store_phi cmd/compile/internal/ssa.BenchmarkDeadStorePhi
export function benchmark_dead_store_phi(b: &testing::B) {
    let mutable cfg = test_config(b)
    let ptr = cfg.config.types.byte_ptr
    let f = cfg.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, cfg.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, cfg.config.types.bool, 1, nil), valu("addr", OP_ADDR, ptr, 0, nil, "sb"), goto("loop")), bloc("loop", valu("phi", OP_PHI, types::type_mem, 0, nil, "start", "store"), valu("store", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "addr", "v", "phi"), if_cond("v", "loop", "exit")), bloc("exit", exit("store")))
    run_bench(b, function() {
        dse(f.f)
    })
}

//go:linkname benchmark_dead_store_types cmd/compile/internal/ssa.BenchmarkDeadStoreTypes
export function benchmark_dead_store_types(b: &testing::B) {
    let mutable cfg = test_config(b)
    let t1 = cfg.config.types.u_int64.ptr_to()
    let t2 = cfg.config.types.u_int32.ptr_to()
    let f = cfg.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, cfg.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, cfg.config.types.bool, 1, nil), valu("a1", OP_ADDR, t1, 0, nil, "sb"), valu("a2", OP_ADDR, t2, 0, nil, "sb"), valu("s1", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "a1", "v", "start"), valu("s2", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "a2", "v", "s1"), goto("exit")), bloc("exit", exit("s2")))
    cse(f.f)
    run_bench(b, function() {
        dse(f.f)
    })
}

//go:linkname benchmark_dead_store_unsafe cmd/compile/internal/ssa.BenchmarkDeadStoreUnsafe
export function benchmark_dead_store_unsafe(b: &testing::B) {
    let mutable cfg = test_config(b)
    let ptr = cfg.config.types.u_int64.ptr_to()
    let f = cfg.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, cfg.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, cfg.config.types.bool, 1, nil), valu("a1", OP_ADDR, ptr, 0, nil, "sb"), valu("s1", OP_STORE, types::type_mem, 0, cfg.config.types.int64, "a1", "v", "start"), valu("s2", OP_STORE, types::type_mem, 0, cfg.config.types.bool, "a1", "v", "s1"), goto("exit")), bloc("exit", exit("s2")))
    cse(f.f)
    run_bench(b, function() {
        dse(f.f)
    })
}

//go:linkname benchmark_dead_store_small_struct_init cmd/compile/internal/ssa.BenchmarkDeadStoreSmallStructInit
export function benchmark_dead_store_small_struct_init(b: &testing::B) {
    let mutable cfg = test_config(b)
    let ptr = cfg.config.types.byte_ptr
    let typ = types::new_struct([types::new_field(src::no_x_pos, &types::Sym { name: "A" }, cfg.config.types.int), types::new_field(src::no_x_pos, &types::Sym { name: "B" }, cfg.config.types.int)])
    let tmp = cfg.temp(typ)
    let f = cfg.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sp", OP_SP, cfg.config.types.uintptr, 0, nil), valu("zero", OP_CONST64, cfg.config.types.int, 0, nil), valu("v6", OP_LOCAL_ADDR, ptr, 0, tmp, "sp", "start"), valu("v3", OP_OFF_PTR, ptr, 8, nil, "v6"), valu("v22", OP_OFF_PTR, ptr, 0, nil, "v6"), valu("s1", OP_STORE, types::type_mem, 0, cfg.config.types.int, "v22", "zero", "start"), valu("s2", OP_STORE, types::type_mem, 0, cfg.config.types.int, "v3", "zero", "s1"), valu("v8", OP_LOCAL_ADDR, ptr, 0, tmp, "sp", "s2"), valu("v23", OP_OFF_PTR, ptr, 8, nil, "v8"), valu("v25", OP_OFF_PTR, ptr, 0, nil, "v8"), valu("s3", OP_STORE, types::type_mem, 0, cfg.config.types.int, "v25", "zero", "s2"), valu("s4", OP_STORE, types::type_mem, 0, cfg.config.types.int, "v23", "zero", "s3"), goto("exit")), bloc("exit", exit("s4")))
    cse(f.f)
    run_bench(b, function() {
        dse(f.f)
    })
}

//go:linkname benchmark_dead_store_large_block cmd/compile/internal/ssa.BenchmarkDeadStoreLargeBlock
export function benchmark_dead_store_large_block(b: &testing::B) {
    const ADDR_COUNT = 128
    // first 7 are dead
    const STORES_PER_ADDR = 8
    let mutable cfg = test_config(b)
    let ptr_type = cfg.config.types.byte_ptr
    let bool_type = cfg.config.types.bool
    let mutable items: [any] = [valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, cfg.config.types.uintptr, 0, nil), valu("v", OP_CONST_BOOL, bool_type, 1, nil)]
    {
        let mutable i = 0
        while i < ADDR_COUNT {
            items = items.appending(valu(fmt::sprintf("addr%d", i), OP_ADDR, ptr_type, 0, nil, "sb"))
            i += 1
        }
    }
    let mutable prev = "start"
    {
        let mutable round = 0
        while round < STORES_PER_ADDR {
            {
                let mutable i = 0
                while i < ADDR_COUNT {
                    let store = fmt::sprintf("s_%03d_%d", i, round)
                    let addr = fmt::sprintf("addr%d", i)
                    items = items.appending(valu(store, OP_STORE, types::type_mem, 0, bool_type, addr, "v", prev))
                    prev = store
                    i += 1
                }
            }
            round += 1
        }
    }
    items = items.appending(goto("exit"))
    let entry_blk = bloc("entry", items...)
    let exit_blk = bloc("exit", exit(prev))
    let f = cfg.fun("stress", entry_blk, exit_blk)
    run_bench(b, function() {
        dse(f.f)
    })
}

//go:linkname run_bench cmd/compile/internal/ssa.runBench
function run_bench(mutable b: &testing::B, build: () -> unit) {
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            build()
            i += 1
        }
    }
}
