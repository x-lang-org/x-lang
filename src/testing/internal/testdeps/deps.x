// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package testdeps provides access to dependencies needed by test execution.
//
// This package is imported by the generated main package, which passes
// TestDeps into testing.Main. This allows tests to use packages at run time
// without making those packages direct dependencies of package testing.
// Direct dependencies of package testing are harder to write tests for.

// Translated from go1.27.5 src/testing/internal/testdeps/deps.go
module testdeps

import bufio
import context
import internal.fuzz
import internal.testlog
import io
import os
import os.signal
import reflect
import regexp
import runtime.pprof
import strings
import sync
import time

// cover indicates whether coverage is enabled.
export let mutable cover: boolean = false

// TestDeps is an implementation of the testing.testDeps interface,
// suitable for passing to [testing.MainStart].
export struct TestDeps {}

let mutable match_pat: string = ""

let mutable match_re: &regexp::Regexp = nil

export function (TestDeps).match_string(pat: string, str: string) -> (boolean, Error) {
    let result: boolean = false
    let mutable err: Error = nil
    if match_re == nil or match_pat != pat {
        match_pat = pat
        (match_re, err) = regexp::compile(match_pat)
        if err != nil {
            return (result, err)
        }
    }
    return (match_re.match_string(str), nil)
}

export function (TestDeps).start_cpu_profile(w: io::Writer) -> Error {
    return pprof::start_cpu_profile(w)
}

export function (TestDeps).stop_cpu_profile() {
    pprof::stop_cpu_profile()
}

export function (TestDeps).write_profile_to(name: string, w: io::Writer, debug: integer) -> Error {
    return pprof::lookup(name).write_to(w, debug)
}

// import_path is the import path of the testing binary, set by the generated main function.
export let mutable import_path: string = ""

export function (TestDeps).import_path() -> string {
    return import_path
}

export let mutable module_path: string = ""

export function (TestDeps).module_path() -> string {
    return module_path
}

// TestLog implements testlog.Interface, logging actions by package os.
struct TestLog {
    mu: sync::Mutex,
    w: &bufio::Writer,
    set: boolean,
}

export function (mutable l: &TestLog).getenv(key: string) {
    l.add("getenv", key)
}

export function (mutable l: &TestLog).open(name: string) {
    l.add("open", name)
}

export function (mutable l: &TestLog).stat(name: string) {
    l.add("stat", name)
}

export function (mutable l: &TestLog).chdir(name: string) {
    l.add("chdir", name)
}

// TestLog.add adds the (op, name) pair to the test log.
function (mutable l: &TestLog).add(op: string, name: string) {
    if strings::contains(name, "\n") or name == "" {
        return
    }
    l.mu.lock()
    defer l.mu.unlock()
    if l.w == nil {
        return
    }
    l.w.write_string(op)
    l.w.write_byte(' ')
    l.w.write_string(name)
    l.w.write_byte('\n')
}

let mutable log = TestLog {}

export function (TestDeps).start_test_log(w: io::Writer) {
    log.mu.lock()
    log.w = bufio::new_writer(w)
    if not log.set {
        log.set = true
        testlog::set_logger(&log)
        log.w.write_string("# test log\n")
    }
    log.mu.unlock()
}

export function (TestDeps).stop_test_log() -> Error {
    log.mu.lock()
    defer log.mu.unlock()
    let err = log.w.flush()
    log.w = nil
    return err
}

// TestDeps.set_panic_on_exit0 tells the os package whether to panic on os.Exit(0).
export function (TestDeps).set_panic_on_exit0(v: boolean) {
    testlog::set_panic_on_exit0(v)
}

export function (TestDeps).coordinate_fuzzing(timeout: time::Duration, limit: int64, minimize_timeout: time::Duration, minimize_limit: int64, parallel: integer, seed: [fuzz::CorpusEntry], types: [reflect::Type], corpus_dir: string, cache_dir: string) -> Error {
    let mutable err: Error = nil
    let (ctx, cancel) = signal::notify_context(context::background(), os::interrupt)
    defer cancel()
    err = fuzz::coordinate_fuzzing(ctx, fuzz::CoordinateFuzzingOpts {
        log: os::stderr,
        timeout: timeout,
        limit: limit,
        minimize_timeout: minimize_timeout,
        minimize_limit: minimize_limit,
        parallel: parallel,
        seed: seed,
        types: types,
        corpus_dir: corpus_dir,
        cache_dir: cache_dir,
    })
    if err == ctx.err() {
        return nil
    }
    return err
}

export function (TestDeps).run_fuzz_worker(fn: (fuzz::CorpusEntry) -> Error) -> Error {
    let (ctx, cancel) = signal::notify_context(context::background(), os::interrupt)
    defer cancel()
    let err = fuzz::run_fuzz_worker(ctx, fn)
    if err == ctx.err() {
        return nil
    }
    return err
}

export function (TestDeps).read_corpus(dir: string, types: [reflect::Type]) -> ([fuzz::CorpusEntry], Error) {
    return fuzz::read_corpus(dir, types)
}

export function (TestDeps).check_corpus(vals: [any], types: [reflect::Type]) -> Error {
    return fuzz::check_corpus(vals, types)
}

export function (TestDeps).reset_coverage() {
    fuzz::reset_coverage()
}

export function (TestDeps).snapshot_coverage() {
    fuzz::snapshot_coverage()
}

export let mutable cover_mode: string = ""

export let mutable covered: string = ""

export let mutable cover_selected_packages: [string] = nil

export let mutable cover_snapshot_func: () -> float = nil

export let mutable cover_process_test_dir_func: (string, string, string, string, io::Writer, [string]) -> Error = nil

export let mutable cover_mark_profile_emitted_func: (boolean) -> unit = nil

export function (TestDeps).init_runtime_coverage() -> (string, (string, string) -> (string, Error), () -> float) {
    let mode: string = ""
    let tear_down: (string, string) -> (string, Error) = nil
    let snapcov: () -> float = nil
    if cover_mode == "" {
        return (mode, tear_down, snapcov)
    }
    return (cover_mode, cover_tear_down, cover_snapshot_func)
}

function cover_tear_down(coverprofile: string, mutable gocoverdir: string) -> (string, Error) {
    let mutable err: Error = nil
    if gocoverdir == "" {
        (gocoverdir, err) = os::mkdir_temp("", "gocoverdir")
        if err != nil {
            return ("error setting GOCOVERDIR: bad os.MkdirTemp return", err)
        }
        defer os::remove_all(gocoverdir)
    }
    cover_mark_profile_emitted_func(true)
    let cmode = cover_mode
    {
        let err = cover_process_test_dir_func(gocoverdir, coverprofile, cmode, covered, os::stdout, cover_selected_packages)
        if err != nil {
            return ("error generating coverage report", err)
        }
    }
    return ("", nil)
}
