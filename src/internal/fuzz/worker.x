// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/worker.go
module fuzz

import bytes
import context
import crypto.sha256
import encoding.json
import errors
import fmt
import io
import os
import os.exec
import reflect
import runtime
import sync
import time

// WORKER_FUZZ_DURATION is the amount of time a worker can spend testing random
// variations of an input given by the coordinator.
const WORKER_FUZZ_DURATION = 100 * time::MILLISECOND

// WORKER_TIMEOUT_DURATION is the amount of time a worker can go without
// responding to the coordinator before being stopped.
const WORKER_TIMEOUT_DURATION = 1 * time::SECOND

// WORKER_EXIT_CODE is used as an exit code by fuzz worker processes after an internal error.
// This distinguishes internal errors from uncontrolled panics and other crashes.
// Keep in sync with internal/fuzz.workerExitCode.
const WORKER_EXIT_CODE = 70

// WORKER_SHARED_MEM_SIZE is the maximum size of the shared memory file used to
// communicate with workers. This limits the size of fuzz inputs.
const WORKER_SHARED_MEM_SIZE = 100 << 20

// Worker manages a worker process running a test binary. The worker object
// exists only in the coordinator (the process started by 'go test -fuzz').
// workerClient is used by the coordinator to send RPCs to the worker process,
// which handles them with workerServer.
struct Worker {
    dir: string,
    bin_path: string,
    args: [string],
    env: [string],
    coordinator: &Coordinator,
    mem_mu: Channel<&SharedMem>,
    cmd: &exec::Cmd,
    client: &WorkerClient,
    wait_err: Error,
    interrupted: boolean,
    term_c: Channel<struct {}>,
}

function new_worker(c: &Coordinator, dir: string, bin_path: string, args: [string], env: [string]) -> (&Worker, Error) {
    let (mem, err) = shared_mem_temp_file(WORKER_SHARED_MEM_SIZE)
    if err != nil {
        return (nil, err)
    }
    let mem_mu = Channel<&SharedMem>::new(1)
    mem_mu.send(mem)
    return (&Worker { dir: dir, bin_path: bin_path, args: args, env: env[..<env.length()].clip(), coordinator: c, mem_mu: mem_mu }, nil)
}

// Worker.cleanup releases persistent resources associated with the worker.
function (w: &Worker).cleanup() -> Error {
    let mutable mem = w.mem_mu.receive()
    if mem == nil {
        return nil
    }
    w.mem_mu.close()
    return mem.close()
}

// Worker.coordinate runs the test binary to perform fuzzing.
// coordinate loops until ctx is canceled or a fatal error is encountered.
// If a test process terminates unexpectedly while fuzzing, coordinate will
// attempt to restart and continue unless the termination can be attributed
// to an interruption (from a timer or the user).
// While looping, coordinate receives inputs from the coordinator, passes
// those inputs to the worker process, then passes the results back to
// the coordinator.
function (mutable w: &Worker).coordinate(ctx: context::Context) -> Error {
    loop {
        if not w.is_running() {
            {
                let err = w.start_and_ping(ctx)
                if err != nil {
                    return err
                }
            }
        }
        wait race {
            ctx.done().receive() => {
                let err = w.stop()
                if err != nil and not w.interrupted and not is_interrupt_error(err) {
                    return err
                }
                return ctx.err()
            }
            w.term_c.receive() => {
                let err = w.stop()
                if w.interrupted {
                    panic("worker interrupted after unexpected termination")
                }
                if err == nil or is_interrupt_error(err) {
                    return nil
                }
                {
                    let (mutable exit_err, ok) = try_as<&exec::ExitError>(err)
                    if ok and exit_err.process_state.exit_code() == WORKER_EXIT_CODE {
                        return fmt::errorf("fuzzing process exited unexpectedly due to an internal failure: %w", err)
                    }
                }
                return fmt::errorf("fuzzing process hung or terminated unexpectedly: %w", err)
            }
            let input = w.coordinator.input_c.receive() => {
                let args = FuzzArgs { limit: input.limit, timeout: input.timeout, warmup: input.warmup, coverage_data: input.coverage_data }
                let (entry, mutable resp, is_internal_error, err) = w.client.fuzz(ctx, input.entry, args)
                let mutable can_minimize = true
                if err != nil {
                    w.stop()
                    if ctx.err() != nil {
                        return ctx.err()
                    }
                    if w.interrupted {
                        return fmt::errorf("communicating with fuzzing process: %v", err)
                    }
                    {
                        let (sig, ok) = termination_signal(w.wait_err)
                        if ok and not is_crash_signal(sig) {
                            return fmt::errorf("fuzzing process terminated by unexpected signal; no crash will be recorded: %v", w.wait_err)
                        }
                    }
                    if is_internal_error {
                        return err
                    }
                    resp.err = fmt::sprintf("fuzzing process hung or terminated unexpectedly: %v", w.wait_err)
                    can_minimize = false
                }
                let result = FuzzResult {
                    limit: input.limit,
                    count: resp.count,
                    total_duration: resp.total_duration,
                    entry_duration: resp.interesting_duration,
                    entry: entry,
                    crasher_msg: resp.err,
                    coverage_data: resp.coverage_data,
                    can_minimize: can_minimize,
                }
                w.coordinator.result_c.send(result)
            }
            let input = w.coordinator.minimize_c.receive() => {
                let (mutable result, err) = w.minimize(ctx, input)
                if err != nil {
                    result = FuzzResult { entry: input.entry, crasher_msg: input.crasher_msg, can_minimize: false, limit: input.limit }
                    if result.crasher_msg == "" {
                        result.crasher_msg = err.error()
                    }
                }
                if should_print_debug_info() {
                    w.coordinator.debug_logf("input minimized, id: %s, original id: %s, crasher: %t, originally crasher: %t, minimizing took: %s", result.entry.path, input.entry.path, result.crasher_msg != "", input.crasher_msg != "", result.total_duration)
                }
                w.coordinator.result_c.send(result)
            }
        }
    }
}

