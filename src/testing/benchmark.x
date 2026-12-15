// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/testing/benchmark.x
module testing

import context
import flag
import fmt
import internal.sysinfo
import io
import math
import os
import runtime
import slices
import strconv
import strings
import sync
import sync.atomic
import time
import unicode

function init_benchmark_flags() {
    match_benchmarks = flag::string_val("test.bench", "", "run only benchmarks matching `regexp`")
    benchmark_memory = flag::bool_val("test.benchmem", false, "print memory allocations for benchmarks")
    flag::var(&bench_time, "test.benchtime", "run each benchmark for duration `d` or N times if `d` is of the form Nx")
}

let mutable match_benchmarks: &string

let mutable benchmark_memory: &boolean

let mutable bench_time = DurationOrCountFlag { d: 1 * time::SECOND }

struct DurationOrCountFlag {
    d: time::Duration,
    n: integer,
    allow_zero: boolean,
}

export function (f: &DurationOrCountFlag).string() -> string {
    if f.n > 0 {
        return fmt::sprintf("%dx", f.n)
    }
    return f.d.string()
}

export function (mutable f: &DurationOrCountFlag).set(s: string) -> Error {
    if strings::has_suffix(s, "x") {
        let (n, err) = strconv::parse_int(s[..<s.length() - 1], 10, 0)
        if err != nil or n < 0 or (not f.allow_zero and n == 0) {
            return fmt::errorf("invalid count")
        }
        *f = DurationOrCountFlag { n: n as integer }
        return nil
    }
    let (d, err) = time::parse_duration(s)
    if err != nil or d < 0 or (not f.allow_zero and d == 0) {
        return fmt::errorf("invalid duration")
    }
    *f = DurationOrCountFlag { d: d }
    return nil
}

// Global lock to ensure only one benchmark runs at a time.
let mutable benchmark_lock: sync::Mutex

// Used for every benchmark for measuring memory.
let mutable mem_stats: runtime::MemStats

// InternalBenchmark is an internal type but exported because it is cross-package;
// it is part of the implementation of the "go test" command.
export struct InternalBenchmark {
    export name: string,
    export f: (&B) -> unit,
}

// B is a type passed to `benchmark` functions to manage benchmark
// timing and control the number of iterations.
// A benchmark ends when its Benchmark function returns or calls any of the methods
// `B.fail_now`, `B.fatal`, `B.fatalf`, `B.skip_now`, `B.skip`, or `B.skipf`.
// Those methods must be called only from the task running the Benchmark function.
// The other reporting methods, such as the variations of `B.log` and `B.error`,
// may be called simultaneously from multiple tasks.
// Like in tests, benchmark logs are accumulated during execution
// and dumped to standard output when done. Unlike in tests, benchmark logs
// are always printed, so as not to hide output whose existence may be
// affecting benchmark results.
export struct B {
    common: Common,
    import_path: string,
    bstate: &BenchState,
    export n: integer,
    previous_n: integer,
    previous_duration: time::Duration,
    bench_func: (&B) -> unit,
    bench_time: DurationOrCountFlag,
    bytes: int64,
    missing_bytes: boolean,
    timer_on: boolean,
    show_alloc_result: boolean,
    result: BenchmarkResult,
    parallelism: integer,
    start_allocs: uint64,
    start_bytes: uint64,
    net_allocs: uint64,
    net_bytes: uint64,
    extra: {string: float},
    loop_field: struct { n: uint64, i: uint64, done: boolean },
}

export function (self_recv: &B).artifact_dir() -> string {
    return self_recv.common.artifact_dir()
}

export function (self_recv: &B).attr(key: string, value: string) {
    self_recv.common.attr(key, value)
}

export function (self_recv: &B).chdir(dir: string) {
    self_recv.common.chdir(dir)
}

export function (self_recv: &B).cleanup(f: () -> unit) {
    self_recv.common.cleanup(f)
}

export function (self_recv: &B).context() -> context::Context {
    return self_recv.common.context()
}

export function (self_recv: &B).error(args: any...) {
    self_recv.common.error(args...)
}

export function (self_recv: &B).errorf(format: string, args: any...) {
    self_recv.common.errorf(format, args...)
}

export function (self_recv: &B).fail() {
    self_recv.common.fail()
}

export function (self_recv: &B).fail_now() {
    self_recv.common.fail_now()
}

export function (self_recv: &B).failed() -> boolean {
    return self_recv.common.failed()
}

