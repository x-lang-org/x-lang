// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fuzz provides common fuzzing functionality for tests built with
// "go test" and for programs that use fuzzing functionality in the testing
// package.

// Translated from go1.27.5 src/internal/fuzz/fuzz.go
module fuzz

import bytes
import context
import crypto.sha256
import errors
import fmt
import internal.godebug
import io
import math.bits
import os
import path.filepath
import reflect
import runtime
import strings
import time

// CoordinateFuzzingOpts is a set of arguments for CoordinateFuzzing.
// The zero value is valid for each field unless specified otherwise.
export struct CoordinateFuzzingOpts {
    export log: io::Writer,
    export timeout: time::Duration,
    export limit: int64,
    export minimize_timeout: time::Duration,
    export minimize_limit: int64,
    export parallel: integer,
    export seed: [CorpusEntry],
    export types: [reflect::Type],
    export corpus_dir: string,
    export cache_dir: string,
}

// coordinate_fuzzing creates several worker processes and communicates with
// them to test random inputs that could trigger crashes and expose bugs.
// The worker processes run the same binary in the same directory with the
// same environment variables as the coordinator process. Workers also run
// with the same arguments as the coordinator, except with the -test.fuzzworker
// flag prepended to the argument list.
// If a crash occurs, the function will return an error containing information
// about the crash, which can be reported to the user.
export function coordinate_fuzzing(mutable ctx: context::Context, mutable opts: CoordinateFuzzingOpts) -> Error {
    let mutable err: Error = nil
    {
        let err = ctx.err()
        if err != nil {
            return err
        }
    }
    if opts.log == nil {
        opts.log = io::discard
    }
    if opts.parallel == 0 {
        opts.parallel = runtime::gomaxprocs(0)
    }
    if opts.limit > 0 and opts.parallel as int64 > opts.limit {
        opts.parallel = opts.limit as integer
    }
    let mutable c: &Coordinator = nil
    (c, err) = new_coordinator(opts)
    if err != nil {
        return err
    }
    if opts.timeout > 0 {
        let mutable cancel: () -> unit = nil
        (ctx, cancel) = context::with_timeout(ctx, opts.timeout)
        defer cancel()
    }
    let (fuzz_ctx, cancel_workers) = context::with_cancel(ctx)
    defer cancel_workers()
    let mutable done_c = ctx.done()
    let mutable fuzz_err: Error = nil
    let mutable stopping = false
    let stop = function(mutable err: Error) {
        if should_print_debug_info() {
            let (_, file, line, ok) = runtime::caller(1)
            if ok {
                c.debug_logf("stop called at %s:%d. stopping: %t", file, line, stopping)
            } else {
                c.debug_logf("stop called at unknown. stopping: %t", stopping)
            }
        }
        if err == ctx.err() or err == fuzz_ctx.err() or is_interrupt_error(err) {
            err = nil
        }
        if err != nil and (fuzz_err == nil or fuzz_err == ctx.err()) {
            fuzz_err = err
        }
        if stopping {
            return
        }
        stopping = true
        cancel_workers()
        done_c = nil
    }
    let mutable crash_written = false
    defer function() {
        if c.crash_minimizing == nil or crash_written {
            return
        }
        let werr = write_to_corpus(&c.crash_minimizing.entry, opts.corpus_dir)
        if werr != nil {
            err = fmt::errorf("%w\n%v", err, werr)
            return
        }
        if err == nil {
            err = &CrashError { path: c.crash_minimizing.entry.path, err: errors::new(c.crash_minimizing.crasher_msg) }
        }
    }()
    let dir = ""
    let bin_path = os::args[0]
    let args = ["-test.fuzzworker"].extend(os::args[1..])
    let env = os::environ()
    let err_c = Channel<Error>::new()
    let mutable workers = ([&Worker])::with_length(opts.parallel)
    for i in 0..<workers.length() {
        let mutable err: Error = nil
        (workers[i], err) = new_worker(c, dir, bin_path, args, env)
        if err != nil {
            return err
        }
    }
    for i in 0..<workers.length() {
        let mutable w = workers[i]
        concurrently { function() {
            let mutable err = w.coordinate(fuzz_ctx)
            if fuzz_ctx.err() != nil or is_interrupt_error(err) {
                err = nil
            }
            let clean_err = w.cleanup()
            if err == nil {
                err = clean_err
            }
            err_c.send(err)
        }() }
    }
    let mutable active_workers = workers.length()
    let mutable stat_ticker = time::new_ticker(3 * time::SECOND)
    defer stat_ticker.stop()
    defer c.log_stats()
    c.log_stats()
    loop {
        if c.opts.limit > 0 and c.count >= c.opts.limit {
            stop(nil)
        }
        let mutable input_c: Channel<FuzzInput> = nil
        let (input, mutable ok) = c.peek_input()
        if ok and c.crash_minimizing == nil and not stopping {
            input_c = c.input_c
        }
        let mutable minimize_c: Channel<FuzzMinimizeInput> = nil
        let mutable minimize_input = FuzzMinimizeInput {}
        (minimize_input, ok) = c.peek_minimize_input()
        if ok and not stopping {
            minimize_c = c.minimize_c
        }
        wait race {
            done_c.receive() => {
                stop(ctx.err())
            }
            let err = err_c.receive() => {
                stop(err)
                active_workers -= 1
                if active_workers == 0 {
                    return fuzz_err
                }
            }
            let mutable result = c.result_c.receive() => {
                if stopping {
                    break
                }
                c.update_stats(result)
                if result.crasher_msg != "" {
                    if c.warmup_run() and result.entry.is_seed {
                        let target = filepath::base(c.opts.corpus_dir)
                        fmt::fprintf(c.opts.log, "failure while testing seed corpus entry: %s/%s\n", target, test_name(result.entry.parent))
                        stop(errors::new(result.crasher_msg))
                        break
                    }
                    if c.can_minimize() and result.can_minimize {
                        if c.crash_minimizing != nil {
                            if should_print_debug_info() {
                                c.debug_logf("found unminimized crasher, skipping in favor of minimizable crasher")
                            }
                            break
                        }
                        c.crash_minimizing = &result
                        fmt::fprintf(c.opts.log, "fuzz: minimizing %d-byte failing input file\n", result.entry.data.length())
                        c.queue_for_minimization(result, nil)
                    } else if not crash_written {
                        let mutable err = write_to_corpus(&result.entry, opts.corpus_dir)
                        if err == nil {
                            crash_written = true
                            err = &CrashError { path: result.entry.path, err: errors::new(result.crasher_msg) }
                        }
                        if should_print_debug_info() {
                            c.debug_logf("found crasher, id: %s, parent: %s, gen: %d, size: %d, exec time: %s", result.entry.path, result.entry.parent, result.entry.generation, result.entry.data.length(), result.entry_duration)
                        }
                        stop(err)
                    }
                } else if result.coverage_data != nil {
                    if c.warmup_run() {
                        if should_print_debug_info() {
                            c.debug_logf("processed an initial input, id: %s, new bits: %d, size: %d, exec time: %s", result.entry.parent, count_bits(diff_coverage(c.coverage_mask, result.coverage_data)), result.entry.data.length(), result.entry_duration)
                        }
                        c.update_coverage(result.coverage_data)
                        c.warmup_input_left -= 1
                        if c.warmup_input_left == 0 {
                            fmt::fprintf(c.opts.log, "fuzz: elapsed: %s, gathering baseline coverage: %d/%d completed, now fuzzing with %d workers\n", c.elapsed(), c.warmup_input_count, c.warmup_input_count, c.opts.parallel)
                            if should_print_debug_info() {
                                c.debug_logf("finished processing input corpus, entries: %d, initial coverage bits: %d", c.corpus.entries.length(), count_bits(c.coverage_mask))
                            }
                        }
                    } else {
                        {
                            let keep_coverage = diff_coverage(c.coverage_mask, result.coverage_data)
                            if keep_coverage != nil {
                                if c.can_minimize() and result.can_minimize and c.crash_minimizing == nil {
                                    c.queue_for_minimization(result, keep_coverage)
                                } else {
                                    let input_size = result.entry.data.length()
                                    let (entry_new, err) = c.add_corpus_entries(true, result.entry)
                                    if err != nil {
                                        stop(err)
                                        break
                                    }
                                    if not entry_new {
                                        if should_print_debug_info() {
                                            c.debug_logf("ignoring duplicate input which increased coverage, id: %s", result.entry.path)
                                        }
                                        break
                                    }
                                    c.update_coverage(keep_coverage)
                                    c.input_queue.enqueue(result.entry)
                                    c.interesting_count += 1
                                    if should_print_debug_info() {
                                        c.debug_logf("new interesting input, id: %s, parent: %s, gen: %d, new bits: %d, total bits: %d, size: %d, exec time: %s", result.entry.path, result.entry.parent, result.entry.generation, count_bits(keep_coverage), count_bits(c.coverage_mask), input_size, result.entry_duration)
                                    }
                                }
                            } else {
                                if should_print_debug_info() {
                                    c.debug_logf("worker reported interesting input that doesn't expand coverage, id: %s, parent: %s, canMinimize: %t", result.entry.path, result.entry.parent, result.can_minimize)
                                }
                            }
                        }
                    }
                } else if c.warmup_run() {
                    c.warmup_input_left -= 1
                    if c.warmup_input_left == 0 {
                        fmt::fprintf(c.opts.log, "fuzz: elapsed: %s, testing seed corpus: %d/%d completed, now fuzzing with %d workers\n", c.elapsed(), c.warmup_input_count, c.warmup_input_count, c.opts.parallel)
                        if should_print_debug_info() {
                            c.debug_logf("finished testing-only phase, entries: %d", c.corpus.entries.length())
                        }
                    }
                }
            }
            input_c.send(input) => {
                c.sent_input(input)
            }
            minimize_c.send(minimize_input) => {
                c.sent_minimize_input(minimize_input)
            }
            stat_ticker.c.receive() => {
                c.log_stats()
            }
        }
    }
}