// Worker.minimize tells a worker process to attempt to find a smaller value that
// either causes an error (if we started minimizing because we found an input
// that causes an error) or preserves new coverage (if we started minimizing
// because we found an input that expands coverage).
function (mutable w: &Worker).minimize(mutable ctx: context::Context, input: FuzzMinimizeInput) -> (FuzzResult, Error) {
    let mutable err: Error = nil
    if w.coordinator.opts.minimize_timeout != 0 {
        let mutable cancel: () -> unit = nil
        (ctx, cancel) = context::with_timeout(ctx, w.coordinator.opts.minimize_timeout)
        defer cancel()
    }
    let args = MinimizeArgs { limit: input.limit, timeout: input.timeout, keep_coverage: input.keep_coverage }
    let mutable entry = CorpusEntry {}
    let mutable resp = MinimizeResponse {}
    (entry, resp, err) = w.client.minimize(ctx, input.entry, args)
    if err != nil {
        w.stop()
        if ctx.err() != nil or w.interrupted or is_interrupt_error(w.wait_err) {
            return (FuzzResult {
                entry: input.entry,
                crasher_msg: input.crasher_msg,
                coverage_data: input.keep_coverage,
                can_minimize: false,
                limit: input.limit,
            }, nil)
        }
        return (FuzzResult {
            entry: entry,
            crasher_msg: fmt::sprintf("fuzzing process hung or terminated unexpectedly while minimizing: %v", err),
            can_minimize: false,
            limit: input.limit,
            count: resp.count,
            total_duration: resp.duration,
        }, nil)
    }
    if input.crasher_msg != "" and resp.err == "" {
        return (FuzzResult {}, fmt::errorf("attempted to minimize a crash but could not reproduce"))
    }
    return (FuzzResult {
        entry: entry,
        crasher_msg: resp.err,
        coverage_data: resp.coverage_data,
        can_minimize: false,
        limit: input.limit,
        count: resp.count,
        total_duration: resp.duration,
    }, nil)
}

function (w: &Worker).is_running() -> boolean {
    return w.cmd != nil
}

// Worker.start_and_ping starts the worker process and sends it a message to make sure it
// can communicate.
// startAndPing returns an error if any part of this didn't work, including if
// the context is expired or the worker process was interrupted before it
// responded. Errors that happen after start but before the ping response
// likely indicate that the worker did not call F.Fuzz or called F.Fail first.
// We don't record crashers for these errors.
function (mutable w: &Worker).start_and_ping(ctx: context::Context) -> Error {
    if ctx.err() != nil {
        return ctx.err()
    }
    {
        let err = w.start()
        if err != nil {
            return err
        }
    }
    {
        let err = w.client.ping(ctx)
        if err != nil {
            w.stop()
            if ctx.err() != nil {
                return ctx.err()
            }
            if is_interrupt_error(err) {
                return err
            }
            return fmt::errorf("fuzzing process terminated without fuzzing: %w", err)
        }
    }
    return nil
}