export function (self_recv: &B).fatal(args: any...) {
    self_recv.common.fatal(args...)
}

export function (self_recv: &B).fatalf(format: string, args: any...) {
    self_recv.common.fatalf(format, args...)
}

export function (self_recv: &B).helper() {
    self_recv.common.helper_skip(3)
}

export function (self_recv: &B).log(args: any...) {
    self_recv.common.log(args...)
}

export function (self_recv: &B).logf(format: string, args: any...) {
    self_recv.common.logf(format, args...)
}

export function (self_recv: &B).name() -> string {
    return self_recv.common.name()
}

export function (self_recv: &B).output() -> io::Writer {
    return self_recv.common.output()
}

export function (self_recv: &B).setenv(key: string, value: string) {
    self_recv.common.setenv(key, value)
}

export function (self_recv: &B).skip(args: any...) {
    self_recv.common.skip(args...)
}

export function (self_recv: &B).skip_now() {
    self_recv.common.skip_now()
}

export function (self_recv: &B).skipf(format: string, args: any...) {
    self_recv.common.skipf(format, args...)
}

export function (self_recv: &B).skipped() -> boolean {
    return self_recv.common.skipped()
}

export function (self_recv: &B).temp_dir() -> string {
    return self_recv.common.temp_dir()
}

function (self_recv: &B).call_site(skip: integer) -> string {
    return self_recv.common.call_site(skip)
}

function (self_recv: &B).check_fuzz_fn(name: string) {
    self_recv.common.check_fuzz_fn(name)
}

function (self_recv: &B).check_races() -> int64 {
    return self_recv.common.check_races()
}

function (self_recv: &B).destination() -> &Common {
    return self_recv.common.destination()
}

function (self_recv: &B).flush_partial() {
    self_recv.common.flush_partial()
}

function (self_recv: &B).flush_to_parent(test_name: string, format: string, args: any...) {
    self_recv.common.flush_to_parent(test_name, format, args...)
}

function (self_recv: &B).frame_skip(skip: integer) -> runtime::Frame {
    return self_recv.common.frame_skip(skip)
}

function (self_recv: &B).log_inner(s: string, is_err: boolean) {
    self_recv.common.log_inner(s, is_err)
}

function (self_recv: &B).make_artifact_dir() -> (string, Error) {
    return self_recv.common.make_artifact_dir()
}

function (self_recv: &B).make_temp_dir() -> (string, Error) {
    return self_recv.common.make_temp_dir()
}

function (self_recv: &B).private() {
    self_recv.common.private()
}

function (self_recv: &B).relative_artifact_base() -> string {
    return self_recv.common.relative_artifact_base()
}

function (self_recv: &B).reset_races() {
    self_recv.common.reset_races()
}

function (self_recv: &B).run_cleanup(ph: PanicHandling) -> any {
    return self_recv.common.run_cleanup(ph)
}

function (self_recv: &B).set_output_writer() {
    self_recv.common.set_output_writer()
}

function (self_recv: &B).set_ran() {
    self_recv.common.set_ran()
}

// B.start_timer starts timing a test. This function is called automatically
// before a benchmark starts, but it can also be used to resume timing after
// a call to `B.stop_timer`.
export function (mutable b: &B).start_timer() {
    if not b.timer_on {
        runtime::read_mem_stats(&mem_stats)
        b.start_allocs = mem_stats.mallocs
        b.start_bytes = mem_stats.total_alloc
        b.common.start = high_precision_time_now_inner()
        b.timer_on = true
        b.loop_field.i &= ~(LOOP_POISON_TIMER as uint64)
    }
}

// B.stop_timer stops timing a test. This can be used to pause the timer
// while performing steps that you don't want to measure.
export function (mutable b: &B).stop_timer() {
    if b.timer_on {
        b.common.duration += high_precision_time_since(b.common.start)
        runtime::read_mem_stats(&mem_stats)
        b.net_allocs += mem_stats.mallocs - b.start_allocs
        b.net_bytes += mem_stats.total_alloc - b.start_bytes
        b.timer_on = false
        b.loop_field.i |= LOOP_POISON_TIMER
    }
}

