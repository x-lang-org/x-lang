// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/testing/fuzz.x
module testing

import context
import errors
import flag
import fmt
import io
import os
import path.filepath
import reflect
import runtime
import strings
import time

function init_fuzz_flags() {
    match_fuzz = flag::string_val("test.fuzz", "", "run the fuzz test matching `regexp`")
    flag::var(&fuzz_duration, "test.fuzztime", "time to spend fuzzing; default is to run indefinitely")
    flag::var(&minimize_duration, "test.fuzzminimizetime", "time to spend minimizing a value after finding a failing input")
    fuzz_cache_dir = flag::string_val("test.fuzzcachedir", "", "directory where interesting fuzzing inputs are stored (for use only by cmd/go)")
    is_fuzz_worker = flag::bool_val("test.fuzzworker", false, "coordinate with the parent process to fuzz random values (for use only by cmd/go)")
}

let mutable match_fuzz: &string

let mutable fuzz_duration: DurationOrCountFlag

let mutable minimize_duration = DurationOrCountFlag { d: 60 * time::SECOND, allow_zero: true }

let mutable fuzz_cache_dir: &string

let mutable is_fuzz_worker: &boolean

// corpus_dir is the parent directory of the fuzz test's seed corpus within
// the package.
let corpus_dir = "testdata/fuzz"

// FUZZ_WORKER_EXIT_CODE is used as an exit code by fuzz worker processes after an
// internal error. This distinguishes internal errors from uncontrolled panics
// and other failures. Keep in sync with internal/fuzz.workerExitCode.
const FUZZ_WORKER_EXIT_CODE = 70

// InternalFuzzTarget is an internal type but exported because it is
// cross-package; it is part of the implementation of the "go test" command.
export struct InternalFuzzTarget {
    export name: string,
    export fn: (&F) -> unit,
}

// F is a type passed to fuzz tests.
// Fuzz tests run generated inputs against a provided fuzz target, which can
// find and report potential bugs in the code being tested.
// A fuzz test runs the seed corpus by default, which includes entries provided
// by `F.add` and entries in the testdata/fuzz/<FuzzTestName> directory. After
// any necessary setup and calls to `F.add`, the fuzz test must then call
// `F.fuzz` to provide the fuzz target. See the testing package documentation
// for an example, and see the `F.fuzz` and `F.add` method documentation for
// details.
// *F methods can only be called before `F.fuzz`. Once the test is
// executing the fuzz target, only `&T` methods can be used. The only *F methods
// that are allowed in the `F.fuzz` function are `F.failed` and `F.name`.
export struct F {
    common: Common,
    fstate: &FuzzState,
    tstate: &TestState,
    in_fuzz_fn: boolean,
    corpus: [CorpusEntry],
    result: FuzzResult,
    fuzz_called: boolean,
}

export function (self_recv: &F).artifact_dir() -> string {
    return self_recv.common.artifact_dir()
}

export function (self_recv: &F).attr(key: string, value: string) {
    self_recv.common.attr(key, value)
}

export function (self_recv: &F).chdir(dir: string) {
    self_recv.common.chdir(dir)
}

export function (self_recv: &F).cleanup(f: () -> unit) {
    self_recv.common.cleanup(f)
}

export function (self_recv: &F).context() -> context::Context {
    return self_recv.common.context()
}

export function (self_recv: &F).error(args: any...) {
    self_recv.common.error(args...)
}

export function (self_recv: &F).errorf(format: string, args: any...) {
    self_recv.common.errorf(format, args...)
}

export function (self_recv: &F).fail_now() {
    self_recv.common.fail_now()
}

export function (self_recv: &F).failed() -> boolean {
    return self_recv.common.failed()
}

export function (self_recv: &F).fatal(args: any...) {
    self_recv.common.fatal(args...)
}

export function (self_recv: &F).fatalf(format: string, args: any...) {
    self_recv.common.fatalf(format, args...)
}