// CrashError wraps a crasher written to the seed corpus. It saves the name
// of the file where the input causing the crasher was saved. The testing
// framework uses this to report a command to re-run that specific input.
struct CrashError {
    path: string,
    err: Error,
}

export function (e: &CrashError).error() -> string {
    return e.err.error()
}

export function (e: &CrashError).unwrap() -> Error {
    return e.err
}

export function (e: &CrashError).crash_path() -> string {
    return e.path
}

struct Corpus {
    entries: [CorpusEntry],
    hashes: {[byte; sha256::SIZE]: boolean},
}

// Coordinator.add_corpus_entries adds entries to the corpus, and optionally writes the entries
// to the cache directory. If an entry is already in the corpus it is skipped. If
// all of the entries are unique, addCorpusEntries returns true and a nil error,
// if at least one of the entries was a duplicate, it returns false and a nil error.
function (mutable c: &Coordinator).add_corpus_entries(add_to_cache: boolean, entries: [CorpusEntry]...) -> (boolean, Error) {
    let mutable no_dupes = true
    for e in entries {
        let (data, err) = corpus_entry_data(e)
        if err != nil {
            return (false, err)
        }
        let h = sha256::sum256(data)
        if c.corpus.hashes[h] {
            no_dupes = false
            continue
        }
        if add_to_cache {
            {
                let err = write_to_corpus(&e, c.opts.cache_dir)
                if err != nil {
                    return (false, err)
                }
            }
            e.data = nil
        }
        c.corpus.hashes[h] = true
        c.corpus.entries = c.corpus.entries.appending(e)
    }
    return (no_dupes, nil)
}