// B.reset_timer zeroes the elapsed benchmark time and memory allocation counters
// and deletes user-reported metrics.
// It does not affect whether the timer is running.
export function (mutable b: &B).reset_timer() {
    if b.extra == nil {
        b.extra = ({string: float})::with_capacity(16)
    } else {
        b.extra.clear()
    }
    if b.timer_on {
        runtime::read_mem_stats(&mem_stats)
        b.start_allocs = mem_stats.mallocs
        b.start_bytes = mem_stats.total_alloc
        b.common.start = high_precision_time_now_inner()
    }
    b.common.duration = 0
    b.net_allocs = 0
    b.net_bytes = 0
}

// B.set_bytes records the number of bytes processed in a single operation.
// If this is called, the benchmark will report ns/op and MB/s.
export function (mutable b: &B).set_bytes(n: int64) {
    b.bytes = n
}

// B.report_allocs enables malloc statistics for this benchmark.
// It is equivalent to setting -test.benchmem, but it only affects the
// benchmark function that calls ReportAllocs.
export function (mutable b: &B).report_allocs() {
    b.show_alloc_result = true
}

// B.run_n runs a single benchmark for the specified number of iterations.
function (mutable b: &B).run_n(n: integer) {
    benchmark_lock.lock()
    defer benchmark_lock.unlock()
    let (ctx, cancel_ctx) = context::with_cancel(context::background())
    defer function() {
        b.common.run_cleanup(NORMAL_PANIC)
        b.common.check_races()
    }()
    runtime::gc()
    b.common.reset_races()
    b.n = n
    b.loop_field.n = 0
    b.loop_field.i = 0
    b.loop_field.done = false
    b.common.ctx = ctx
    b.common.cancel_ctx = cancel_ctx
    b.parallelism = 1
    b.reset_timer()
    b.start_timer()
    b.bench_func(b)
    b.stop_timer()
    b.previous_n = n
    b.previous_duration = b.common.duration
    if b.loop_field.n > 0 and not b.loop_field.done and not b.common.failed_field {
        b.common.error("benchmark function returned without B.Loop() == false (break or return in loop?)")
    }
}

// B.run1 runs the first iteration of benchFunc. It reports whether more
// iterations of this benchmarks should be run.
function (mutable b: &B).run1() -> boolean {
    {
        let mutable bstate = b.bstate
        if bstate != nil {
            {
                let n = b.common.name_field.length() + bstate.ext_len + 1
                if n > bstate.max_len {
                    bstate.max_len = n + 8
                }
            }
        }
    }
    concurrently { function() {
        defer function() {
            b.common.signal.send(true)
        }()
        b.run_n(1)
    }() }
    b.common.signal.receive()
    if b.common.failed_field {
        fmt::fprintf(b.common.w, "%s--- FAIL: %s\n%s", b.common.chatty.prefix(), b.common.name_field, b.common.output_field)
        return false
    }
    b.common.mu.r_lock()
    let finished = b.common.finished
    b.common.mu.r_unlock()
    if b.common.has_sub.load() or finished {
        let mutable tag = "BENCH"
        if b.common.skipped_field {
            tag = "SKIP"
        }
        if b.common.chatty != nil and (b.common.output_field.length() > 0 or finished) {
            b.trim_output()
            fmt::fprintf(b.common.w, "%s--- %s: %s\n%s", b.common.chatty.prefix(), tag, b.common.name_field, b.common.output_field)
        }
        return false
    }
    return true
}

let mutable labels_once: sync::Once

// B.run_inner executes the benchmark in a separate task, including all of its
// subbenchmarks. b must not have subbenchmarks.
function (mutable b: &B).run_inner() {
    labels_once.do(function() {
        fmt::fprintf(b.common.w, "goos: %s\n", runtime::GOOS)
        fmt::fprintf(b.common.w, "goarch: %s\n", runtime::GOARCH)
        if b.import_path != "" {
            fmt::fprintf(b.common.w, "pkg: %s\n", b.import_path)
        }
        {
            let cpu = sysinfo::cpu_name()
            if cpu != "" {
                fmt::fprintf(b.common.w, "cpu: %s\n", cpu)
            }
        }
    })
    if b.bstate != nil {
        b.bstate.process_bench(b)
    } else {
        b.do_bench()
    }
}

function (mutable b: &B).do_bench() -> BenchmarkResult {
    concurrently { b.launch() }
    b.common.signal.receive()
    return b.result
}

// Don't run more than 1e9 times. (This also keeps n in int range on 32 bit platforms.)
const MAX_BENCH_PREDICT_ITERS = 1_000_000_000

