// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/covdata/subtractintersect.go
module main

import flag
import fmt
import internal.coverage
import internal.coverage.decodecounter
import internal.coverage.decodemeta
import internal.coverage.pods
import os
import strings

// make_subtract_intersect_op creates a subtract or intersect operation.
// 'mode' here must be either "subtract" or "intersect".
function make_subtract_intersect_op(mode: string) -> CovOperation {
    outdirflag = flag::string_val("o", "", "Output directory to write")
    let s = &Sstate { mode: mode, mm: new_meta_merge(), inidx: -1 }
    return s
}

// Sstate holds state needed to implement subtraction and intersection
// operations on code coverage data files. This type provides methods
// to implement the CovDataVisitor interface, and is designed to be
// used in concert with the CovDataReader utility, which abstracts
// away most of the grubby details of reading coverage data files.
struct Sstate {
    mm: &MetaMerge,
    inidx: integer,
    mode: string,
    imm: {Pkfunc: struct {}},
}

export function (s: &Sstate).usage(msg: string) {
    if msg.length() > 0 {
        fmt::fprintf(os::stderr, "error: %s\n", msg)
    }
    fmt::fprintf(os::stderr, "usage: go tool covdata %s -i=dir1,dir2 -o=<dir>\n\n", s.mode)
    flag::print_defaults()
    fmt::fprintf(os::stderr, "\nExamples:\n\n")
    let mutable op = "from"
    if s.mode == INTERSECT_MODE {
        op = "with"
    }
    fmt::fprintf(os::stderr, "  go tool covdata %s -i=dir1,dir2 -o=outdir\n\n", s.mode)
    fmt::fprintf(os::stderr, "  \t%ss dir2 %s dir1, writing result\n", s.mode, op)
    fmt::fprintf(os::stderr, "  \tinto output dir outdir.\n")
    os::exit(2)
}

export function (s: &Sstate).setup() {
    if *indirsflag == "" {
        usage("select input directories with '-i' option")
    }
    let indirs = strings::split(*indirsflag, ",")
    if s.mode == SUBTRACT_MODE and indirs.length() != 2 {
        usage("supply exactly two input dirs for subtract operation")
    }
    if *outdirflag == "" {
        usage("select output directory with '-o' option")
    }
}

export function (mutable s: &Sstate).begin_pod(p: pods::Pod) {
    s.mm.begin_pod()
}

export function (mutable s: &Sstate).end_pod(p: pods::Pod) {
    const PCOMBINE = false
    s.mm.end_pod(PCOMBINE)
}

export function (mutable s: &Sstate).end_counters() {
    if s.imm != nil {
        s.prune_counters()
    }
}

// Sstate.prune_counters performs a function-level partial intersection using the
// current POD counter data (s.mm.pod.pmm) and the intersected data from
// PODs in previous dirs (s.imm).
function (mutable s: &Sstate).prune_counters() {
    let mutable pkeys = ([Pkfunc])::with_capacity(s.mm.pod.pmm.length())
    for k in s.mm.pod.pmm.keys() {
        pkeys = pkeys.appending(k)
    }
    for k in pkeys {
        {
            let (_, found) = s.imm[k]
            if not found {
                s.mm.pod.pmm.remove(k)
            }
        }
    }
    s.imm = nil
}

export function (mutable s: &Sstate).begin_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
    dbgtrace(2, "visiting counter data file %s diridx %d", cdf, dir_idx)
    if s.inidx != dir_idx {
        if s.inidx > dir_idx {
            panic("decreasing dir index, internal error")
        }
        if dir_idx == 0 {
            s.imm = nil
        } else {
            if s.mode == INTERSECT_MODE {
                if s.imm != nil {
                    s.prune_counters()
                }
                s.imm = ({Pkfunc: struct {}})::new()
            }
        }
        s.inidx = dir_idx
    }
}

export function (s: &Sstate).end_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
}

export function (mutable s: &Sstate).visit_func_counter_data(data: decodecounter::FuncPayload) {
    let key = Pkfunc { pk: data.pkg_idx, fcn: data.func_idx }
    if *verbflag >= 5 {
        fmt::printf("ctr visit fid=%d pk=%d inidx=%d data.Counters=%+v\n", data.func_idx, data.pkg_idx, s.inidx, data.counters)
    }
    if s.inidx == 0 {
        s.mm.visit_func_counter_data(data)
        return
    }
    {
        let (mutable val, ok) = s.mm.pod.pmm[key]
        if ok {
            if s.mode == SUBTRACT_MODE {
                {
                    let mutable i = 0
                    while i < data.counters.length() {
                        if data.counters[i] != 0 {
                            val.counters[i] = 0
                        }
                        i += 1
                    }
                }
            } else if s.mode == INTERSECT_MODE {
                s.imm[key] = struct {}
                {
                    let mutable i = 0
                    while i < data.counters.length() {
                        if data.counters[i] == 0 {
                            val.counters[i] = 0
                        }
                        i += 1
                    }
                }
            }
        }
    }
}

export function (mutable s: &Sstate).visit_meta_data_file(mdf: string, mfr: &decodemeta::CoverageMetaFileReader) {
    if s.mode == INTERSECT_MODE {
        s.imm = ({Pkfunc: struct {}})::new()
    }
    s.mm.visit_meta_data_file(mdf, mfr)
}

export function (mutable s: &Sstate).begin_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
    s.mm.visit_package(pd, pkg_idx, false)
}

export function (s: &Sstate).end_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
}

export function (mutable s: &Sstate).visit_func(pkg_idx: uint32, fn_idx: uint32, fd: &coverage::FuncDesc) {
    s.mm.visit_func(pkg_idx, fn_idx, fd, s.mode, false)
}

export function (s: &Sstate).finish() {
}