// CorpusEntry represents an individual input for fuzzing.
// We must use an equivalent type in the testing and testing/internal/testdeps
// packages, but testing can't import this package directly, and we don't want
// to export this type from testing. Instead, we use the same struct type and
// use a type alias (not a defined type) for convenience.
export alias CorpusEntry = struct { export parent: string, export path: string, export data: [byte], export values: [any], export generation: integer, export is_seed: boolean }

// corpus_entry_data returns the raw input bytes, either from the data struct
// field, or from disk.
function corpus_entry_data(ce: CorpusEntry) -> ([byte], Error) {
    if ce.data != nil {
        return (ce.data, nil)
    }
    return os::read_file(ce.path)
}

struct FuzzInput {
    entry: CorpusEntry,
    timeout: time::Duration,
    limit: int64,
    warmup: boolean,
    coverage_data: [byte],
}

struct FuzzResult {
    entry: CorpusEntry,
    crasher_msg: string,
    can_minimize: boolean,
    coverage_data: [byte],
    limit: int64,
    count: int64,
    total_duration: time::Duration,
    entry_duration: time::Duration,
}

struct FuzzMinimizeInput {
    entry: CorpusEntry,
    crasher_msg: string,
    limit: int64,
    timeout: time::Duration,
    keep_coverage: [byte],
}