function predict_n(goalns: int64, prev_iters: int64, mutable prevns: int64, last: int64) -> integer {
    if prevns == 0 {
        prevns = 1
    }
    let mutable n = goalns * prev_iters / prevns
    n += n / 5
    n = min(n, 100 * last)
    n = max(n, last + 1)
    n = min(n, MAX_BENCH_PREDICT_ITERS)
    return n as integer
}

// B.launch launches the benchmark function. It gradually increases the number
// of benchmark iterations until the benchmark runs for the requested benchtime.
// launch is run by the doBench function as a separate task.
// run1 must have been called on b.
function (mutable b: &B).launch() {
    defer function() {
        b.common.signal.send(true)
    }()
    if b.loop_field.n == 0 {
        if b.bench_time.n > 0 {
            if b.bench_time.n > 1 {
                b.run_n(b.bench_time.n)
            }
        } else {
            let d = b.bench_time.d
            {
                let mutable n = 1 as int64
                while not b.common.failed_field and b.common.duration < d and n < 1e9 {
                    let last = n
                    let goalns = d.nanoseconds()
                    let prev_iters = b.n as int64
                    n = predict_n(goalns, prev_iters, b.common.duration.nanoseconds(), last) as int64
                    b.run_n(n as integer)
                }
            }
        }
    }
    b.result = BenchmarkResult {
        n: b.n,
        t: b.common.duration,
        bytes: b.bytes,
        mem_allocs: b.net_allocs,
        mem_bytes: b.net_bytes,
        extra: b.extra,
    }
}

// B.elapsed returns the measured elapsed time of the benchmark.
// The duration reported by Elapsed matches the one measured by
// `B.start_timer`, `B.stop_timer`, and `B.reset_timer`.
export function (b: &B).elapsed() -> time::Duration {
    let mutable d = b.common.duration
    if b.timer_on {
        d += high_precision_time_since(b.common.start)
    }
    return d
}

// B.report_metric adds "n unit" to the reported benchmark results.
// If the metric is per-iteration, the caller should divide by b.N,
// and by convention units should end in "/op".
// ReportMetric overrides any previously reported value for the same unit.
// ReportMetric panics if unit is the empty string or if unit contains
// any whitespace.
// If unit is a unit normally reported by the benchmark framework itself
// (such as "allocs/op"), ReportMetric will override that metric.
// Setting "ns/op" to 0 will suppress that built-in metric.
export function (mutable b: &B).report_metric(n: float, unit_val: string) {
    if unit_val == "" {
        panic("metric unit must not be empty")
    }
    if strings::index_func(unit_val, unicode::is_space) >= 0 {
        panic("metric unit must not contain whitespace")
    }
    b.extra[unit_val] = n
}

function (mutable b: &B).stop_or_scale_b_loop() -> boolean {
    let t = b.elapsed()
    if t >= b.bench_time.d {
        return false
    }
    let goalns = b.bench_time.d.nanoseconds()
    let prev_iters = b.loop_field.n as int64
    b.loop_field.n = predict_n(goalns, prev_iters, t.nanoseconds(), prev_iters) as uint64
    if b.loop_field.n & LOOP_POISON_MASK != 0 {
        panic("loop iteration target overflow")
    }
    return prev_iters as uint64 < b.loop_field.n
}

function (mutable b: &B).loop_slow_path() -> boolean {
    if not b.timer_on {
        b.common.fatal("B.Loop called with timer stopped")
    }
    if b.loop_field.i & LOOP_POISON_MASK != 0 {
        panic(fmt::sprintf("unknown loop stop condition: %#x", b.loop_field.i))
    }
    if b.loop_field.n == 0 {
        if b.bench_time.n > 0 {
            b.loop_field.n = b.bench_time.n as uint64
        } else {
            b.loop_field.n = 1
        }
        b.n = 0
        b.reset_timer()
        b.loop_field.i += 1
        return true
    }
    let mutable more: boolean = false
    if b.bench_time.n > 0 {
        if b.loop_field.i != b.bench_time.n as uint64 {
            panic(fmt::sprintf("iteration count %d < fixed target %d", b.loop_field.i, b.bench_time.n))
        }
        more = false
    } else {
        more = b.stop_or_scale_b_loop()
    }
    if not more {
        b.stop_timer()
        b.n = b.loop_field.n as integer
        b.loop_field.done = true
        return false
    }
    b.loop_field.i += 1
    return true
}

