// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/cov/read_test.go
module cov_test

import cmd.internal.cov
import fmt
import internal.coverage
import internal.coverage.decodecounter
import internal.coverage.decodemeta
import internal.coverage.pods
import internal.testenv
import os
import path.filepath
import testing

// Visitor implements the CovDataVisitor interface in a very stripped
// down way, just keeps track of interesting events.
struct Visitor {
    meta_file_count: integer,
    counter_file_count: integer,
    func_counter_data: integer,
    meta_func_count: integer,
}

export function (v: &Visitor).begin_pod(p: pods::Pod) {
}

export function (v: &Visitor).end_pod(p: pods::Pod) {
}

export function (mutable v: &Visitor).visit_meta_data_file(mdf: string, mfr: &decodemeta::CoverageMetaFileReader) {
    v.meta_file_count += 1
}

export function (mutable v: &Visitor).begin_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
    v.counter_file_count += 1
}

export function (v: &Visitor).end_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
}

export function (mutable v: &Visitor).visit_func_counter_data(payload: decodecounter::FuncPayload) {
    v.func_counter_data += 1
}

export function (v: &Visitor).end_counters() {
}

export function (v: &Visitor).begin_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
}

export function (v: &Visitor).end_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
}

export function (mutable v: &Visitor).visit_func(pkg_idx: uint32, fn_idx: uint32, fd: &coverage::FuncDesc) {
    v.meta_func_count += 1
}

export function (v: &Visitor).finish() {
}

export function test_issue58411(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let d = t.common.temp_dir()
    let exepath = filepath::join(d, "small.exe")
    let path = filepath::join("testdata", "small.go")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", exepath, "-cover", path)
    let (mutable b, mutable err) = cmd.combined_output()
    if b.length() != 0 {
        t.common.logf("## build output:\n%s", b)
    }
    if err != nil {
        t.common.fatalf("build error: %v", err)
    }
    let covdir = filepath::join(d, "covdata")
    {
        err = os::mkdir(covdir, 0o777)
        if err != nil {
            t.common.fatalf("creating covdir: %v", err)
        }
    }
    let large = fmt::sprintf("%07999d", 0)
    cmd = testenv::command(t, exepath, "1", "2", "3", large)
    cmd.dir = covdir
    cmd.env = os::environ().appending("GOCOVERDIR=" + covdir)
    (b, err) = cmd.combined_output()
    if err != nil {
        t.common.logf("## run output:\n%s", b)
        t.common.fatalf("build error: %v", err)
    }
    let vis = &Visitor {}
    // Read resulting coverage data. Without the fix, this would
    // yield a "short read" error.
    const VERBOSITY_LEVEL = 0
    const FLAGS = 0
    let mutable cdr = cov::make_cov_data_reader(vis, [covdir], VERBOSITY_LEVEL, FLAGS, nil)
    err = cdr.visit()
    if err != nil {
        t.common.fatalf("visit failed: %v", err)
    }
    // make sure we saw a few things just for grins
    const WANT = "{metaFileCount:1 counterFileCount:1 funcCounterData:1 metaFuncCount:1}"
    let got = fmt::sprintf("%+v", *vis)
    if WANT != got {
        t.common.errorf("visitor contents: want %v got %v\n", WANT, got)
    }
}