// Coordinator holds channels that workers can use to communicate with
// the coordinator.
struct Coordinator {
    opts: CoordinateFuzzingOpts,
    start_time: time::Time,
    input_c: Channel<FuzzInput>,
    minimize_c: Channel<FuzzMinimizeInput>,
    result_c: Channel<FuzzResult>,
    count: int64,
    count_last_log: int64,
    time_last_log: time::Time,
    interesting_count: integer,
    warmup_input_count: integer,
    warmup_input_left: integer,
    duration: time::Duration,
    count_waiting: int64,
    corpus: Corpus,
    minimization_allowed: boolean,
    input_queue: Queue,
    minimize_queue: Queue,
    crash_minimizing: &FuzzResult,
    coverage_mask: [byte],
}

function new_coordinator(mutable opts: CoordinateFuzzingOpts) -> (&Coordinator, Error) {
    for i in 0..<opts.seed.length() {
        if opts.seed[i].data == nil and opts.seed[i].values != nil {
            opts.seed[i].data = marshal_corpus_file(opts.seed[i].values...)
        }
    }
    let mutable c = &Coordinator {
        opts: opts,
        start_time: time::now(),
        input_c: Channel<FuzzInput>::new(),
        minimize_c: Channel<FuzzMinimizeInput>::new(),
        result_c: Channel<FuzzResult>::new(),
        time_last_log: time::now(),
        corpus: Corpus { hashes: ({[byte; sha256::SIZE]: boolean})::new() },
    }
    {
        let err = c.read_cache()
        if err != nil {
            return (nil, err)
        }
    }
    if opts.minimize_limit > 0 or opts.minimize_timeout > 0 {
        for t in opts.types {
            if is_minimizable(t) {
                c.minimization_allowed = true
                break
            }
        }
    }
    let cov_size = coverage().length()
    if cov_size == 0 {
        fmt::fprintf(c.opts.log, "warning: the test binary was not built with coverage instrumentation, so fuzzing will run without coverage guidance and may be inefficient\n")
        c.warmup_input_count = c.opts.seed.length()
        for e in c.opts.seed {
            c.input_queue.enqueue(e)
        }
    } else {
        c.warmup_input_count = c.corpus.entries.length()
        for e in c.corpus.entries {
            c.input_queue.enqueue(e)
        }
        c.coverage_mask = ([byte])::with_length(cov_size)
    }
    c.warmup_input_left = c.warmup_input_count
    if c.corpus.entries.length() == 0 {
        fmt::fprintf(c.opts.log, "warning: starting with empty corpus\n")
        let mutable vals: [any] = nil
        for t in opts.types {
            vals = vals.appending(zero_value(t))
        }
        let data = marshal_corpus_file(vals...)
        let h = sha256::sum256(data)
        let name = fmt::sprintf("%x", h[..<4])
        c.add_corpus_entries(false, CorpusEntry { path: name, data: data })
    }
    return (c, nil)
}

function (mutable c: &Coordinator).update_stats(result: FuzzResult) {
    c.count += result.count
    c.count_waiting -= result.limit
    c.duration += result.total_duration
}