// B.loop returns true as long as the benchmark should continue running.
// A typical benchmark is structured like:
// func Benchmark(b *testing.B) {
// ... setup ...
// for b.Loop() {
// ... code to measure ...
// }
// ... cleanup ...
// }
// Loop resets the benchmark timer the first time it is called in a benchmark,
// so any setup performed prior to starting the benchmark loop does not count
// toward the benchmark measurement. Likewise, when it returns false, it stops
// the timer so cleanup code is not measured.
// Within the body of a "for b.Loop() { ... }" loop, arguments to and
// results from function calls and assigned variables within the loop are kept
// alive, preventing the compiler from fully optimizing away the loop body.
// Currently, this is implemented as a compiler transformation that wraps such
// variables with a runtime.KeepAlive intrinsic call. This applies only to
// statements syntactically between the curly braces of the loop, and the loop
// condition must be written exactly as "b.Loop()".
// After Loop returns false, b.N contains the total number of iterations that
// ran, so the benchmark may use b.N to compute other average metrics.
// Prior to the introduction of Loop, benchmarks were expected to contain an
// explicit loop from 0 to b.N. Benchmarks should either use Loop or contain a
// loop to b.N, but not both. Loop offers more automatic management of the
// benchmark timer, and runs each benchmark function only once per measurement,
// whereas b.N-based benchmarks must run the benchmark function (and any
// associated setup and cleanup) several times.
export function (mutable b: &B).loop() -> boolean {
    if b.loop_field.i < b.loop_field.n {
        b.loop_field.i += 1
        return true
    }
    return b.loop_slow_path()
}

const LOOP_POISON_TIMER: uint64 = 9223372036854775808

// LOOP_POISON_MASK is the set of all loop poison bits. (iota-1) is the index
// of the bit we just set, from which we recreate that bit mask. We subtract
// 1 to set all of the bits below that bit, then complement the result to
// get the mask. Sorry, not sorry.
const LOOP_POISON_MASK: uint64 = 9223372036854775808

// BenchmarkResult contains the results of a benchmark run.
export struct BenchmarkResult {
    export n: integer,
    export t: time::Duration,
    export bytes: int64,
    export mem_allocs: uint64,
    export mem_bytes: uint64,
    export extra: {string: float},
}

// BenchmarkResult.ns_per_op returns the "ns/op" metric.
export function (r: BenchmarkResult).ns_per_op() -> int64 {
    {
        let (v, ok) = r.extra["ns/op"]
        if ok {
            return v as int64
        }
    }
    if r.n <= 0 {
        return 0
    }
    return r.t.nanoseconds() / (r.n as int64)
}

// BenchmarkResult.mb_per_sec returns the "MB/s" metric.
function (r: BenchmarkResult).mb_per_sec() -> float {
    {
        let (v, ok) = r.extra["MB/s"]
        if ok {
            return v
        }
    }
    if r.bytes <= 0 or r.t <= 0 or r.n <= 0 {
        return 0
    }
    return (r.bytes as float) * (r.n as float) / 1e6 / r.t.seconds()
}

// BenchmarkResult.allocs_per_op returns the "allocs/op" metric,
// which is calculated as r.MemAllocs / r.N.
export function (r: BenchmarkResult).allocs_per_op() -> int64 {
    {
        let (v, ok) = r.extra["allocs/op"]
        if ok {
            return v as int64
        }
    }
    if r.n <= 0 {
        return 0
    }
    return (r.mem_allocs as int64) / (r.n as int64)
}

// BenchmarkResult.alloced_bytes_per_op returns the "B/op" metric,
// which is calculated as r.MemBytes / r.N.
export function (r: BenchmarkResult).alloced_bytes_per_op() -> int64 {
    {
        let (v, ok) = r.extra["B/op"]
        if ok {
            return v as int64
        }
    }
    if r.n <= 0 {
        return 0
    }
    return (r.mem_bytes as int64) / (r.n as int64)
}

