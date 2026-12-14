// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/covdata/merge.go
module main

import flag
import fmt
import internal.coverage
import internal.coverage.cmerge
import internal.coverage.decodecounter
import internal.coverage.decodemeta
import internal.coverage.pods
import os

let mutable outdirflag: &string = nil

let mutable pcombineflag: &boolean = nil

function make_merge_op() -> CovOperation {
    outdirflag = flag::string("o", "", "Output directory to write")
    pcombineflag = flag::bool("pcombine", false, "Combine profiles derived from distinct program executables")
    let m = &Mstate { mm: new_meta_merge() }
    return m
}

// Mstate encapsulates state and provides methods for implementing the
// merge operation. This type implements the CovDataVisitor interface,
// and is designed to be used in concert with the CovDataReader
// utility, which abstracts away most of the grubby details of reading
// coverage data files. Most of the heavy lifting for merging is done
// using apis from 'metaMerge' (this is mainly a wrapper around that
// functionality).
struct Mstate {
    mm: &MetaMerge,
}

export function (m: &Mstate).usage(msg: string) {
    if msg.length() > 0 {
        fmt::fprintf(os::stderr, "error: %s\n", msg)
    }
    fmt::fprintf(os::stderr, "usage: go tool covdata merge -i=<directories> -o=<dir>\n\n")
    flag::print_defaults()
    fmt::fprintf(os::stderr, "\nExamples:\n\n")
    fmt::fprintf(os::stderr, "  go tool covdata merge -i=dir1,dir2,dir3 -o=outdir\n\n")
    fmt::fprintf(os::stderr, "  \tmerges all files in dir1/dir2/dir3\n")
    fmt::fprintf(os::stderr, "  \tinto output dir outdir\n")
    exit(2)
}

export function (mutable m: &Mstate).setup() {
    if *indirsflag == "" {
        m.usage("select input directories with '-i' option")
    }
    if *outdirflag == "" {
        m.usage("select output directory with '-o' option")
    }
    m.mm.merger.set_mode_merge_policy(cmerge::MODE_MERGE_RELAXED)
}

export function (mutable m: &Mstate).begin_pod(p: pods::Pod) {
    m.mm.begin_pod()
}

export function (mutable m: &Mstate).end_pod(p: pods::Pod) {
    m.mm.end_pod(*pcombineflag)
}

export function (mutable m: &Mstate).begin_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
    dbgtrace(2, "visit counter data file %s dirIdx %d", cdf, dir_idx)
    m.mm.begin_counter_data_file(cdr)
}

export function (m: &Mstate).end_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
}

export function (mutable m: &Mstate).visit_func_counter_data(data: decodecounter::FuncPayload) {
    m.mm.visit_func_counter_data(data)
}

export function (m: &Mstate).end_counters() {
}

export function (mutable m: &Mstate).visit_meta_data_file(mdf: string, mfr: &decodemeta::CoverageMetaFileReader) {
    m.mm.visit_meta_data_file(mdf, mfr)
}

export function (mutable m: &Mstate).begin_package(mutable pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
    dbgtrace(3, "VisitPackage(pk=%d path=%s)", pkg_idx, pd.package_path())
    m.mm.visit_package(pd, pkg_idx, *pcombineflag)
}

export function (m: &Mstate).end_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
}

export function (mutable m: &Mstate).visit_func(pkg_idx: uint32, fn_idx: uint32, fd: &coverage::FuncDesc) {
    m.mm.visit_func(pkg_idx, fn_idx, fd, MERGE_MODE, *pcombineflag)
}

export function (mutable m: &Mstate).finish() {
    if *pcombineflag {
        let final_hash = m.mm.emit_meta(*outdirflag, true)
        m.mm.emit_counters(*outdirflag, final_hash)
    }
}