function (mutable c: &Coordinator).log_stats() {
    let now = time::now()
    if c.warmup_run() {
        let run_so_far = c.warmup_input_count - c.warmup_input_left
        if coverage_enabled {
            fmt::fprintf(c.opts.log, "fuzz: elapsed: %s, gathering baseline coverage: %d/%d completed\n", c.elapsed(), run_so_far, c.warmup_input_count)
        } else {
            fmt::fprintf(c.opts.log, "fuzz: elapsed: %s, testing seed corpus: %d/%d completed\n", c.elapsed(), run_so_far, c.warmup_input_count)
        }
    } else if c.crash_minimizing != nil {
        fmt::fprintf(c.opts.log, "fuzz: elapsed: %s, minimizing\n", c.elapsed())
    } else {
        let rate = ((c.count - c.count_last_log) as float) / now.sub(c.time_last_log).seconds()
        if coverage_enabled {
            let total = c.warmup_input_count + c.interesting_count
            fmt::fprintf(c.opts.log, "fuzz: elapsed: %s, execs: %d (%.0f/sec), new interesting: %d (total: %d)\n", c.elapsed(), c.count, rate, c.interesting_count, total)
        } else {
            fmt::fprintf(c.opts.log, "fuzz: elapsed: %s, execs: %d (%.0f/sec)\n", c.elapsed(), c.count, rate)
        }
    }
    c.count_last_log = c.count
    c.time_last_log = now
}

// Coordinator.peek_input returns the next value that should be sent to workers.
// If the number of executions is limited, the returned value includes
// a limit for one worker. If there are no executions left, peekInput returns
// a zero value and false.
// peekInput doesn't actually remove the input from the queue. The caller
// must call sentInput after sending the input.
// If the input queue is empty and the coverage/testing-only run has completed,
// queue refills it from the corpus.
function (mutable c: &Coordinator).peek_input() -> (FuzzInput, boolean) {
    if c.opts.limit > 0 and c.count + c.count_waiting >= c.opts.limit {
        return (FuzzInput {}, false)
    }
    if c.input_queue.len == 0 {
        if c.warmup_run() {
            return (FuzzInput {}, false)
        }
        c.refill_input_queue()
    }
    let (entry, ok) = c.input_queue.peek()
    if not ok {
        panic("input queue empty after refill")
    }
    let mutable input = FuzzInput { entry: assert_as<CorpusEntry>(entry), timeout: WORKER_FUZZ_DURATION, warmup: c.warmup_run() }
    if c.coverage_mask != nil {
        input.coverage_data = bytes::clone(c.coverage_mask)
    }
    if input.warmup {
        input.limit = 1
        return (input, true)
    }
    if c.opts.limit > 0 {
        input.limit = c.opts.limit / (c.opts.parallel as int64)
        if c.opts.limit % (c.opts.parallel as int64) > 0 {
            input.limit += 1
        }
        let remaining = c.opts.limit - c.count - c.count_waiting
        if input.limit > remaining {
            input.limit = remaining
        }
    }
    return (input, true)
}

// Coordinator.sent_input updates internal counters after an input is sent to c.inputC.
function (mutable c: &Coordinator).sent_input(input: FuzzInput) {
    c.input_queue.dequeue()
    c.count_waiting += input.limit
}

// Coordinator.refill_input_queue refills the input queue from the corpus after it becomes
// empty.
function (mutable c: &Coordinator).refill_input_queue() {
    for e in c.corpus.entries {
        c.input_queue.enqueue(e)
    }
}

// Coordinator.queue_for_minimization creates a fuzzMinimizeInput from result and adds it
// to the minimization queue to be sent to workers.
function (mutable c: &Coordinator).queue_for_minimization(result: FuzzResult, keep_coverage: [byte]) {
    if should_print_debug_info() {
        c.debug_logf("queueing input for minimization, id: %s, parent: %s, keepCoverage: %t, crasher: %t", result.entry.path, result.entry.parent, keep_coverage != nil, result.crasher_msg != "")
    }
    if result.crasher_msg != "" {
        c.minimize_queue.clear()
    }
    let input = FuzzMinimizeInput { entry: result.entry, crasher_msg: result.crasher_msg, keep_coverage: keep_coverage }
    c.minimize_queue.enqueue(input)
}

