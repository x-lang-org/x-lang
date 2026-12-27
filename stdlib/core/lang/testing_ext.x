// X standard library: test state, cleanup and benchmark helpers
// (module testing_ext)
//
// Extends the core assertion module with an explicit TestState record that
// records failures, skips, logs, attributes, temporary directories, saved
// environment variables, cleanups and a per-test cancellation context.
// Benchmark timing and metric helpers operate on the same record.

module testing_ext

import context
import errors
import filesystem
import os
import strings
import time
import thread

record TestState {
    name: string,
    failed: boolean,
    skipped: boolean,
    parallel_flag: boolean,
    parallelism: integer,
    logs: [string],
    attrs: [(string, string)],
    cleanups: [function() -> unit],
    temp_dirs: [string],
    saved_env: [(string, Option<string>)],
    saved_dir: Option<string>,
    ctx: Context,
    helper_calls: integer,
    n: integer,
    loop_count: integer,
    timer_start: Option<Instant>,
    elapsed_ns: integer,
    bytes_per_op: integer,
    report_allocs_flag: boolean,
    metrics: [(string, float)],
}

record TestingBenchmarkResult {
    n: integer,
    elapsed_ns: integer,
    bytes_per_op: integer,
    allocs_per_op: integer,
    metrics: [(string, float)],
}

function testing_ext_new(name: string) -> TestState {
    let mutable logs: [string] = []
    let mutable attrs: [(string, string)] = []
    let mutable cleanups: [function() -> unit] = []
    let mutable temp_dirs: [string] = []
    let mutable saved_env: [(string, Option<string>)] = []
    let mutable metrics: [(string, float)] = []
    return TestState(
        name: name,
        failed: false,
        skipped: false,
        parallel_flag: false,
        parallelism: 1,
        logs: logs,
        attrs: attrs,
        cleanups: cleanups,
        temp_dirs: temp_dirs,
        saved_env: saved_env,
        saved_dir: Option.none,
        ctx: context.with_cancel(context.background()),
        helper_calls: 0,
        n: 1,
        loop_count: 0,
        timer_start: Option.none,
        elapsed_ns: 0,
        bytes_per_op: 0,
        report_allocs_flag: false,
        metrics: metrics)
}

function testing_ext_new_benchmark(name: string, iterations: integer = 1) -> TestState {
    let mutable state = testing_ext_new(name)
    state.n = iterations
    return state
}

function testing_ext_name(state: TestState) -> string {
    return state.name
}

function testing_ext_log(mutable state: TestState, message: string) {
    state.logs.push(message)
}

function testing_ext_logs(state: TestState) -> [string] {
    return state.logs
}

function testing_ext_output(state: TestState) -> string {
    return strings.join(state.logs, "\n")
}

function testing_ext_error(mutable state: TestState, message: string) {
    state.logs.push(message)
    state.failed = true
}

function testing_ext_fail(mutable state: TestState) {
    state.failed = true
}

function testing_ext_failed(state: TestState) -> boolean {
    return state.failed
}

function testing_ext_fatal(mutable state: TestState, message: string) {
    state.logs.push(message)
    state.failed = true
    errors.panic(message)
}

function testing_ext_fail_now(mutable state: TestState) {
    state.failed = true
    errors.panic("testing: FailNow called")
}

function testing_ext_skip(mutable state: TestState, message: string) {
    state.skipped = true
    if message.length() > 0 then {
        state.logs.push("SKIP: " + message)
    }
}

function testing_ext_skipped(state: TestState) -> boolean {
    return state.skipped
}

function testing_ext_parallel(mutable state: TestState) {
    state.parallel_flag = true
}

function testing_ext_helper(mutable state: TestState) {
    state.helper_calls += 1
}

function testing_ext_attr(mutable state: TestState, key: string, value: string) {
    state.attrs.push((key, value))
}

function testing_ext_cleanup(mutable state: TestState, action: function() -> unit) {
    state.cleanups.push(action)
}

function testing_ext_restore_environment(state: TestState) {
    let mutable index = state.saved_env.length() - 1
    while index >= 0 {
        let (name, previous) = state.saved_env[index]
        when previous is {
            Option.some(value: old) => {
                when os.set_environment(name, old) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: ignored) => { }
                }
            }
            Option.none => {
                when os.remove_environment(name) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: ignored) => { }
                }
            }
        }
        index -= 1
    }
}