// Worker.start runs a new worker process.
// If the process couldn't be started, start returns an error. Start won't
// return later termination errors from the process if they occur.
// If the process starts successfully, start returns nil. stop must be called
// once later to clean up, even if the process terminates on its own.
// When the process terminates, w.waitErr is set to the error (if any), and
// w.termC is closed.
function (mutable w: &Worker).start() -> Error {
    let mutable err: Error = nil
    if w.is_running() {
        panic("worker already started")
    }
    w.wait_err = nil
    w.interrupted = false
    w.term_c = nil
    let mutable cmd = exec::command(w.bin_path, w.args...)
    cmd.dir = w.dir
    cmd.env = w.env[..<w.env.length()].clip()
    let mutable fuzz_in_r: &os::File = nil
    let mutable fuzz_in_w: &os::File = nil
    (fuzz_in_r, fuzz_in_w, err) = os::pipe()
    if err != nil {
        return err
    }
    defer fuzz_in_r.close()
    let mutable fuzz_out_r: &os::File = nil
    let mutable fuzz_out_w: &os::File = nil
    (fuzz_out_r, fuzz_out_w, err) = os::pipe()
    if err != nil {
        fuzz_in_w.close()
        return err
    }
    defer fuzz_out_w.close()
    set_worker_comm(cmd, WorkerComm { fuzz_in: fuzz_in_r, fuzz_out: fuzz_out_w, mem_mu: w.mem_mu })
    {
        let err = cmd.start()
        if err != nil {
            fuzz_in_w.close()
            fuzz_out_r.close()
            return err
        }
    }
    w.cmd = cmd
    w.term_c = Channel<struct {}>::new()
    let comm = WorkerComm { fuzz_in: fuzz_in_w, fuzz_out: fuzz_out_r, mem_mu: w.mem_mu }
    let m = new_mutator()
    w.client = new_worker_client(comm, m)
    concurrently { function() {
        w.wait_err = w.cmd.wait()
        w.term_c.close()
    }() }
    return nil
}

// Worker.stop tells the worker process to exit by closing w.client, then blocks until
// it terminates. If the worker doesn't terminate after a short time, stop
// signals it with os.Interrupt (where supported), then os.Kill.
// stop returns the error the process terminated with, if any (same as
// w.waitErr).
// stop must be called at least once after start returns successfully, even if
// the worker process terminates unexpectedly.
function (mutable w: &Worker).stop() -> Error {
    if w.term_c == nil {
        panic("worker was not started successfully")
    }
    wait race {
        w.term_c.receive() => {
            if w.client == nil {
                return w.wait_err
            }
            w.client.close()
            w.cmd = nil
            w.client = nil
            return w.wait_err
        }
        _ => {
        }
    }
    let close_c = Channel<struct {}>::new()
    concurrently { function() {
        w.client.close()
        close_c.close()
    }() }
    let mutable sig = os::interrupt
    if runtime::GOOS == "windows" {
        sig = os::kill
    }
    let mutable t = time::new_timer(WORKER_TIMEOUT_DURATION)
    loop {
        wait race {
            w.term_c.receive() => {
                t.stop()
                close_c.receive()
                w.cmd = nil
                w.client = nil
                return w.wait_err
            }
            t.c.receive() => {
                w.interrupted = true
                when sig is {
                    os::interrupt => {
                        w.cmd.process.signal(sig)
                        sig = os::kill
                        t.reset(WORKER_TIMEOUT_DURATION)
                    }
                    os::kill => {
                        w.cmd.process.signal(sig)
                        sig = nil
                        t.reset(WORKER_TIMEOUT_DURATION)
                    }
                    nil => {
                        fmt::fprintf(w.coordinator.opts.log, "waiting for fuzzing process to terminate...\n")
                    }
                }
            }
        }
    }
}

// run_fuzz_worker is called in a worker process to communicate with the
// coordinator process in order to fuzz random inputs. RunFuzzWorker loops
// until the coordinator tells it to stop.
// fn is a wrapper on the fuzz function. It may return an error to indicate
// a given input "crashed". The coordinator will also record a crasher if
// the function times out or terminates the process.
// RunFuzzWorker returns an error if it could not communicate with the
// coordinator process.
export function run_fuzz_worker(ctx: context::Context, fn: (CorpusEntry) -> Error) -> Error {
    let (comm, err) = get_worker_comm()
    if err != nil {
        return err
    }
    let mutable srv = &WorkerServer { worker_comm: comm, fuzz_fn: function(e: CorpusEntry) -> (time::Duration, Error) {
        let mutable timer = time::after_func(60 * time::SECOND, function() {
            panic("deadlocked!")
        })
        defer timer.stop()
        let start = time::now()
        let err = fn(e)
        return (time::since(start), err)
    }, m: new_mutator() }
    return srv.serve(ctx)
}