// Coordinator.peek_minimize_input returns the next input that should be sent to workers for
// minimization.
function (mutable c: &Coordinator).peek_minimize_input() -> (FuzzMinimizeInput, boolean) {
    if not c.can_minimize() {
        return (FuzzMinimizeInput {}, false)
    }
    let (v, ok) = c.minimize_queue.peek()
    if not ok {
        return (FuzzMinimizeInput {}, false)
    }
    let mutable input = assert_as<FuzzMinimizeInput>(v)
    if c.opts.minimize_timeout > 0 {
        input.timeout = c.opts.minimize_timeout
    }
    if c.opts.minimize_limit > 0 {
        input.limit = c.opts.minimize_limit
    } else if c.opts.limit > 0 {
        if input.crasher_msg != "" {
            input.limit = c.opts.limit
        } else {
            input.limit = c.opts.limit / (c.opts.parallel as int64)
            if c.opts.limit % (c.opts.parallel as int64) > 0 {
                input.limit += 1
            }
        }
    }
    if c.opts.limit > 0 {
        let remaining = c.opts.limit - c.count - c.count_waiting
        if input.limit > remaining {
            input.limit = remaining
        }
    }
    return (input, true)
}

// Coordinator.sent_minimize_input removes an input from the minimization queue after it's
// sent to minimizeC.
function (mutable c: &Coordinator).sent_minimize_input(input: FuzzMinimizeInput) {
    c.minimize_queue.dequeue()
    c.count_waiting += input.limit
}

// Coordinator.warmup_run returns true while the coordinator is running inputs without
// mutating them as a warmup before fuzzing. This could be to gather baseline
// coverage data for entries in the corpus, or to test all of the seed corpus
// for errors before fuzzing begins.
// The coordinator doesn't store coverage data in the cache with each input
// because that data would be invalid when counter offsets in the test binary
// change.
// When gathering coverage, the coordinator sends each entry to a worker to
// gather coverage for that entry only, without fuzzing or minimizing. This
// phase ends when all workers have finished, and the coordinator has a combined
// coverage map.
function (c: &Coordinator).warmup_run() -> boolean {
    return c.warmup_input_left > 0
}

// Coordinator.update_coverage sets bits in c.coverageMask that are set in newCoverage.
// updateCoverage returns the number of newly set bits. See the comment on
// coverageMask for the format.
function (mutable c: &Coordinator).update_coverage(new_coverage: [byte]) -> integer {
    if new_coverage.length() != c.coverage_mask.length() {
        panic(fmt::sprintf("number of coverage counters changed at runtime: %d, expected %d", new_coverage.length(), c.coverage_mask.length()))
    }
    let mutable new_bit_count = 0
    for i in 0..<new_coverage.length() {
        let diff = new_coverage[i] & ~c.coverage_mask[i]
        new_bit_count += bits::ones_count8(diff)
        c.coverage_mask[i] |= new_coverage[i]
    }
    return new_bit_count
}

// Coordinator.can_minimize returns whether the coordinator should attempt to find smaller
// inputs that reproduce a crash or new coverage.
function (c: &Coordinator).can_minimize() -> boolean {
    return c.minimization_allowed and (c.opts.limit == 0 or c.count + c.count_waiting < c.opts.limit)
}

function (c: &Coordinator).elapsed() -> time::Duration {
    return time::since(c.start_time).round(1 * time::SECOND)
}

// Coordinator.read_cache creates a combined corpus from seed values and values in the cache
// (in GOCACHE/fuzz).
// TODO(fuzzing): need a mechanism that can remove values that
// aren't useful anymore, for example, because they have the wrong type.
function (mutable c: &Coordinator).read_cache() -> Error {
    {
        let (_, err) = c.add_corpus_entries(false, c.opts.seed...)
        if err != nil {
            return err
        }
    }
    let (entries, err) = read_corpus(c.opts.cache_dir, c.opts.types)
    if err != nil {
        {
            let (_, ok) = try_as<&MalformedCorpusError>(err)
            if not ok {
                return err
            }
        }
    }
    {
        let (_, err) = c.add_corpus_entries(false, entries...)
        if err != nil {
            return err
        }
    }
    return nil
}

// MalformedCorpusError is an error found while reading the corpus from the
// filesystem. All of the errors are stored in the errs list. The testing
// framework uses this to report malformed files in testdata.
export struct MalformedCorpusError {
    errs: [Error],
}

export function (e: &MalformedCorpusError).error() -> string {
    let mutable msgs: [string] = nil
    for s in e.errs {
        msgs = msgs.appending(s.error())
    }
    return strings::join(msgs, "\n")
}