// BenchmarkResult.string returns a summary of the benchmark results.
// It follows the benchmark result line format from
// https://golang.org/design/14313-benchmark-format, not including the
// benchmark name.
// Extra metrics override built-in metrics of the same name.
// String does not include allocs/op or B/op, since those are reported
// by `BenchmarkResult.mem_string`.
export function (r: BenchmarkResult).string() -> string {
    let mutable buf = &strings::Builder {}
    fmt::fprintf(buf, "%8d", r.n)
    let (mutable ns, ok) = r.extra["ns/op"]
    if not ok {
        ns = (r.t.nanoseconds() as float) / (r.n as float)
    }
    if ns != 0 {
        buf.write_byte('\t')
        pretty_print_inner(buf, ns, "ns/op")
    }
    {
        let mbs = r.mb_per_sec()
        if mbs != 0 {
            fmt::fprintf(buf, "\t%7.2f MB/s", mbs)
        }
    }
    let mutable extra_keys: [string] = nil
    for k in r.extra.keys() {
        when k is {
            "ns/op" | "MB/s" | "B/op" | "allocs/op" => {
                continue
            }
        }
        extra_keys = extra_keys.appending(k)
    }
    slices::sort(extra_keys)
    for k in extra_keys {
        buf.write_byte('\t')
        pretty_print_inner(buf, r.extra[k], k)
    }
    return buf.string()
}

function pretty_print_inner(w: io::Writer, x: float, unit_val: string) {
    let mutable format: string = ""
    {
        let y = math::abs(x)
        when {
            y == 0 or y >= 999.95 => {
                format = "%10.0f %s"
            }
            y >= 99.995 => {
                format = "%12.1f %s"
            }
            y >= 9.9995 => {
                format = "%13.2f %s"
            }
            y >= 0.99995 => {
                format = "%14.3f %s"
            }
            y >= 0.099995 => {
                format = "%15.4f %s"
            }
            y >= 0.0099995 => {
                format = "%16.5f %s"
            }
            y >= 0.00099995 => {
                format = "%17.6f %s"
            }
            _ => {
                format = "%18.7f %s"
            }
        }
    }
    fmt::fprintf(w, format, x, unit_val)
}

// BenchmarkResult.mem_string returns r.AllocedBytesPerOp and r.AllocsPerOp in the same format as 'go test'.
export function (r: BenchmarkResult).mem_string() -> string {
    return fmt::sprintf("%8d B/op\t%8d allocs/op", r.alloced_bytes_per_op(), r.allocs_per_op())
}

// benchmark_name returns full name of benchmark including procs suffix.
function benchmark_name(name: string, n: integer) -> string {
    if n != 1 {
        return fmt::sprintf("%s-%d", name, n)
    }
    return name
}

struct BenchState {
    match: &Matcher,
    max_len: integer,
    ext_len: integer,
}

// run_benchmarks is an internal function but exported because it is cross-package;
// it is part of the implementation of the "go test" command.
export function run_benchmarks(match_string: (string, string) -> (boolean, Error), benchmarks: [InternalBenchmark]) {
    run_benchmarks_inner("", match_string, benchmarks)
}

function run_benchmarks_inner(import_path: string, match_string: (string, string) -> (boolean, Error), benchmarks: [InternalBenchmark]) -> boolean {
    if (*match_benchmarks).length() == 0 {
        return true
    }
    let mutable maxprocs = 1
    for procs in cpu_list {
        if procs > maxprocs {
            maxprocs = procs
        }
    }
    let mutable bstate = &BenchState { match: new_matcher(match_string, *match_benchmarks, "-test.bench", *skip), ext_len: benchmark_name("", maxprocs).length() }
    let mutable bs: [InternalBenchmark] = nil
    for benchmark in benchmarks {
        {
            let (_, matched, _) = bstate.match.full_name(nil, benchmark.name)
            if matched {
                bs = bs.appending(benchmark)
                let bench_name = benchmark_name(benchmark.name, maxprocs)
                {
                    let l = bench_name.length() + bstate.ext_len + 1
                    if l > bstate.max_len {
                        bstate.max_len = l
                    }
                }
            }
        }
    }
    let mutable main = &B {
        common: Common { name_field: "Main", w: os::stdout, bench: true },
        import_path: import_path,
        bench_func: function(mutable b: &B) {
            for benchmark in bs {
                b.run(benchmark.name, benchmark.f)
            }
        },
        bench_time: bench_time,
        bstate: bstate,
    }
    if verbose() {
        main.common.chatty = new_chatty_printer(main.common.w)
    }
    main.run_n(1)
    return not main.common.failed_field
}