// Call is serialized and sent from the coordinator on fuzz_in. It acts as
// a minimalist RPC mechanism. Exactly one of its fields must be set to indicate
// which method to call.
struct Call {
    export ping: &PingArgs,
    export fuzz: &FuzzArgs,
    export minimize: &MinimizeArgs,
}

// MinimizeArgs contains arguments to workerServer.minimize. The value to
// minimize is already in shared memory.
struct MinimizeArgs {
    export timeout: time::Duration,
    export limit: int64,
    export keep_coverage: [byte],
    export index: integer,
}

// MinimizeResponse contains results from workerServer.minimize.
struct MinimizeResponse {
    export wrote_to_mem: boolean,
    export err: string,
    export coverage_data: [byte],
    export duration: time::Duration,
    export count: int64,
}

// FuzzArgs contains arguments to workerServer.fuzz. The value to fuzz is
// passed in shared memory.
struct FuzzArgs {
    export timeout: time::Duration,
    export limit: int64,
    export warmup: boolean,
    export coverage_data: [byte],
}

// FuzzResponse contains results from workerServer.fuzz.
struct FuzzResponse {
    export total_duration: time::Duration,
    export interesting_duration: time::Duration,
    export count: int64,
    export coverage_data: [byte],
    export err: string,
    export internal_err: string,
}

// PingArgs contains arguments to workerServer.ping.
struct PingArgs {}

// PingResponse contains results from workerServer.ping.
struct PingResponse {}

// WorkerComm holds pipes and shared memory used for communication
// between the coordinator process (client) and a worker process (server).
// These values are unique to each worker; they are shared only with the
// coordinator, not with other workers.
// Access to shared memory is synchronized implicitly over the RPC protocol
// implemented in workerServer and workerClient. During a call, the client
// (worker) has exclusive access to shared memory; at other times, the server
// (coordinator) has exclusive access.
struct WorkerComm {
    fuzz_in: &os::File,
    fuzz_out: &os::File,
    mem_mu: Channel<&SharedMem>,
}

// WorkerServer is a minimalist RPC server, run by fuzz worker processes.
// It allows the coordinator process (using workerClient) to call methods in a
// worker process. This system allows the coordinator to run multiple worker
// processes in parallel and to collect inputs that caused crashes from shared
// memory after a worker process terminates unexpectedly.
struct WorkerServer {
    worker_comm: WorkerComm,
    m: &Mutator,
    coverage_mask: [byte],
    fuzz_fn: (CorpusEntry) -> (time::Duration, Error),
}

// WorkerServer.serve reads serialized RPC messages on fuzzIn. When serve receives a message,
// it calls the corresponding method, then sends the serialized result back
// on fuzzOut.
// serve handles RPC calls synchronously; it will not attempt to read a message
// until the previous call has finished.
// serve returns errors that occurred when communicating over pipes. serve
// does not return errors from method calls; those are passed through serialized
// responses.
function (mutable ws: &WorkerServer).serve(ctx: context::Context) -> Error {
    let mutable enc = json::new_encoder(ws.worker_comm.fuzz_out)
    let mutable dec = json::new_decoder(&ContextReader { ctx: ctx, r: ws.worker_comm.fuzz_in })
    loop {
        let mutable c = Call {}
        {
            let err = dec.decode(&c)
            if err != nil {
                if err == io::eof or err == ctx.err() {
                    return nil
                } else {
                    return err
                }
            }
        }
        let mutable resp: any = nil
        when {
            c.fuzz != nil => {
                resp = ws.fuzz(ctx, *c.fuzz)
            }
            c.minimize != nil => {
                resp = ws.minimize(ctx, *c.minimize)
            }
            c.ping != nil => {
                resp = ws.ping(ctx, *c.ping)
            }
            _ => {
                return errors::new("no arguments provided for any call")
            }
        }
        {
            let err = enc.encode(resp)
            if err != nil {
                return err
            }
        }
    }
}