// read_corpus reads the corpus from the provided dir. The returned corpus
// entries are guaranteed to match the given types. Any malformed files will
// be saved in a MalformedCorpusError and returned, along with the most recent
// error.
export function read_corpus(dir: string, types: [reflect::Type]) -> ([CorpusEntry], Error) {
    let (files, err) = os::read_dir(dir)
    if os::is_not_exist(err) {
        return (nil, nil)
    } else if err != nil {
        return (nil, fmt::errorf("reading seed corpus from testdata: %v", err))
    }
    let mutable corpus: [CorpusEntry] = nil
    let mutable errs: [Error] = nil
    for file in files {
        if file.is_dir() {
            continue
        }
        let filename = filepath::join(dir, file.name())
        let (data, mutable err) = os::read_file(filename)
        if err != nil {
            return (nil, fmt::errorf("failed to read corpus file: %v", err))
        }
        let mutable vals: [any] = nil
        (vals, err) = read_corpus_data(data, types)
        if err != nil {
            errs = errs.appending(fmt::errorf("%q: %v", filename, err))
            continue
        }
        corpus = corpus.appending(CorpusEntry { path: filename, values: vals })
    }
    if errs.length() > 0 {
        return (corpus, &MalformedCorpusError { errs: errs })
    }
    return (corpus, nil)
}

function read_corpus_data(data: [byte], types: [reflect::Type]) -> ([any], Error) {
    let (vals, mutable err) = unmarshal_corpus_file(data)
    if err != nil {
        return (nil, fmt::errorf("unmarshal: %v", err))
    }
    {
        err = check_corpus(vals, types)
        if err != nil {
            return (nil, err)
        }
    }
    return (vals, nil)
}

// check_corpus verifies that the types in vals match the expected types
// provided.
export function check_corpus(vals: [any], types: [reflect::Type]) -> Error {
    if vals.length() != types.length() {
        return fmt::errorf("wrong number of values in corpus entry: %d, want %d", vals.length(), types.length())
    }
    let mutable vals_t = ([reflect::Type])::with_length(vals.length())
    for (vals_i, v) in vals {
        vals_t[vals_i] = reflect::type_of(v)
    }
    for i in 0..<types.length() {
        if vals_t[i] != types[i] {
            return fmt::errorf("mismatched types in corpus entry: %v, want %v", vals_t, types)
        }
    }
    return nil
}

// write_to_corpus atomically writes the given bytes to a new file in testdata. If
// the directory does not exist, it will create one. If the file already exists,
// writeToCorpus will not rewrite it. writeToCorpus sets entry.Path to the new
// file that was just written or an error if it failed.
function write_to_corpus(mutable entry: &CorpusEntry, dir: string) -> Error {
    let sum = fmt::sprintf("%x", sha256::sum256(entry.data))[..<16]
    entry.path = filepath::join(dir, sum)
    {
        let err = os::mkdir_all(dir, 0o777)
        if err != nil {
            return err
        }
    }
    {
        let err = os::write_file(entry.path, entry.data, 0o666)
        if err != nil {
            os::remove(entry.path)
            return err
        }
    }
    return nil
}

function test_name(path: string) -> string {
    return filepath::base(path)
}

function zero_value(t: reflect::Type) -> any {
    for v in zero_vals {
        if reflect::type_of(v) == t {
            return v
        }
    }
    panic(fmt::sprintf("unsupported type: %v", t))
}

let zero_vals: [any] = [
    "" as [byte], "" as string, false, 0 as byte, 0 as character, 0 as float32, 0 as float,
    0 as integer, 0 as int8, 0 as int16, 0 as int32, 0 as int64, 0 as uint, 0 as uint8,
    0 as uint16, 0 as uint32, 0 as uint64
]

let debug_info = godebug::new("#fuzzdebug").value() == "1"

function should_print_debug_info() -> boolean {
    return debug_info
}

function (c: &Coordinator).debug_logf(format: string, args: [any]...) {
    let t = time::now().format("2006-01-02 15:04:05.999999999")
    fmt::fprintf(c.opts.log, t + " DEBUG " + format + "\n", args...)
}