export function (self_recv: &F).log(args: any...) {
    self_recv.common.log(args...)
}

export function (self_recv: &F).logf(format: string, args: any...) {
    self_recv.common.logf(format, args...)
}

export function (self_recv: &F).name() -> string {
    return self_recv.common.name()
}

export function (self_recv: &F).output() -> io::Writer {
    return self_recv.common.output()
}

export function (self_recv: &F).setenv(key: string, value: string) {
    self_recv.common.setenv(key, value)
}

export function (self_recv: &F).skip(args: any...) {
    self_recv.common.skip(args...)
}

export function (self_recv: &F).skip_now() {
    self_recv.common.skip_now()
}

export function (self_recv: &F).skipf(format: string, args: any...) {
    self_recv.common.skipf(format, args...)
}

export function (self_recv: &F).temp_dir() -> string {
    return self_recv.common.temp_dir()
}

function (self_recv: &F).call_site(skip: integer) -> string {
    return self_recv.common.call_site(skip)
}

function (self_recv: &F).check_fuzz_fn(name: string) {
    self_recv.common.check_fuzz_fn(name)
}

function (self_recv: &F).check_races() -> int64 {
    return self_recv.common.check_races()
}

function (self_recv: &F).destination() -> &Common {
    return self_recv.common.destination()
}

function (self_recv: &F).flush_partial() {
    self_recv.common.flush_partial()
}

function (self_recv: &F).flush_to_parent(test_name: string, format: string, args: any...) {
    self_recv.common.flush_to_parent(test_name, format, args...)
}

function (self_recv: &F).frame_skip(skip: integer) -> runtime::Frame {
    return self_recv.common.frame_skip(skip)
}

function (self_recv: &F).log_inner(s: string, is_err: boolean) {
    self_recv.common.log_inner(s, is_err)
}

function (self_recv: &F).make_artifact_dir() -> (string, Error) {
    return self_recv.common.make_artifact_dir()
}

function (self_recv: &F).make_temp_dir() -> (string, Error) {
    return self_recv.common.make_temp_dir()
}

function (self_recv: &F).private() {
    self_recv.common.private()
}

function (self_recv: &F).relative_artifact_base() -> string {
    return self_recv.common.relative_artifact_base()
}

function (self_recv: &F).reset_races() {
    self_recv.common.reset_races()
}

function (self_recv: &F).run_cleanup(ph: PanicHandling) -> any {
    return self_recv.common.run_cleanup(ph)
}

function (self_recv: &F).set_output_writer() {
    self_recv.common.set_output_writer()
}

function (self_recv: &F).set_ran() {
    self_recv.common.set_ran()
}

// CorpusEntry is an alias to the same type as internal/fuzz.CorpusEntry.
// We use a type alias because we don't want to export this type, and we can't
// import internal/fuzz from testing.
alias CorpusEntry = struct { export parent: string, export path: string, export data: [byte], export values: [any], export generation: integer, export is_seed: boolean }

// F.helper marks the calling function as a test helper function.
// When printing file and line information, that function will be skipped.
// Helper may be called simultaneously from multiple tasks.
export function (mutable f: &F).helper() {
    if f.in_fuzz_fn {
        panic("testing: f.Helper was called inside the fuzz target, use t.Helper instead")
    }
    f.common.mu.lock()
    defer f.common.mu.unlock()
    if f.common.helper_p_cs == nil {
        f.common.helper_p_cs = ({uintptr: struct {}})::new()
    }
    let pc: [uintptr; 1] = ([uintptr; 1])::zero()
    let n = runtime::callers(3, pc[..])
    if n == 0 {
        panic("testing: zero callers found")
    }
    {
        let (_, found) = f.common.helper_p_cs[pc[0]]
        if not found {
            f.common.helper_p_cs[pc[0]] = struct {}
            f.common.helper_names = nil
        }
    }
}