// CHAINED_MUTATIONS is how many mutations are applied before the worker
// resets the input to its original state.
// NOTE: this number was picked without much thought. It is low enough that
// it seems to create a significant diversity in mutated inputs. We may want
// to consider looking into this more closely once we have a proper performance
// testing framework. Another option is to randomly pick the number of chained
// mutations on each invocation of the workerServer.fuzz method (this appears to
// be what libFuzzer does, although there seems to be no documentation which
// explains why this choice was made.)
const CHAINED_MUTATIONS = 5

// WorkerServer.fuzz runs the test function on random variations of the input value in shared
// memory for a limited duration or number of iterations.
// fuzz returns early if it finds an input that crashes the fuzz function (with
// fuzzResponse.Err set) or an input that expands coverage (with
// fuzzResponse.InterestingDuration set).
// fuzz does not modify the input in shared memory. Instead, it saves the
// initial PRNG state in shared memory and increments a counter in shared
// memory before each call to the test function. The caller may reconstruct
// the crashing input with this information, since the PRNG is deterministic.
function (mutable ws: &WorkerServer).fuzz(mutable ctx: context::Context, args: FuzzArgs) -> FuzzResponse {
    let mutable resp = FuzzResponse {}
    if args.coverage_data != nil {
        if ws.coverage_mask != nil and args.coverage_data.length() != ws.coverage_mask.length() {
            resp.internal_err = fmt::sprintf("unexpected size for CoverageData: got %d, expected %d", args.coverage_data.length(), ws.coverage_mask.length())
            return resp
        }
        ws.coverage_mask = args.coverage_data
    }
    let start = time::now()
    defer function() {
        resp.total_duration = time::since(start)
    }()
    if args.timeout != 0 {
        let mutable cancel: () -> unit = nil
        (ctx, cancel) = context::with_timeout(ctx, args.timeout)
        defer cancel()
    }
    let mutable mem = ws.worker_comm.mem_mu.receive()
    ws.m.r.save(&mem.header().rand_state, &mem.header().rand_inc)
    defer function() {
        resp.count = mem.header().count
        ws.worker_comm.mem_mu.send(mem)
    }()
    if args.limit > 0 and mem.header().count >= args.limit {
        resp.internal_err = fmt::sprintf("mem.header().count %d already exceeds args.Limit %d", mem.header().count, args.limit)
        return resp
    }
    let (original_vals, err) = unmarshal_corpus_file(mem.value_copy())
    if err != nil {
        resp.internal_err = err.error()
        return resp
    }
    let vals = ([any])::with_length(original_vals.length())
    vals.copy_from(original_vals)
    let should_stop = function() -> boolean {
        return args.limit > 0 and mem.header().count >= args.limit
    }
    let fuzz_once = function(entry: CorpusEntry) -> (time::Duration, [byte], string) {
        let mutable dur: time::Duration = 0
        let mutable err_msg: string = ""
        mem.header().count += 1
        let mutable err: Error = nil
        (dur, err) = ws.fuzz_fn(entry)
        if err != nil {
            err_msg = err.error()
            if err_msg == "" {
                err_msg = "fuzz function failed with no input"
            }
            return (dur, nil, err_msg)
        }
        if ws.coverage_mask != nil and count_new_coverage_bits(ws.coverage_mask, coverage_snapshot) > 0 {
            return (dur, coverage_snapshot, "")
        }
        return (dur, nil, "")
    }
    if args.warmup {
        let (dur, _, err_msg) = fuzz_once(CorpusEntry { values: vals })
        if err_msg != "" {
            resp.err = err_msg
            return resp
        }
        resp.interesting_duration = dur
        if coverage_enabled {
            resp.coverage_data = coverage_snapshot
        }
        return resp
    }
    loop {
        wait race {
            ctx.done().receive() => {
                return resp
            }
            _ => {
                if mem.header().count % CHAINED_MUTATIONS == 0 {
                    vals.copy_from(original_vals)
                    ws.m.r.save(&mem.header().rand_state, &mem.header().rand_inc)
                }
                ws.m.mutate(vals, mem.value_ref().capacity())
                let entry = CorpusEntry { values: vals }
                let (dur, cov, err_msg) = fuzz_once(entry)
                if err_msg != "" {
                    resp.err = err_msg
                    return resp
                }
                if cov != nil {
                    resp.coverage_data = cov
                    resp.interesting_duration = dur
                    return resp
                }
                if should_stop() {
                    return resp
                }
            }
        }
    }
}

