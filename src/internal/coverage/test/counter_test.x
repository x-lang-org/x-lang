// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/test/counter_test.go
module test

import fmt
import internal.coverage
import internal.coverage.decodecounter
import internal.coverage.encodecounter
import io
import os
import path.filepath
import testing

struct CtrVis {
    funcs: [decodecounter::FuncPayload],
}

export function (v: &CtrVis).visit_funcs(f: encodecounter::CounterVisitorFn) -> Error {
    for fn in v.funcs {
        {
            let err = f(fn.pkg_idx, fn.func_idx, fn.counters)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function mkfunc(p: uint32, f: uint32, c: [uint32]) -> decodecounter::FuncPayload {
    return decodecounter::FuncPayload { pkg_idx: p, func_idx: f, counters: c }
}

export function test_counter_data_writer_reader(mutable t: &testing::T) {
    let flavors: [coverage::CounterFlavor] = [coverage::CTR_RAW, coverage::CTR_U_LEB128]
    let is_dead = function(fp: decodecounter::FuncPayload) -> boolean {
        for v in fp.counters {
            if v != 0 {
                return false
            }
        }
        return true
    }
    let funcs: [decodecounter::FuncPayload] = [mkfunc(0, 0, [13, 14, 15]), mkfunc(0, 1, [16, 17]), mkfunc(1, 0, [18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 976543, 7])]
    let write_visitor = &CtrVis { funcs: funcs }
    for (kf, flav) in flavors {
        t.common.logf("testing flavor %d\n", flav)
        let d = t.common.temp_dir()
        let cfpath = filepath::join(d, fmt::sprintf("covcounters.hash.0.%d", kf))
        let (mutable of, mutable err) = os::open_file(cfpath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o666)
        if err != nil {
            t.common.fatalf("opening covcounters: %v", err)
        }
        let mutable cdfw = encodecounter::new_coverage_data_writer(of, flav)
        if cdfw == nil {
            t.common.fatalf("NewCoverageDataWriter failed")
        }
        let final_hash: [byte; 16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0]
        let args = { "argc": "3", "argv0": "arg0", "argv1": "arg1", "argv2": "arg_________2" }
        {
            let err = cdfw.write(final_hash, args, write_visitor)
            if err != nil {
                t.common.fatalf("counter file Write failed: %v", err)
            }
        }
        {
            let err = of.close()
            if err != nil {
                t.common.fatalf("closing covcounters: %v", err)
            }
        }
        cdfw = nil
        let mutable cdr: &decodecounter::CounterDataReader = nil
        let mutable inf: &os::File = nil
        (inf, err) = os::open(cfpath)
        defer function() {
            {
                let err = inf.close()
                if err != nil {
                    t.common.fatalf("close failed with: %v", err)
                }
            }
        }()
        if err != nil {
            t.common.fatalf("reopening covcounters file: %v", err)
        }
        {
            (cdr, err) = decodecounter::new_counter_data_reader(cfpath, inf)
            if err != nil {
                t.common.fatalf("opening covcounters for read: %v", err)
            }
        }
        let decoded_args = cdr.os_args()
        let a_want = "[arg0 arg1 arg_________2]"
        let a_got = fmt::sprintf("%+v", decoded_args)
        if a_want != a_got {
            t.common.errorf("reading decoded args, got %s want %s", a_got, a_want)
        }
        for i in 0..<funcs.length() {
            if is_dead(funcs[i]) {
                continue
            }
            let mutable fp = decodecounter::FuncPayload {}
            {
                let (ok, err) = cdr.next_func(&fp)
                if err != nil {
                    t.common.fatalf("reading func %d: %v", i, err)
                } else if not ok {
                    t.common.fatalf("reading func %d: bad return", i)
                }
            }
            let got = fmt::sprintf("%+v", fp)
            let want = fmt::sprintf("%+v", funcs[i])
            if got != want {
                t.common.errorf("cdr.NextFunc iter %d\ngot  %+v\nwant %+v", i, got, want)
            }
        }
        let mutable dummy = decodecounter::FuncPayload {}
        {
            let (ok, err) = cdr.next_func(&dummy)
            if err != nil {
                t.common.fatalf("reading func after loop: %v", err)
            } else if ok {
                t.common.fatalf("reading func after loop: expected EOF")
            }
        }
    }
}

export function test_counter_data_append_segment(mutable t: &testing::T) {
    let d = t.common.temp_dir()
    let cfpath = filepath::join(d, "covcounters.hash2.0")
    let (mutable of, mutable err) = os::open_file(cfpath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o666)
    if err != nil {
        t.common.fatalf("opening covcounters: %v", err)
    }
    const NUM_SEGMENTS = 2
    let mutable args = { "argc": "1", "argv0": "prog.exe" }
    let mutable allfuncs = []
    let mutable ctrs = []
    let mutable q = 0 as uint32
    let mutable cdfw: &encodecounter::CoverageDataWriter = nil
    {
        let mutable idx = 0
        while idx < NUM_SEGMENTS {
            args[fmt::sprintf("seg%d", idx)] = "x"
            q += 7
            ctrs = ctrs.appending(q)
            let mutable funcs = []
            {
                let mutable k = 0
                while k < idx + 1 {
                    let c = ([uint32])::with_length(ctrs.length())
                    c.copy_from(ctrs)
                    funcs = funcs.appending(mkfunc(idx as uint32, k as uint32, c))
                    k += 1
                }
            }
            allfuncs = allfuncs.appending(funcs)
            let write_visitor = &CtrVis { funcs: funcs }
            if idx == 0 {
                cdfw = encodecounter::new_coverage_data_writer(of, coverage::CTR_RAW)
                if cdfw == nil {
                    t.common.fatalf("NewCoverageDataWriter failed")
                }
                let final_hash: [byte; 16] = [1, 2]
                {
                    let err = cdfw.write(final_hash, args, write_visitor)
                    if err != nil {
                        t.common.fatalf("counter file Write failed: %v", err)
                    }
                }
            } else {
                {
                    let err = cdfw.append_segment(args, write_visitor)
                    if err != nil {
                        t.common.fatalf("counter file AppendSegment failed: %v", err)
                    }
                }
            }
            idx += 1
        }
    }
    {
        let err = of.close()
        if err != nil {
            t.common.fatalf("closing covcounters: %v", err)
        }
    }
    let mutable cdr: &decodecounter::CounterDataReader = nil
    let mutable inf: &os::File = nil
    (inf, err) = os::open(cfpath)
    defer function() {
        {
            let err = inf.close()
            if err != nil {
                t.common.fatalf("close failed with: %v", err)
            }
        }
    }()
    if err != nil {
        t.common.fatalf("reopening covcounters file: %v", err)
    }
    {
        (cdr, err) = decodecounter::new_counter_data_reader(cfpath, inf)
        if err != nil {
            t.common.fatalf("opening covcounters for read: %v", err)
        }
    }
    let ns = cdr.num_segments()
    if ns != NUM_SEGMENTS {
        t.common.fatalf("got %d segments want %d", ns, NUM_SEGMENTS)
    }
    if allfuncs.length() != NUM_SEGMENTS {
        t.common.fatalf("expected %d got %d", NUM_SEGMENTS, allfuncs.length())
    }
    {
        let mutable sidx = 0
        while sidx < ns as integer {
            {
                let (off, err) = inf.seek(0, io::SEEK_CURRENT)
                if err != nil {
                    t.common.fatalf("Seek failed: %v", err)
                } else {
                    t.common.logf("sidx=%d off=%d\n", sidx, off)
                }
            }
            if sidx != 0 {
                {
                    let (ok, err) = cdr.begin_next_segment()
                    if err != nil {
                        t.common.fatalf("BeginNextSegment failed: %v", err)
                    } else if not ok {
                        t.common.fatalf("BeginNextSegment return %v on iter %d", ok, sidx)
                    }
                }
            }
            let funcs = allfuncs[sidx]
            for i in 0..<funcs.length() {
                let mutable fp = decodecounter::FuncPayload {}
                {
                    let (ok, err) = cdr.next_func(&fp)
                    if err != nil {
                        t.common.fatalf("reading func %d: %v", i, err)
                    } else if not ok {
                        t.common.fatalf("reading func %d: bad return", i)
                    }
                }
                let got = fmt::sprintf("%+v", fp)
                let want = fmt::sprintf("%+v", funcs[i])
                if got != want {
                    t.common.errorf("cdr.NextFunc iter %d\ngot  %+v\nwant %+v", i, got, want)
                }
            }
            sidx += 1
        }
    }
}