// F.fail marks the function as having failed but continues execution.
export function (mutable f: &F).fail() {
    if f.in_fuzz_fn {
        panic("testing: f.Fail was called inside the fuzz target, use t.Fail instead")
    }
    f.common.helper()
    f.common.fail()
}

// F.skipped reports whether the test was skipped.
export function (mutable f: &F).skipped() -> boolean {
    if f.in_fuzz_fn {
        panic("testing: f.Skipped was called inside the fuzz target, use t.Skipped instead")
    }
    f.common.helper()
    return f.common.skipped()
}

// F.add will add the arguments to the seed corpus for the fuzz test. This will be
// a no-op if called after or within the fuzz target, and args must match the
// arguments for the fuzz target.
export function (mutable f: &F).add(args: [any]...) {
    let mutable values: [any] = nil
    for i in 0..<args.length() {
        {
            let t = reflect::type_of(args[i])
            if not supported_types[t] {
                panic(fmt::sprintf("testing: unsupported type to Add %v", t))
            }
        }
        values = values.appending(args[i])
    }
    f.corpus = f.corpus.appending(CorpusEntry { values: values, is_seed: true, path: fmt::sprintf("seed#%d", f.corpus.length()) })
}

// supported_types represents all of the supported types which can be fuzzed.
let supported_types: {reflect::Type: boolean} = {
    reflect::type_for<[byte]>(): true,
    reflect::type_for<string>(): true,
    reflect::type_for<boolean>(): true,
    reflect::type_for<byte>(): true,
    reflect::type_for<character>(): true,
    reflect::type_for<float32>(): true,
    reflect::type_for<float>(): true,
    reflect::type_for<integer>(): true,
    reflect::type_for<int8>(): true,
    reflect::type_for<int16>(): true,
    reflect::type_for<int32>(): true,
    reflect::type_for<int64>(): true,
    reflect::type_for<uint>(): true,
    reflect::type_for<uint8>(): true,
    reflect::type_for<uint16>(): true,
    reflect::type_for<uint32>(): true,
    reflect::type_for<uint64>(): true,
}