function (mutable ws: &WorkerServer).minimize(mutable ctx: context::Context, args: MinimizeArgs) -> MinimizeResponse {
    let mutable resp = MinimizeResponse {}
    let start = time::now()
    defer function() {
        resp.duration = time::since(start)
    }()
    let mutable mem = ws.worker_comm.mem_mu.receive()
    defer function() {
        ws.worker_comm.mem_mu.send(mem)
    }()
    let (vals, mutable err) = unmarshal_corpus_file(mem.value_copy())
    if err != nil {
        panic(err)
    }
    let inp_hash = sha256::sum256(mem.value_copy())
    if args.timeout != 0 {
        let mutable cancel: () -> unit = nil
        (ctx, cancel) = context::with_timeout(ctx, args.timeout)
        defer cancel()
    }
    let mutable success: boolean = false
    (success, err) = ws.minimize_input(ctx, vals, mem, args)
    if success {
        write_to_mem(vals, mem)
        let out_hash = sha256::sum256(mem.value_copy())
        mem.header().raw_in_mem = false
        resp.wrote_to_mem = true
        if err != nil {
            resp.err = err.error()
        } else {
            if out_hash != inp_hash {
                resp.coverage_data = coverage_snapshot
            } else {
                resp.coverage_data = args.keep_coverage
            }
        }
    }
    return resp
}

// WorkerServer.minimize_input applies a series of minimizing transformations on the provided
// vals, ensuring that each minimization still causes an error, or keeps
// coverage, in fuzzFn. It uses the context to determine how long to run,
// stopping once closed. It returns a bool indicating whether minimization was
// successful and an error if one was found.
function (ws: &WorkerServer).minimize_input(ctx: context::Context, mutable vals: [any], mutable mem: &SharedMem, args: MinimizeArgs) -> (boolean, Error) {
    let mutable ret_err: Error = nil
    let mutable keep_coverage = args.keep_coverage
    let mutable mem_bytes = mem.value_ref()
    let mutable b_ptr = &mem_bytes
    let mutable count = &mem.header().count
    let should_stop = function() -> boolean {
        return ctx.err() != nil or (args.limit > 0 and *count >= args.limit)
    }
    if should_stop() {
        return (false, nil)
    }
    *count += 1
    (_, ret_err) = ws.fuzz_fn(CorpusEntry { values: vals })
    if keep_coverage != nil {
        if not has_coverage_bit(keep_coverage, coverage_snapshot) or ret_err != nil {
            return (false, nil)
        }
    } else if ret_err == nil {
        return (false, nil)
    }
    mem.header().raw_in_mem = true
    let try_minimized = function(candidate: [byte]) -> boolean {
        let prev = vals[args.index]
        when prev is {
            [byte] => {
                vals[args.index] = candidate
            }
            string => {
                vals[args.index] = candidate as string
            }
            _ => {
                panic("impossible")
            }
        }
        (*b_ptr).copy_from(candidate)
        *b_ptr = (*b_ptr)[..<candidate.length()]
        mem.set_value_len(candidate.length())
        *count += 1
        let (_, err) = ws.fuzz_fn(CorpusEntry { values: vals })
        if err != nil {
            ret_err = err
            if keep_coverage != nil {
                keep_coverage = nil
            }
            return true
        }
        if keep_coverage != nil and is_coverage_subset(keep_coverage, coverage_snapshot) {
            return true
        }
        vals[args.index] = prev
        return false
    }
    when vals[args.index] is {
        string as v => {
            minimize_bytes(v as [byte], try_minimized, should_stop)
        }
        [byte] as v => {
            minimize_bytes(v, try_minimized, should_stop)
        }
        _ => {
            panic("impossible")
        }
    }
    return (true, ret_err)
}

function write_to_mem(vals: [any], mutable mem: &SharedMem) {
    let b = marshal_corpus_file(vals...)
    mem.set_value(b)
}

// WorkerServer.ping does nothing. The coordinator calls this method to ensure the worker
// has called F.Fuzz and can communicate.
function (ws: &WorkerServer).ping(ctx: context::Context, args: PingArgs) -> PingResponse {
    return PingResponse {}
}

// WorkerClient is a minimalist RPC client. The coordinator process uses a
// workerClient to call methods in each worker process (handled by
// workerServer).
struct WorkerClient {
    worker_comm: WorkerComm,
    m: &Mutator,
    mu: sync::Mutex,
}

function new_worker_client(comm: WorkerComm, m: &Mutator) -> &WorkerClient {
    return &WorkerClient { worker_comm: comm, m: m }
}