function testing_ext_run_cleanups(mutable state: TestState) {
    let mutable index = state.cleanups.length() - 1
    while index >= 0 {
        let action = state.cleanups[index]
        action()
        index -= 1
    }
    testing_ext_restore_environment(state)
    when state.saved_dir is {
        Option.some(value: directory) => {
            when os.change_directory(directory) is {
                Result.ok(value: _) => { }
                Result.error(problem: ignored) => { }
            }
        }
        Option.none => { }
    }
    index = state.temp_dirs.length() - 1
    while index >= 0 {
        when filesystem.remove_all(state.temp_dirs[index]) is {
            Result.ok(value: _) => { }
            Result.error(problem: ignored) => { }
        }
        index -= 1
    }
    context.cancel(state.ctx)
}

function testing_ext_temp_dir(mutable state: TestState) -> Result<string, Error> {
    let created = filesystem.temporary_directory()
    when created is {
        Result.ok(value: directory) => {
            state.temp_dirs.push(directory)
            return Result.ok(value: directory)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function testing_ext_artifact_dir(mutable state: TestState) -> Result<string, Error> {
    return testing_ext_temp_dir(state)
}

function testing_ext_setenv(mutable state: TestState, name: string, value: string) -> Result<unit, Error> {
    state.saved_env.push((name, os.environment(name)))
    return os.set_environment(name, value)
}

function testing_ext_chdir(mutable state: TestState, directory: string) -> Result<unit, Error> {
    when state.saved_dir is {
        Option.none => {
            let current = os.current_directory()
            when current is {
                Result.ok(value: previous) => { state.saved_dir = Option.some(value: previous) }
                Result.error(problem: ignored) => { }
            }
        }
        Option.some(value: ignored) => { }
    }
    return os.change_directory(directory)
}

function testing_ext_context(state: TestState) -> Context {
    return state.ctx
}

function testing_ext_deadline(state: TestState) -> Option<Instant> {
    return context.deadline(state.ctx)
}

function testing_ext_run(mutable state: TestState, name: string, body: function(TestState) -> unit) -> boolean {
    let mutable child = testing_ext_new(name)
    body(child)
    testing_ext_run_cleanups(child)
    if child.failed then {
        state.failed = true
    }
    return not child.failed
}

function testing_ext_run_tests(cases: [(string, function(TestState) -> unit)]) -> boolean {
    let mutable all_passed = true
    let mutable index = 0
    while index < cases.length() {
        let (name, body) = cases[index]
        let mutable state = testing_ext_new(name)
        body(state)
        testing_ext_run_cleanups(state)
        if state.failed then {
            all_passed = false
        }
        index += 1
    }
    return all_passed
}

function testing_ext_reset_timer(mutable state: TestState) {
    state.elapsed_ns = 0
    state.timer_start = Option.some(value: time.monotonic())
}

function testing_ext_start_timer(mutable state: TestState) {
    when state.timer_start is {
        Option.some(value: ignored) => { }
        Option.none => { state.timer_start = Option.some(value: time.monotonic()) }
    }
}

function testing_ext_stop_timer(mutable state: TestState) {
    when state.timer_start is {
        Option.some(value: started) => {
            state.elapsed_ns += time.since(started).nanoseconds
            state.timer_start = Option.none
        }
        Option.none => { }
    }
}

function testing_ext_elapsed(state: TestState) -> Duration {
    let mutable total = state.elapsed_ns
    when state.timer_start is {
        Option.some(value: started) => {
            total += time.since(started).nanoseconds
        }
        Option.none => { }
    }
    return time.nanoseconds(total)
}

function testing_ext_benchmark_next(mutable state: TestState) -> boolean {
    if state.loop_count >= state.n then {
        testing_ext_stop_timer(state)
        return false
    }
    if state.loop_count == 0 then {
        when state.timer_start is {
            Option.none => { state.timer_start = Option.some(value: time.monotonic()) }
            Option.some(value: ignored) => { }
        }
    }
    state.loop_count += 1
    return true
}

function testing_ext_set_bytes(mutable state: TestState, count: integer) {
    state.bytes_per_op = count
}

function testing_ext_report_metric(mutable state: TestState, unit: string, value: float) {
    state.metrics.push((unit, value))
}

function testing_ext_report_allocs(mutable state: TestState) {
    state.report_allocs_flag = true
}

function testing_ext_result(state: TestState) -> TestingBenchmarkResult {
    let elapsed = testing_ext_elapsed(state).nanoseconds
    let mutable iterations = state.loop_count
    if iterations <= 0 then {
        iterations = state.n
    }
    return TestingBenchmarkResult(
        n: iterations,
        elapsed_ns: elapsed,
        bytes_per_op: state.bytes_per_op,
        allocs_per_op: 0,
        metrics: state.metrics)
}

function testing_ext_result_ns_per_op(result: TestingBenchmarkResult) -> integer {
    if result.n <= 0 then {
        return 0
    }
    return result.elapsed_ns / result.n
}

function testing_ext_result_mem_string(result: TestingBenchmarkResult) -> string {
    return string(result.bytes_per_op) + " B/op"
}

function testing_ext_result_string(result: TestingBenchmarkResult) -> string {
    return string(result.n) + "\t" + string(testing_ext_result_ns_per_op(result)) + " ns/op"
}

function testing_ext_benchmark(body: function(TestState) -> unit, iterations: integer = 1) -> TestingBenchmarkResult {
    let mutable state = testing_ext_new_benchmark("benchmark", iterations)
    testing_ext_reset_timer(state)
    body(state)
    testing_ext_stop_timer(state)
    if state.loop_count == 0 then {
        state.loop_count = iterations
    }
    return testing_ext_result(state)
}

function testing_ext_result_alloced_bytes_per_op(result: TestingBenchmarkResult) -> integer {
    return result.bytes_per_op
}

function testing_ext_result_allocs_per_op(result: TestingBenchmarkResult) -> integer {
    return result.allocs_per_op
}

record PB {
    n: integer,
    index: integer,
}

record InternalTest {
    name: string,
    f: function(TestState) -> unit,
}

record InternalBenchmark {
    name: string,
    f: function(TestState) -> unit,
}

record InternalExample {
    name: string,
    f: function() -> unit,
    output: string,
    unordered: boolean,
}

record InternalFuzzTarget {
    name: string,
    fn: function(TestState) -> unit,
}

function testing_ext_new_pb(n: integer) -> PB {
    return PB(n: n, index: 0)
}

function testing_ext_pb_next(mutable pb: PB) -> boolean {
    if pb.index >= pb.n then {
        return false
    }
    pb.index += 1
    return true
}

function testing_ext_internal_test(name: string, f: function(TestState) -> unit) -> InternalTest {
    return InternalTest(name: name, f: f)
}

function testing_ext_internal_benchmark(name: string, f: function(TestState) -> unit) -> InternalBenchmark {
    return InternalBenchmark(name: name, f: f)
}

function testing_ext_internal_example(name: string, f: function() -> unit, output: string = "", unordered: boolean = false) -> InternalExample {
    return InternalExample(name: name, f: f, output: output, unordered: unordered)
}

function testing_ext_internal_fuzz_target(name: string, fn: function(TestState) -> unit) -> InternalFuzzTarget {
    return InternalFuzzTarget(name: name, fn: fn)
}

record TestingFlags {
    short_flag: boolean,
    verbose_flag: boolean,
    testing_flag: boolean,
}

constant TESTING_EXT_FLAGS = TestingFlags(short_flag: false, verbose_flag: false, testing_flag: false)

function testing_ext_flags_store_short(mutable flags: TestingFlags, value: boolean) {
    flags.short_flag = value
}

function testing_ext_flags_store_verbose(mutable flags: TestingFlags, value: boolean) {
    flags.verbose_flag = value
}

function testing_ext_flags_store_testing(mutable flags: TestingFlags, value: boolean) {
    flags.testing_flag = value
}

function testing_ext_short() -> boolean {
    return TESTING_EXT_FLAGS.short_flag
}

function testing_ext_verbose() -> boolean {
    return TESTING_EXT_FLAGS.verbose_flag
}

function testing_ext_testing() -> boolean {
    return TESTING_EXT_FLAGS.testing_flag
}

function testing_ext_set_short(value: boolean) {
    testing_ext_flags_store_short(TESTING_EXT_FLAGS, value)
}

function testing_ext_set_verbose(value: boolean) {
    testing_ext_flags_store_verbose(TESTING_EXT_FLAGS, value)
}

function testing_ext_set_testing(value: boolean) {
    testing_ext_flags_store_testing(TESTING_EXT_FLAGS, value)
}

function testing_ext_set_parallelism(mutable state: TestState, count: integer) {
    if count < 1 then {
        errors.panic("testing.B.SetParallelism: parallelism must be positive")
    }
    state.parallelism = count
}

function testing_ext_parallelism(state: TestState) -> integer {
    return state.parallelism
}

function testing_ext_run_parallel(mutable state: TestState, body: function(PB) -> unit) {
    let mutable workers = os.available_parallelism() * state.parallelism
    if workers < 1 then {
        workers = 1
    }
    if workers > 64 then {
        workers = 64
    }
    let mutable shared = PB(n: state.n, index: 0)
    let mutable handles: [integer] = []
    let mutable worker = 0
    while worker < workers {
        let handle = thread.spawn(function () -> unit {
            while testing_ext_pb_next(shared) {
                body(shared)
            }
        })
        handles.push(handle)
        worker += 1
    }
    let mutable index = 0
    while index < handles.length() {
        let (status, payload) = thread.join(handles[index])
        index += 1
    }
    state.loop_count = shared.index
}

// ---- coverage bookkeeping and allocation measurement ----

record TestingCoverBlock {
    line0: integer,
    col0: integer,
    line1: integer,
    col1: integer,
    stmts: integer,
}

record TestingCover {
    mode: string,
    counters: {string: [integer]},
    blocks: {string: [TestingCoverBlock]},
    covered_packages: [string],
    active: boolean,
}

record TestingCoverState {
    cover: TestingCover,
}

constant TESTING_COVER_STATE = TestingCoverState(
    cover: TestingCover(
        mode: "set",
        counters: {},
        blocks: {},
        covered_packages: [],
        active: false))

function testing_ext_cover_store(mutable state: TestingCoverState, cover: TestingCover) {
    state.cover = cover
}

function testing_ext_register_cover(cover: TestingCover) {
    testing_ext_cover_store(TESTING_COVER_STATE, cover)
}

function testing_ext_cover_register(
    mutable cover: TestingCover,
    package_name: string,
    blocks: [TestingCoverBlock],
    counters: [integer]) {
    cover.covered_packages.push(package_name)
    cover.blocks[package_name] = blocks
    cover.counters[package_name] = counters
}

function testing_ext_cover_mode() -> string {
    return TESTING_COVER_STATE.cover.mode
}

function testing_ext_cover_blocks(package_name: string) -> [TestingCoverBlock] {
    return TESTING_COVER_STATE.cover.blocks[package_name]
}

function testing_ext_cover_counters(package_name: string) -> [integer] {
    return TESTING_COVER_STATE.cover.counters[package_name]
}

function testing_ext_cover_covered_packages() -> [string] {
    return TESTING_COVER_STATE.cover.covered_packages
}

function testing_ext_coverage() -> float {
    let cover = TESTING_COVER_STATE.cover
    let mutable total = 0
    let mutable covered = 0
    for package_name in cover.covered_packages {
        let blocks = cover.blocks[package_name]
        let counters = cover.counters[package_name]
        let mutable i = 0
        while i < blocks.length() and i < counters.length() {
            total += blocks[i].stmts
            if counters[i] > 0 then {
                covered += blocks[i].stmts
            }
            i += 1
        }
    }
    if total == 0 then {
        return 0.0
    }
    return (covered as float) / (total as float)
}

function testing_ext_reset_cover_state() {
    let fresh = TestingCoverState(
        cover: TestingCover(
            mode: "set",
            counters: {},
            blocks: {},
            covered_packages: [],
            active: false))
    testing_ext_cover_store(TESTING_COVER_STATE, fresh.cover)
}

function testing_ext_cover_set_active(mutable cover: TestingCover, active: boolean) {
    cover.active = active
}

function testing_ext_discard_cover() {
    testing_ext_cover_set_active(TESTING_COVER_STATE.cover, false)
    testing_ext_reset_cover_state()
}

function testing_ext_cover_reset() {
    let mutable cover = TESTING_COVER_STATE.cover
    for package_name in cover.covered_packages {
        let mutable counters = cover.counters[package_name]
        let mutable i = 0
        while i < counters.length() {
            counters[i] = 0
            i += 1
        }
        cover.counters[package_name] = counters
    }
}

// Run f while measuring the live-bytes delta supplied by the runtime GC
// statistics; returns the average allocations per run.
function testing_ext_allocs_per_run(f: function() -> unit, runs: integer = 1) -> float {
    if runs <= 0 then {
        return 0.0
    }
    f()
    let before = _runtime_gc_stats()[4]
    let mutable i = 0
    while i < runs {
        f()
        i += 1
    }
    let after = _runtime_gc_stats()[4]
    let delta = after - before
    if delta < 0 then {
        return 0.0
    }
    return (delta as float) / (runs as float)
}

// ---- main runner, fuzz helper and example/benchmark drivers ----

record TestingF {
    state: TestState,
    seeds: [[integer]],
    fuzz_func: Option<function(TestingF) -> unit>,
}

record TestingM {
    tests: [InternalTest],
    benchmarks: [InternalBenchmark],
    examples: [InternalExample],
    fuzz_targets: [InternalFuzzTarget],
    failed: boolean,
}

function testing_ext_init() {
    thread.yield()
}

function testing_ext_f_add(mutable f: TestingF, values: [integer]) {
    f.seeds.push(values)
}

function testing_ext_f_fuzz(mutable f: TestingF, target: function(TestingF) -> unit) {
    f.fuzz_func = Option.some(value: target)
}

function testing_ext_f_has_fuzz_target(f: TestingF) -> boolean {
    when f.fuzz_func is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
}

function testing_ext_main_start(
    tests: [InternalTest],
    benchmarks: [InternalBenchmark],
    examples: [InternalExample],
    fuzz_targets: [InternalFuzzTarget]) -> TestingM {
    return TestingM(
        tests: tests,
        benchmarks: benchmarks,
        examples: examples,
        fuzz_targets: fuzz_targets,
        failed: false)
}

function testing_ext_run_benchmarks(benchmarks: [InternalBenchmark]) -> boolean {
    let mutable all_passed = true
    let mutable i = 0
    let target_ns = 5000000
    while i < benchmarks.length() {
        let benchmark = benchmarks[i]
        let mutable state = testing_ext_new_benchmark(benchmark.name, 1)
        let body = benchmark.f
        let mutable n = 1
        let mutable done = false
        let mutable attempt = 0
        while not done and attempt < 24 {
            state.n = n
            state.loop_count = 0
            state.elapsed_ns = 0
            state.timer_start = Option.none
            testing_ext_reset_timer(state)
            body(state)
            testing_ext_stop_timer(state)
            let elapsed = state.elapsed_ns
            if elapsed >= target_ns or n >= 1000000000 or elapsed <= 0 then {
                done = true
            } else {
                let mutable factor = target_ns / elapsed
                if factor < 2 then { factor = 2 }
                if factor > 1000000000 then { factor = 1000000000 }
                let mutable next = n * factor
                if next > 1000000000 then { next = 1000000000 }
                if next <= n then { done = true } else { n = next }
            }
            attempt += 1
        }
        if state.loop_count == 0 then {
            state.loop_count = state.n
        }
        testing_ext_run_cleanups(state)
        if state.failed then {
            all_passed = false
        }
        i += 1
    }
    return all_passed
}

function testing_ext_same_line_multiset(expected: string, actual: string) -> boolean {
    let expected_lines = strings.split(expected, "\n")
    let actual_lines = strings.split(actual, "\n")
    if expected_lines.length() != actual_lines.length()  then {
        return false
    }
    let mutable used: [boolean] = []
    let mutable i = 0
    while i < expected_lines.length() {
        used.push(false)
        i += 1
    }
    i = 0
    while i < actual_lines.length() {
        let line = actual_lines[i]
        let mutable found = false
        let mutable j = 0
        while j < expected_lines.length() and not found {
            if not used[j] and expected_lines[j] == line  then {
                used[j] = true
                found = true
            }
            j += 1
        }
        if not found  then {
            return false
        }
        i += 1
    }
    return true
}

function testing_ext_run_examples(examples: [InternalExample], output_text: string = "") -> boolean {
    let mutable all_passed = true
    let mutable i = 0
    while i < examples.length() {
        let example = examples[i]
        let f = example.f
        f()
        if example.output.length() > 0 and output_text.length() > 0 then {
            if example.unordered then {
                if not testing_ext_same_line_multiset(example.output, output_text) then {
                    all_passed = false
                }
            } else if output_text != example.output then {
                all_passed = false
            }
        }
        i += 1
    }
    return all_passed
}

function testing_ext_m_run(mutable m: TestingM) -> integer {
    let mutable cases: [(string, function(TestState) -> unit)] = []
    let mutable c = 0
    while c < m.tests.length() {
        let item = m.tests[c]
        cases.push((item.name, item.f))
        c += 1
    }
    let tests_ok = testing_ext_run_tests(cases)
    let benches_ok = testing_ext_run_benchmarks(m.benchmarks)
    let examples_ok = testing_ext_run_examples(m.examples)
    if tests_ok and benches_ok and examples_ok then {
        m.failed = false
        return 0
    }
    m.failed = true
    return 1
}

function testing_ext_main(
    tests: [InternalTest],
    benchmarks: [InternalBenchmark],
    examples: [InternalExample],
    fuzz_targets: [InternalFuzzTarget]) -> integer {
    let mutable m = testing_ext_main_start(tests, benchmarks, examples, fuzz_targets)
    return testing_ext_m_run(m)
}

function testing_ext_fuzz_run(mutable f: TestingF, values: [integer]) -> boolean {
    testing_ext_f_add(f, values)
    when f.fuzz_func is {
        Option.some(value: target) => {
            target(f)
            return not f.state.failed
        }
        Option.none => { return false }
    }
}