// F.fuzz runs the fuzz function, ff, for fuzz testing. If ff fails for a set of
// arguments, those arguments will be added to the seed corpus.
// ff must be a function with no return value whose first argument is `&T` and
// whose remaining arguments are the types to be fuzzed.
// For example:
// f.Fuzz(func(t *testing.T, b [byte], i int) { ... })
// The following types are allowed: [byte], string, bool, byte, character, float32,
// float64, int, int8, int16, int32, int64, uint, uint8, uint16, uint32, uint64.
// More types may be supported in the future.
// ff must not call any `&F` methods, e.g. `F.log`, `F.error`, `F.skip`. Use
// the corresponding `&T` method instead. The only `&F` methods that are allowed in
// the F.Fuzz function are `F.failed` and `F.name`.
// This function should be fast and deterministic, and its behavior should not
// depend on shared state. No mutable input arguments, or pointers to them,
// should be retained between executions of the fuzz function, as the memory
// backing them may be mutated during a subsequent invocation. ff must not
// modify the underlying data of the arguments provided by the fuzzing engine.
// When fuzzing, F.Fuzz does not return until a problem is found, time runs out
// (set with -fuzztime), or the test process is interrupted by a signal. F.Fuzz
// should be called exactly once, unless `F.skip` or `F.fail` is called beforehand.
export function (mutable f: &F).fuzz(ff: any) {
    if f.fuzz_called {
        panic("testing: F.Fuzz called more than once")
    }
    f.fuzz_called = true
    if f.common.failed_field {
        return
    }
    f.helper()
    let fn = reflect::value_of(ff)
    let fn_type = fn.type()
    if fn_type.kind() != reflect::FUNC {
        panic("testing: F.Fuzz must receive a function")
    }
    if fn_type.num_in() < 2 or fn_type.in(0) != reflect::type_for<&T>() {
        panic("testing: fuzz target must receive at least two arguments, where the first argument is a *T")
    }
    if fn_type.num_out() != 0 {
        panic("testing: fuzz target must not return a value")
    }
    let mutable types: [reflect::Type] = nil
    {
        let mutable i = 1
        while i < fn_type.num_in() {
            let t = fn_type.in(i)
            if not supported_types[t] {
                panic(fmt::sprintf("testing: unsupported type for fuzzing %v", t))
            }
            types = types.appending(t)
            i += 1
        }
    }
    if f.fstate.mode != FUZZ_WORKER {
        for c in f.corpus {
            {
                let err = f.fstate.deps.check_corpus(c.values, types)
                if err != nil {
                    f.common.fatal(err)
                }
            }
        }
        let (mutable c, err) = f.fstate.deps.read_corpus(filepath::join(corpus_dir, f.common.name_field), types)
        if err != nil {
            f.common.fatal(err)
        }
        for i in 0..<c.length() {
            c[i].is_seed = true
            if f.fstate.mode == FUZZ_COORDINATOR {
                c[i].values = nil
            }
        }
        f.corpus = f.corpus.extend(c)
    }
    let run = function(capture_out: io::Writer, e: CorpusEntry) -> boolean {
        if e.values == nil {
            panic(fmt::sprintf("corpus file %q was not unmarshaled", e.path))
        }
        if should_fail_fast() {
            return true
        }
        let mutable test_name = f.common.name_field
        if e.path != "" {
            test_name = fmt::sprintf("%s/%s", test_name, filepath::base(e.path))
        }
        if f.tstate.is_fuzzing {
            f.tstate.match.clear_sub_names()
        }
        let (ctx, cancel_ctx) = context::with_cancel(f.common.ctx)
        let pc: [uintptr; MAX_STACK_LEN] = ([uintptr; 50])::zero()
        let n = runtime::callers(2, pc[..])
        let mutable t = &T { common: Common {
            barrier: Channel<boolean>::new(),
            signal: Channel<boolean>::new(),
            name_field: test_name,
            parent: &f.common,
            level: f.common.level + 1,
            creator: pc[..<n],
            chatty: f.common.chatty,
            ctx: ctx,
            cancel_ctx: cancel_ctx,
        }, tstate: f.tstate }
        if capture_out != nil {
            t.common.parent.w = capture_out
        }
        t.common.w = Indenter { c: &t.common }
        t.common.set_output_writer()
        if t.common.chatty != nil {
            t.common.chatty.updatef(t.common.name_field, "=== RUN   %s\n", t.common.name_field)
        }
        (f.common.in_fuzz_fn, f.in_fuzz_fn) = (true, true)
        concurrently { t_runner(t, function(t: &T) {
            let mutable args: [reflect::Value] = [reflect::value_of(t)]
            for v in e.values {
                args = args.appending(reflect::value_of(v))
            }
            if f.tstate.is_fuzzing {
                defer f.fstate.deps.snapshot_coverage()
                f.fstate.deps.reset_coverage()
            }
            fn.call(args)
        }) }
        t.common.signal.receive()
        if t.common.chatty != nil and t.common.chatty.json {
            t.common.chatty.updatef(t.common.parent.name_field, "=== NAME  %s\n", t.common.parent.name_field)
        }
        (f.common.in_fuzz_fn, f.in_fuzz_fn) = (false, false)
        return not t.common.failed()
    }
    when f.fstate.mode is {
        FUZZ_COORDINATOR => {
            let corpus_target_dir = filepath::join(corpus_dir, f.common.name_field)
            let cache_target_dir = filepath::join(*fuzz_cache_dir, f.common.name_field)
            let err = f.fstate.deps.coordinate_fuzzing(fuzz_duration.d, fuzz_duration.n as int64, minimize_duration.d, minimize_duration.n as int64, *parallel, f.corpus, types, corpus_target_dir, cache_target_dir)
            if err != nil {
                f.result = FuzzResult { error: err }
                f.fail()
                fmt::fprintf(f.common.w, "%v\n", err)
                {
                    let (crash_err, ok) = try_as<FuzzCrashError>(err)
                    if ok {
                        let crash_path = crash_err.crash_path()
                        fmt::fprintf(f.common.w, "Failing input written to %s\n", crash_path)
                        let test_name = filepath::base(crash_path)
                        fmt::fprintf(f.common.w, "To re-run:\ngo test -run=%s/%s\n", f.common.name_field, test_name)
                    }
                }
            }
        }
        FUZZ_WORKER => {
            {
                let err = f.fstate.deps.run_fuzz_worker(function(e: CorpusEntry) -> Error {
                    let mutable buf = strings::Builder {}
                    {
                        let ok = run(&buf, e)
                        if not ok {
                            return errors::new(buf.string())
                        }
                    }
                    return nil
                })
                if err != nil {
                    f.common.errorf("communicating with fuzzing coordinator: %v", err)
                }
            }
        }
        _ => {
            for e in f.corpus {
                let name = fmt::sprintf("%s/%s", f.common.name_field, filepath::base(e.path))
                {
                    let (_, ok, _) = f.tstate.match.full_name(nil, name)
                    if ok {
                        run(f.common.w, e)
                    }
                }
            }
        }
    }
}