// WorkerClient.close shuts down the connection to the RPC server (the worker process) by
// closing fuzz_in. Close drains fuzz_out (avoiding a SIGPIPE in the worker),
// and closes it after the worker process closes the other end.
export function (mutable wc: &WorkerClient).close() -> Error {
    wc.mu.lock()
    defer wc.mu.unlock()
    {
        let err = wc.worker_comm.fuzz_in.close()
        if err != nil {
            wc.worker_comm.fuzz_out.close()
            return err
        }
    }
    {
        let (_, err) = io::copy(io::discard, wc.worker_comm.fuzz_out)
        if err != nil {
            wc.worker_comm.fuzz_out.close()
            return err
        }
    }
    return wc.worker_comm.fuzz_out.close()
}

// err_shared_mem_closed is returned by workerClient methods that cannot access
// shared memory because it was closed and unmapped by another task. That
// can happen when worker.cleanup is called in the worker task while a
// workerClient.fuzz call runs concurrently.
// This error should not be reported. It indicates the operation was
// interrupted.
let err_shared_mem_closed = errors::new("internal error: shared memory was closed and unmapped")

// WorkerClient.minimize tells the worker to call the minimize method. See
// workerServer.minimize.
function (mutable wc: &WorkerClient).minimize(ctx: context::Context, entry_in: CorpusEntry, mutable args: MinimizeArgs) -> (CorpusEntry, MinimizeResponse, Error) {
    let mutable entry_out = CorpusEntry {}
    let mutable resp = MinimizeResponse {}
    let mutable ret_err: Error = nil
    wc.mu.lock()
    defer wc.mu.unlock()
    let (mutable mem, mutable ok) = wc.worker_comm.mem_mu.receive()
    if not ok {
        return (CorpusEntry {}, MinimizeResponse {}, err_shared_mem_closed)
    }
    defer function() {
        wc.worker_comm.mem_mu.send(mem)
    }()
    mem.header().count = 0
    let (inp, mutable err) = corpus_entry_data(entry_in)
    if err != nil {
        return (CorpusEntry {}, MinimizeResponse {}, err)
    }
    mem.set_value(inp)
    entry_out = entry_in
    (entry_out.values, err) = unmarshal_corpus_file(inp)
    if err != nil {
        return (CorpusEntry {}, MinimizeResponse {}, fmt::errorf("workerClient.minimize unmarshaling provided value: %v", err))
    }
    for (i, v) in entry_out.values {
        if not is_minimizable(reflect::type_of(v)) {
            continue
        }
        wc.worker_comm.mem_mu.send(mem)
        args.index = i
        let c = Call { minimize: &args }
        let call_err = wc.call_locked(ctx, c, &resp)
        (mem, ok) = wc.worker_comm.mem_mu.receive()
        if not ok {
            return (CorpusEntry {}, MinimizeResponse {}, err_shared_mem_closed)
        }
        if call_err != nil {
            ret_err = call_err
            if not mem.header().raw_in_mem {
                return (entry_in, MinimizeResponse {}, ret_err)
            }
            when entry_out.values[i] is {
                string => {
                    entry_out.values[i] = mem.value_copy() as string
                }
                [byte] => {
                    entry_out.values[i] = mem.value_copy()
                }
                _ => {
                    panic("impossible")
                }
            }
            entry_out.data = marshal_corpus_file(entry_out.values...)
            break
        }
        if resp.wrote_to_mem {
            entry_out.data = mem.value_copy()
            (entry_out.values, err) = unmarshal_corpus_file(entry_out.data)
            if err != nil {
                return (CorpusEntry {}, MinimizeResponse {}, fmt::errorf("workerClient.minimize unmarshaling minimized value: %v", err))
            }
        }
        if args.timeout != 0 {
            args.timeout -= resp.duration
            if args.timeout <= 0 {
                break
            }
        }
        if args.limit != 0 {
            args.limit -= mem.header().count
            if args.limit <= 0 {
                break
            }
        }
    }
    resp.count = mem.header().count
    let h = sha256::sum256(entry_out.data)
    entry_out.path = fmt::sprintf("%x", h[..<4])
    return (entry_out, resp, ret_err)
}