// BenchState.process_bench runs bench b for the configured CPU counts and prints the results.
function (s: &BenchState).process_bench(mutable b: &B) {
    for (i, procs) in cpu_list {
        {
            let mutable j = 0 as uint
            while j < *count {
                runtime::gomaxprocs(procs)
                let bench_name = benchmark_name(b.common.name_field, procs)
                if b.common.chatty == nil {
                    fmt::fprintf(b.common.w, "%-*s\t", s.max_len, bench_name)
                }
                if i > 0 or j > 0 {
                    b = &B { common: Common {
                        signal: Channel<boolean>::new(),
                        name_field: b.common.name_field,
                        w: b.common.w,
                        chatty: b.common.chatty,
                        bench: true,
                    }, bench_func: b.bench_func, bench_time: b.bench_time }
                    b.common.set_output_writer()
                    b.run1()
                }
                let r = b.do_bench()
                if b.common.failed_field {
                    fmt::fprintf(b.common.w, "%s--- FAIL: %s\n%s", b.common.chatty.prefix(), bench_name, b.common.output_field)
                    j += 1
                    continue
                }
                let mutable results = r.string()
                if b.common.chatty != nil {
                    fmt::fprintf(b.common.w, "%-*s\t", s.max_len, bench_name)
                }
                if *benchmark_memory or b.show_alloc_result {
                    results += "\t" + r.mem_string()
                }
                fmt::fprintln(b.common.w, results)
                if b.common.output_field.length() > 0 {
                    b.trim_output()
                    fmt::fprintf(b.common.w, "%s--- BENCH: %s\n%s", b.common.chatty.prefix(), bench_name, b.common.output_field)
                }
                {
                    let p = runtime::gomaxprocs(-1)
                    if p != procs {
                        fmt::fprintf(os::stderr, "testing: %s left GOMAXPROCS set to %d\n", bench_name, p)
                    }
                }
                if b.common.chatty != nil and b.common.chatty.json {
                    b.common.chatty.updatef("", "=== NAME  %s\n", "")
                }
                j += 1
            }
        }
    }
}

// If hideStdoutForTesting is true, Run does not print the benchName.
// This avoids a spurious print during 'go test' on package testing itself,
// which invokes b.Run in its own tests (see sub_test.go).
let hide_stdout_for_testing = false

// B.run benchmarks f as a subbenchmark with the given name. It reports
// whether there were any failures.
// A subbenchmark is like any other benchmark. A benchmark that calls Run at
// least once will not be measured itself and will be called once with N=1.
export function (mutable b: &B).run(name: string, f: (&B) -> unit) -> boolean {
    b.common.has_sub.store(true)
    benchmark_lock.unlock()
    defer benchmark_lock.lock()
    let mutable bench_name = b.common.name_field
    let mutable ok = true
    let mutable partial = false
    if b.bstate != nil {
        (bench_name, ok, partial) = b.bstate.match.full_name(&b.common, name)
    }
    if not ok {
        return true
    }
    let pc: [uintptr; MAX_STACK_LEN] = ([uintptr; 50])::zero()
    let n = runtime::callers(2, pc[..])
    let mutable sub = &B {
        common: Common {
            signal: Channel<boolean>::new(),
            name_field: bench_name,
            parent: &b.common,
            level: b.common.level + 1,
            creator: pc[..<n],
            w: b.common.w,
            chatty: b.common.chatty,
            bench: true,
        },
        import_path: b.import_path,
        bench_func: f,
        bench_time: b.bench_time,
        bstate: b.bstate,
    }
    sub.common.set_output_writer()
    if partial {
        sub.common.has_sub.store(true)
    }
    if b.common.chatty != nil {
        labels_once.do(function() {
            fmt::printf("goos: %s\n", runtime::GOOS)
            fmt::printf("goarch: %s\n", runtime::GOARCH)
            if b.import_path != "" {
                fmt::printf("pkg: %s\n", b.import_path)
            }
            {
                let cpu = sysinfo::cpu_name()
                if cpu != "" {
                    fmt::printf("cpu: %s\n", cpu)
                }
            }
        })
        if not hide_stdout_for_testing {
            if b.common.chatty.json {
                b.common.chatty.updatef(bench_name, "=== RUN   %s\n", bench_name)
            }
            fmt::println(bench_name)
        }
    }
    if sub.run1() {
        sub.run_inner()
    }
    b.add(sub.result)
    return not sub.common.failed_field
}

// B.add simulates running benchmarks in sequence in a single iteration. It is
// used to give some meaningful results in case func Benchmark is used in
// combination with Run.
function (mutable b: &B).add(other: BenchmarkResult) {
    let mutable r = &b.result
    r.n = 1
    r.t += other.ns_per_op() as time::Duration
    if other.bytes == 0 {
        b.missing_bytes = true
        r.bytes = 0
    }
    if not b.missing_bytes {
        r.bytes += other.bytes
    }
    r.mem_allocs += other.allocs_per_op() as uint64
    r.mem_bytes += other.alloced_bytes_per_op() as uint64
}