function (mutable f: &F).report() {
    if *is_fuzz_worker or f.common.parent == nil {
        return
    }
    let dstr = fmt_duration(f.common.duration)
    let format = "--- %s: %s (%s)\n"
    if f.common.failed() {
        f.common.flush_to_parent(f.common.name_field, format, "FAIL", f.common.name_field, dstr)
    } else if f.common.chatty != nil {
        if f.skipped() {
            f.common.flush_to_parent(f.common.name_field, format, "SKIP", f.common.name_field, dstr)
        } else {
            f.common.flush_to_parent(f.common.name_field, format, "PASS", f.common.name_field, dstr)
        }
    }
}

// FuzzResult contains the results of a fuzz run.
struct FuzzResult {
    export n: integer,
    export t: time::Duration,
    export error: Error,
}

export function (r: FuzzResult).string() -> string {
    if r.error == nil {
        return ""
    }
    return r.error.error()
}

// FuzzCrashError is satisfied by a failing input detected while fuzzing.
// These errors are written to the seed corpus and can be re-run with 'go test'.
// Errors within the fuzzing framework (like I/O errors between coordinator
// and worker processes) don't satisfy this interface.
interface FuzzCrashError extends Error {
    function unwrap() -> Error
    function crash_path() -> string
}

// FuzzState holds fields common to all fuzz tests.
struct FuzzState {
    deps: TestDeps,
    mode: FuzzMode,
}

type FuzzMode = uint8

const SEED_CORPUS_ONLY: FuzzMode = 0

const FUZZ_COORDINATOR: FuzzMode = 1

const FUZZ_WORKER: FuzzMode = 2