// WorkerClient.fuzz tells the worker to call the fuzz method. See workerServer.fuzz.
function (mutable wc: &WorkerClient).fuzz(ctx: context::Context, entry_in: CorpusEntry, mutable args: FuzzArgs) -> (CorpusEntry, FuzzResponse, boolean, Error) {
    let mutable entry_out = CorpusEntry {}
    let mutable resp = FuzzResponse {}
    let mutable err: Error = nil
    wc.mu.lock()
    defer wc.mu.unlock()
    let (mutable mem, mutable ok) = wc.worker_comm.mem_mu.receive()
    if not ok {
        return (CorpusEntry {}, FuzzResponse {}, true, err_shared_mem_closed)
    }
    mem.header().count = 0
    let mutable inp: [byte] = nil
    (inp, err) = corpus_entry_data(entry_in)
    if err != nil {
        wc.worker_comm.mem_mu.send(mem)
        return (CorpusEntry {}, FuzzResponse {}, true, err)
    }
    mem.set_value(inp)
    wc.worker_comm.mem_mu.send(mem)
    let c = Call { fuzz: &args }
    let call_err = wc.call_locked(ctx, c, &resp)
    if resp.internal_err != "" {
        return (CorpusEntry {}, FuzzResponse {}, true, errors::new(resp.internal_err))
    }
    (mem, ok) = wc.worker_comm.mem_mu.receive()
    if not ok {
        return (CorpusEntry {}, FuzzResponse {}, true, err_shared_mem_closed)
    }
    defer function() {
        wc.worker_comm.mem_mu.send(mem)
    }()
    resp.count = mem.header().count
    if not bytes::equal(inp, mem.value_ref()) {
        return (CorpusEntry {}, FuzzResponse {}, true, errors::new("workerServer.fuzz modified input"))
    }
    let need_entry_out = call_err != nil or resp.err != "" or (not args.warmup and resp.coverage_data != nil)
    if need_entry_out {
        let (values_out, err) = unmarshal_corpus_file(inp)
        if err != nil {
            return (CorpusEntry {}, FuzzResponse {}, true, fmt::errorf("unmarshaling fuzz input value after call: %v", err))
        }
        wc.m.r.restore(mem.header().rand_state, mem.header().rand_inc)
        if not args.warmup {
            let num_mutations = (resp.count - 1) % CHAINED_MUTATIONS + 1
            {
                let mutable i = 0 as int64
                while i < num_mutations {
                    wc.m.mutate(values_out, mem.value_ref().capacity())
                    i += 1
                }
            }
        }
        let data_out = marshal_corpus_file(values_out...)
        let h = sha256::sum256(data_out)
        let name = fmt::sprintf("%x", h[..<4])
        entry_out = CorpusEntry { parent: entry_in.path, path: name, data: data_out, generation: entry_in.generation + 1 }
        if args.warmup {
            entry_out.is_seed = entry_in.is_seed
        }
    }
    return (entry_out, resp, false, call_err)
}

// WorkerClient.ping tells the worker to call the ping method. See workerServer.ping.
function (mutable wc: &WorkerClient).ping(ctx: context::Context) -> Error {
    wc.mu.lock()
    defer wc.mu.unlock()
    let c = Call { ping: &PingArgs {} }
    let mutable resp = PingResponse {}
    return wc.call_locked(ctx, c, &resp)
}

// WorkerClient.call_locked sends an RPC from the coordinator to the worker process and waits
// for the response. The callLocked may be canceled with ctx.
function (wc: &WorkerClient).call_locked(ctx: context::Context, c: Call, resp: any) -> Error {
    let mutable enc = json::new_encoder(wc.worker_comm.fuzz_in)
    let mutable dec = json::new_decoder(&ContextReader { ctx: ctx, r: wc.worker_comm.fuzz_out })
    {
        let err = enc.encode(c)
        if err != nil {
            return err
        }
    }
    return dec.decode(resp)
}

// ContextReader wraps a Reader with a Context. If the context is canceled
// while the underlying reader is blocked, Read returns immediately.
// This is useful for reading from a pipe. Closing a pipe file descriptor does
// not unblock pending Reads on that file descriptor. All copies of the pipe's
// other file descriptor (the write end) must be closed in all processes that
// inherit it. This is difficult to do correctly in the situation we care about
// (process group termination).
struct ContextReader {
    ctx: context::Context,
    r: io::Reader,
}

export function (cr: &ContextReader).read(b: [byte]) -> (integer, Error) {
    {
        let ctx_err = cr.ctx.err()
        if ctx_err != nil {
            return (0, ctx_err)
        }
    }
    let done = Channel<struct {}>::new()
    let mutable n: integer = 0
    let mutable err: Error = nil
    concurrently { function() {
        (n, err) = cr.r.read(b)
        done.close()
    }() }
    wait race {
        cr.ctx.done().receive() => {
            return (0, cr.ctx.err())
        }
        done.receive() => {
            return (n, err)
        }
    }
}