// B.trim_output shortens the output from a benchmark, which can be very long.
function (mutable b: &B).trim_output() {
    // The output is likely to appear multiple times because the benchmark
    // is run multiple times, but at least it will be seen. This is not a big deal
    // because benchmarks rarely print, but just in case, we trim it if it's too long.
    const MAX_NEWLINES = 10
    {
        let mutable nl_count = 0
        let mutable j = 0
        while j < b.common.output_field.length() {
            if b.common.output_field[j] == '\n' {
                nl_count += 1
                if nl_count >= MAX_NEWLINES {
                    b.common.output_field = b.common.output_field[..<j].extend("\n\t... [output truncated]\n")
                    break
                }
            }
            j += 1
        }
    }
}

// A PB is used by RunParallel for running parallel benchmarks.
export struct PB {
    global_n: &atomic::Uint64,
    grain: uint64,
    cache: uint64,
    b_n: uint64,
}

// PB.next reports whether there are more iterations to execute.
export function (mutable pb: &PB).next() -> boolean {
    if pb.cache == 0 {
        let n = pb.global_n.add(pb.grain)
        if n <= pb.b_n {
            pb.cache = pb.grain
        } else if n < pb.b_n + pb.grain {
            pb.cache = pb.b_n + pb.grain - n
        } else {
            return false
        }
    }
    pb.cache -= 1
    return true
}

// B.run_parallel runs a benchmark in parallel.
// It creates multiple tasks and distributes b.N iterations among them.
// The number of tasks defaults to GOMAXPROCS. To increase parallelism for
// non-CPU-bound benchmarks, call `B.set_parallelism` before RunParallel.
// RunParallel is usually used with the go test -cpu flag.
// The body function will be run in each task. It should set up any
// task-local state and then iterate until pb.Next returns false.
// It should not use the `B.start_timer`, `B.stop_timer`, or `B.reset_timer` functions,
// because they have global effect. It should also not call `B.run`.
// RunParallel reports ns/op values as wall time for the benchmark as a whole,
// not the sum of wall time or CPU time over each parallel task.
export function (mutable b: &B).run_parallel(body: (&PB) -> unit) {
    if b.n == 0 {
        return
    }
    let mutable grain = 0 as uint64
    if b.previous_n > 0 and b.previous_duration > 0 {
        grain = 1e5 * (b.previous_n as uint64) / (b.previous_duration as uint64)
    }
    if grain < 1 {
        grain = 1
    }
    if grain > 1e4 {
        grain = 1e4
    }
    let mutable n = atomic::Uint64 {}
    let num_procs = b.parallelism * runtime::gomaxprocs(0)
    let mutable wg = sync::WaitGroup {}
    wg.add(num_procs)
    {
        let mutable p = 0
        while p < num_procs {
            concurrently { function() {
                defer wg.done()
                let pb = &PB { global_n: &n, grain: grain, b_n: b.n as uint64 }
                body(pb)
            }() }
            p += 1
        }
    }
    wg.wait()
    if n.load() <= b.n as uint64 and not b.common.failed() {
        b.common.fatal("RunParallel: body exited without pb.Next() == false")
    }
}

// B.set_parallelism sets the number of tasks used by `B.run_parallel` to p*GOMAXPROCS.
// There is usually no need to call SetParallelism for CPU-bound benchmarks.
// If p is less than 1, this call will have no effect.
export function (mutable b: &B).set_parallelism(p: integer) {
    if p >= 1 {
        b.parallelism = p
    }
}

// benchmark benchmarks a single function. It is useful for creating
// custom benchmarks that do not use the "go test" command.
// If f depends on testing flags, then `init` must be used to register
// those flags before calling Benchmark and before calling `flag::parse`.
// If f calls Run, the result will be an estimate of running all its
// subbenchmarks that don't call Run in sequence in a single benchmark.
export function benchmark(f: (&B) -> unit) -> BenchmarkResult {
    let mutable b = &B { common: Common { signal: Channel<boolean>::new(), w: Discard {} }, bench_func: f, bench_time: bench_time }
    b.common.set_output_writer()
    if b.run1() {
        b.run_inner()
    }
    return b.result
}

struct Discard {}

export function (Discard).write(b: [byte]) -> (integer, Error) {
    return (b.length(), nil)
}