// run_fuzz_tests runs the fuzz tests matching the pattern for -run. This will
// only run the (*F).Fuzz function for each seed corpus without using the
// fuzzing engine to generate or mutate inputs.
function run_fuzz_tests(deps: TestDeps, fuzz_tests: [InternalFuzzTarget], deadline: time::Time) -> (boolean, boolean) {
    let mutable ran: boolean = false
    let mutable ok: boolean = false
    ok = true
    if fuzz_tests.length() == 0 or *is_fuzz_worker {
        return (ran, ok)
    }
    let m = new_matcher(deps.match_string, *match, "-test.run", *skip)
    let mutable m_fuzz: &Matcher = nil
    if *match_fuzz != "" {
        m_fuzz = new_matcher(deps.match_string, *match_fuzz, "-test.fuzz", *skip)
    }
    for procs in cpu_list {
        runtime::gomaxprocs(procs)
        {
            let mutable i = 0 as uint
            while i < *count {
                if should_fail_fast() {
                    break
                }
                let mutable tstate = new_test_state(*parallel, m)
                tstate.deadline = deadline
                let fstate = &FuzzState { deps: deps, mode: SEED_CORPUS_ONLY }
                let mutable root = Common { w: os::stdout }
                if verbose() {
                    root.chatty = new_chatty_printer(root.w)
                }
                for ft in fuzz_tests {
                    if should_fail_fast() {
                        break
                    }
                    let (test_name, matched, _) = tstate.match.full_name(nil, ft.name)
                    if not matched {
                        continue
                    }
                    if m_fuzz != nil {
                        {
                            let (_, fuzz_matched, _) = m_fuzz.full_name(nil, ft.name)
                            if fuzz_matched {
                                continue
                            }
                        }
                    }
                    let (ctx, cancel_ctx) = context::with_cancel(context::background())
                    let mutable f = &F { common: Common {
                        signal: Channel<boolean>::new(),
                        barrier: Channel<boolean>::new(),
                        name_field: test_name,
                        parent: &root,
                        level: root.level + 1,
                        chatty: root.chatty,
                        ctx: ctx,
                        cancel_ctx: cancel_ctx,
                    }, tstate: tstate, fstate: fstate }
                    f.common.w = Indenter { c: &f.common }
                    f.common.set_output_writer()
                    if f.common.chatty != nil {
                        f.common.chatty.updatef(f.common.name_field, "=== RUN   %s\n", f.common.name_field)
                    }
                    concurrently { f_runner(f, ft.fn) }
                    f.common.signal.receive()
                    if f.common.chatty != nil and f.common.chatty.json {
                        f.common.chatty.updatef(f.common.parent.name_field, "=== NAME  %s\n", f.common.parent.name_field)
                    }
                    ok = ok and not f.common.failed()
                    ran = ran or f.common.ran
                }
                if not ran {
                    break
                }
                i += 1
            }
        }
    }
    return (ran, ok)
}

// run_fuzzing runs the fuzz test matching the pattern for -fuzz. Only one such
// fuzz test must match. This will run the fuzzing engine to generate and
// mutate new inputs against the fuzz target.
// If fuzzing is disabled (-test.fuzz is not set), runFuzzing
// returns immediately.
function run_fuzzing(deps: TestDeps, mutable fuzz_tests: [InternalFuzzTarget]) -> boolean {
    if fuzz_tests.length() == 0 or *match_fuzz == "" {
        return true
    }
    let m = new_matcher(deps.match_string, *match_fuzz, "-test.fuzz", *skip)
    let mutable tstate = new_test_state(1, m)
    tstate.is_fuzzing = true
    let mutable fstate = &FuzzState { deps: deps }
    let mutable root = Common { w: os::stdout }
    if *is_fuzz_worker {
        root.w = io::discard
        fstate.mode = FUZZ_WORKER
    } else {
        fstate.mode = FUZZ_COORDINATOR
    }
    if verbose() and not (*is_fuzz_worker) {
        root.chatty = new_chatty_printer(root.w)
    }
    let mutable fuzz_test: &InternalFuzzTarget = nil
    let mutable test_name: string = ""
    let mutable matched: [string] = nil
    for i in 0..<fuzz_tests.length() {
        let (name, ok, _) = tstate.match.full_name(nil, fuzz_tests[i].name)
        if not ok {
            continue
        }
        matched = matched.appending(name)
        fuzz_test = &fuzz_tests[i]
        test_name = name
    }
    if matched.length() == 0 {
        fmt::fprintln(os::stderr, "testing: warning: no fuzz tests to fuzz")
        return true
    }
    if matched.length() > 1 {
        fmt::fprintf(os::stderr, "testing: will not fuzz, -fuzz matches more than one fuzz test: %v\n", matched)
        return false
    }
    let (ctx, cancel_ctx) = context::with_cancel(context::background())
    let mutable f = &F { common: Common {
        signal: Channel<boolean>::new(),
        barrier: nil,
        name_field: test_name,
        parent: &root,
        level: root.level + 1,
        chatty: root.chatty,
        ctx: ctx,
        cancel_ctx: cancel_ctx,
    }, fstate: fstate, tstate: tstate }
    f.common.w = Indenter { c: &f.common }
    f.common.set_output_writer()
    if f.common.chatty != nil {
        f.common.chatty.updatef(f.common.name_field, "=== RUN   %s\n", f.common.name_field)
    }
    concurrently { f_runner(f, fuzz_test.fn) }
    f.common.signal.receive()
    if f.common.chatty != nil {
        f.common.chatty.updatef(f.common.parent.name_field, "=== NAME  %s\n", f.common.parent.name_field)
    }
    return not f.common.failed_field
}

// f_runner wraps a call to a fuzz test and ensures that cleanup functions are
// called and status flags are set. fRunner should be called in its own
// task. To wait for its completion, receive from f.signal.
// fRunner is analogous to tRunner, which wraps subtests started with T.Run.
// Unit tests and fuzz tests work a little differently, so for now, these
// functions aren't consolidated. In particular, because there are no F.Run and
// F.Parallel methods, i.e., no fuzz sub-tests or parallel fuzz tests, a few
// simplifications are made. We also require that F.Fuzz, F.Skip, or F.Fail is
// called.
function f_runner(mutable f: &F, fn: (&F) -> unit) {
    defer function() {
        f.common.check_races()
        if f.common.failed() {
            num_failed.add(1)
        }
        let mutable err = recover()
        if err == nil {
            f.common.mu.r_lock()
            let fuzz_not_called = not f.fuzz_called and not f.common.skipped_field and not f.common.failed_field
            if not f.common.finished and not f.common.skipped_field and not f.common.failed_field {
                err = err_nil_panic_or_goexit
            }
            f.common.mu.r_unlock()
            if fuzz_not_called and err == nil {
                f.common.error("returned without calling F.Fuzz, F.Fail, or F.Skip")
            }
        }
        let mutable did_panic = false
        defer function() {
            if not did_panic {
                f.common.signal.send(true)
            }
        }()
        let do_panic = function(err: any) {
            f.fail()
            {
                let r = f.common.run_cleanup(RECOVER_AND_RETURN_PANIC)
                if r != nil {
                    f.common.logf("cleanup panicked with %v", r)
                }
            }
            {
                let mutable root = &f.common
                while root.parent != nil {
                    root.mu.lock()
                    root.duration += high_precision_time_since(root.start)
                    let d = root.duration
                    root.mu.unlock()
                    root.flush_to_parent(root.name_field, "--- FAIL: %s (%s)\n", root.name_field, fmt_duration(d))
                    root = root.parent
                }
            }
            did_panic = true
            panic(err)
        }
        if err != nil {
            do_panic(err)
        }
        f.common.duration += high_precision_time_since(f.common.start)
        if f.common.sub.length() > 0 {
            f.tstate.release()
            f.common.barrier.close()
            for sub in f.common.sub {
                sub.common.signal.receive()
            }
            let cleanup_start = high_precision_time_now_inner()
            let err = f.common.run_cleanup(RECOVER_AND_RETURN_PANIC)
            f.common.duration += high_precision_time_since(cleanup_start)
            if err != nil {
                do_panic(err)
            }
        }
        f.report()
        f.common.done = true
        f.common.set_ran()
    }()
    defer function() {
        if f.common.sub.length() == 0 {
            f.common.run_cleanup(NORMAL_PANIC)
        }
    }()
    f.common.start = high_precision_time_now_inner()
    f.common.reset_races()
    fn(f)
    f.common.mu.lock()
    f.common.finished = true
    f.common.mu.unlock()
}
