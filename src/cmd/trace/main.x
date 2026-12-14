// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/main.go
module main

import cmd.internal.browser
import cmd.internal.telemetry.counter
import cmp
import flag
import fmt
import internal.trace
import internal.trace.raw
import internal.trace.tracev2
import internal.trace.traceviewer
import io
import log
import net
import net.http
import net.http.pprof as _
import net.netip
import os
import slices
import sync.atomic
import text.tabwriter
import time

const USAGE_MESSAGE = "" + "Usage of 'go tool trace':\nGiven a trace file produced by 'go test':\n\tgo test -trace=trace.out pkg\n\nOpen a web browser displaying trace:\n\tgo tool trace [flags] [pkg.test] trace.out\n\nGenerate a pprof-like profile from the trace:\n    go tool trace -pprof=TYPE [pkg.test] trace.out\n\n[pkg.test] argument is required for traces produced by Go 1.6 and below.\nGo 1.7 does not require the binary argument.\n\nSupported profile types are:\n    - net: network blocking profile\n    - sync: synchronization blocking profile\n    - syscall: syscall blocking profile\n    - sched: scheduler latency profile\n\nFlags:\n\t-http=addr: HTTP server listen address (e.g., ':6060')\n\t-pprof=type: print a pprof-like profile instead\n\t-d=mode: print debug info and exit (modes: wire, parsed, footprint)\n\nWhen providing only a port to -http (e.g., ':6060'), the tool listens only on localhost.\nTo listen on all addresses, explicitly add the unspecified address (e.g., '0.0.0.0:6060').\n\nNote that while the various profiles available when launching\n'go tool trace' work on every browser, the trace viewer itself\n(the 'view trace' page) comes from the Chrome/Chromium project\nand is only actively tested on that browser.\n"

let http_flag = flag::string_val("http", "localhost:0", "HTTP server listen address (e.g., ':6060')")

let pprof_flag = flag::string_val("pprof", "", "print a pprof-like profile instead")

let debug_flag = flag::string_val("d", "", "print debug info and exit (modes: wire, parsed, footprint)")

// The binary file name, left here for serveSVGProfile.
let mutable program_binary: string

let mutable trace_file: string

function main() {
    counter::open()
    flag::usage = function() {
        fmt::fprint(os::stderr, USAGE_MESSAGE)
        os::exit(2)
    }
    flag::parse()
    counter::inc("trace/invocations")
    counter::count_flags("trace/flag:", *flag::command_line)
    when flag::n_arg() is {
        1 => {
            trace_file = flag::arg(0)
        }
        2 => {
            program_binary = flag::arg(0)
            trace_file = flag::arg(1)
        }
        _ => {
            flag::usage()
        }
    }
    let (mutable tracef, mutable err) = os::open(trace_file)
    if err != nil {
        log_and_die(fmt::errorf("failed to read trace file: %w", err))
    }
    defer tracef.close()
    let mutable fi: os::FileInfo = nil
    (fi, err) = tracef.stat()
    if err != nil {
        log_and_die(fmt::errorf("failed to stat trace file: %v", err))
    }
    let trace_size = fi.size()
    if *pprof_flag != "" {
        let (parsed, mutable err) = parse_trace(tracef, trace_size)
        if err != nil {
            log_and_die(err)
        }
        let mutable f: traceviewer::ProfileFunc = nil
        when *pprof_flag is {
            "net" => {
                f = pprof_by_goroutine(compute_pprof_io(), parsed)
            }
            "sync" => {
                f = pprof_by_goroutine(compute_pprof_block(), parsed)
            }
            "syscall" => {
                f = pprof_by_goroutine(compute_pprof_syscall(), parsed)
            }
            "sched" => {
                f = pprof_by_goroutine(compute_pprof_sched(), parsed)
            }
            _ => {
                log_and_die(fmt::errorf("unknown pprof type %s\n", *pprof_flag))
            }
        }
        let mutable records: [traceviewer::ProfileRecord] = nil
        (records, err) = f(&http::Request {})
        if err != nil {
            log_and_die(fmt::errorf("failed to generate pprof: %v\n", err))
        }
        {
            let err = traceviewer::build_profile(records).write(os::stdout)
            if err != nil {
                log_and_die(fmt::errorf("failed to generate pprof: %v\n", err))
            }
        }
        log_and_die(nil)
    }
    if *debug_flag != "" {
        when *debug_flag is {
            "parsed" => {
                log_and_die(debug_processed_events(tracef))
            }
            "wire" => {
                log_and_die(debug_raw_events(tracef))
            }
            "footprint" => {
                log_and_die(debug_events_footprint(tracef))
            }
            _ => {
                log_and_die(fmt::errorf("invalid debug mode %s, want one of: parsed, wire, footprint", *debug_flag))
            }
        }
    }
    let mutable addr: string = ""
    (addr, err) = listen_addr(*http_flag)
    if err != nil {
        log_and_die(fmt::errorf("malformed -http value %q: %v", *http_flag, err))
    }
    let mutable ln: net::Listener = nil
    (ln, err) = net::listen("tcp", addr)
    if err != nil {
        log_and_die(fmt::errorf("failed to create server socket: %w", err))
    }
    addr = ln.addr().string()
    let mutable url: string = ""
    let mutable simplified: boolean = false
    (url, simplified, err) = addr_url(addr)
    if err != nil {
        log_and_die(fmt::errorf("failed to compute server URL: %v", err))
    }
    log::print("Preparing trace for viewer...")
    let mutable parsed: &ParsedTrace = nil
    (parsed, err) = parse_trace_interactive(tracef, trace_size)
    if err != nil {
        log_and_die(err)
    }
    tracef.close()
    if parsed.err != nil {
        log::printf("Encountered error, but able to proceed. Error: %v", parsed.err)
        let lost = parsed.size - parsed.valid
        let pct = (lost as float) / (parsed.size as float) * 100
        log::printf("Lost %.2f%% of the latest trace data due to error (%s of %s)", pct, lost as ByteCount, parsed.size as ByteCount)
    }
    log::print("Splitting trace for viewer...")
    let mutable ranges: [traceviewer::Range] = nil
    (ranges, err) = split_trace(parsed)
    if err != nil {
        log_and_die(err)
    }
    if simplified {
        log::printf("Full server listen address: %s", addr)
    }
    log::printf("Opening browser. Trace viewer is listening on %s", url)
    browser::open(addr)
    let mutator_util = function(flags: trace::UtilFlags) -> ([[trace::MutatorUtil]], Error) {
        return (trace::mutator_utilization_v2(parsed.events, flags), nil)
    }
    let mutable mux = http::new_serve_mux()
    mux.handle("/", traceviewer::main_handler([traceviewer::View { type: traceviewer::VIEW_PROC, ranges: ranges }, traceviewer::View { type: traceviewer::VIEW_THREAD, ranges: ranges }]))
    mux.handle("/trace", traceviewer::trace_handler())
    mux.handle("/jsontrace", json_trace_handler(parsed))
    mux.handle("/static/", traceviewer::static_handler())
    mux.handle_func("/goroutines", goroutines_handler_func(parsed.summary.goroutines))
    mux.handle_func("/goroutine", goroutine_handler(parsed.summary.goroutines))
    mux.handle_func("/mmu", traceviewer::mmu_handler_func(ranges, mutator_util))
    mux.handle_func("/io", traceviewer::svg_profile_handler_func(pprof_by_goroutine(compute_pprof_io(), parsed)))
    mux.handle_func("/block", traceviewer::svg_profile_handler_func(pprof_by_goroutine(compute_pprof_block(), parsed)))
    mux.handle_func("/syscall", traceviewer::svg_profile_handler_func(pprof_by_goroutine(compute_pprof_syscall(), parsed)))
    mux.handle_func("/sched", traceviewer::svg_profile_handler_func(pprof_by_goroutine(compute_pprof_sched(), parsed)))
    mux.handle_func("/regionio", traceviewer::svg_profile_handler_func(pprof_by_region(compute_pprof_io(), parsed)))
    mux.handle_func("/regionblock", traceviewer::svg_profile_handler_func(pprof_by_region(compute_pprof_block(), parsed)))
    mux.handle_func("/regionsyscall", traceviewer::svg_profile_handler_func(pprof_by_region(compute_pprof_syscall(), parsed)))
    mux.handle_func("/regionsched", traceviewer::svg_profile_handler_func(pprof_by_region(compute_pprof_sched(), parsed)))
    mux.handle_func("/userregions", user_regions_handler_func(parsed))
    mux.handle_func("/userregion", user_region_handler_func(parsed))
    mux.handle_func("/usertasks", user_tasks_handler_func(parsed))
    mux.handle_func("/usertask", user_task_handler_func(parsed))
    err = http::serve(ln, mux)
    log_and_die(fmt::errorf("failed to start http server: %w", err))
}

function log_and_die(err: Error) {
    if err == nil {
        os::exit(0)
    }
    fmt::fprintf(os::stderr, "%s\n", err)
    os::exit(1)
}

// listen_addr returns the address to listen on given the addr address flag.
// If addr does not specify a host (e.g., ":8080"), then default to listening
// only on localhost rather than all addresses. To listen on all addresses,
// explicitly set the unspecified address (e.g., "0.0.0.0:8080").
function listen_addr(addr: string) -> (string, Error) {
    let (mutable host, port, err) = net::split_host_port(addr)
    if err != nil {
        return ("", err)
    }
    if host == "" {
        host = "localhost"
    }
    return (net::join_host_port(host, port), nil)
}

// addr_url returns an HTTP URL that may be used to connect to addr.
// It also returns a bool indicating if the returned URL uses a rewritten address.
function addr_url(addr: string) -> (string, boolean, Error) {
    let (mutable host, port, mutable err) = net::split_host_port(addr)
    if err != nil {
        return ("", false, err)
    }
    if host == "" {
        host = "localhost"
        return ("http://" + net::join_host_port(host, port), true, nil)
    }
    let mutable ipaddr = netip::Addr {}
    (ipaddr, err) = netip::parse_addr(host)
    if err != nil {
        return ("http://" + net::join_host_port(host, port), false, nil)
    }
    if ipaddr.is_unspecified() {
        host = "localhost"
        return ("http://" + net::join_host_port(host, port), true, nil)
    }
    return ("http://" + net::join_host_port(host, port), false, nil)
}

function parse_trace_interactive(tr: io::Reader, size: int64) -> (&ParsedTrace, Error) {
    let mutable parsed: &ParsedTrace = nil
    let mutable err: Error = nil
    let done = Channel<struct {}>::new()
    let mutable cr = CountingReader { r: tr }
    concurrently { function() {
        (parsed, err) = parse_trace(&cr, size)
        done.send(struct {})
    }() }
    let mutable ticker = time::new_ticker(5 * time::SECOND)
    label 'progress_loop:
    loop {
        wait race {
            ticker.c.receive() => {
            }
            done.receive() => {
                ticker.stop()
                break 'progress_loop
            }
        }
        let progress = cr.bytes_read.load()
        let pct = (progress as float) / (size as float) * 100
        log::printf("%s of %s (%.1f%%) processed...", progress as ByteCount, size as ByteCount, pct)
    }
    return (parsed, err)
}

struct ParsedTrace {
    events: [trace::Event],
    summary: &trace::Summary,
    size: int64,
    valid: int64,
    err: Error,
}

function parse_trace(rr: io::Reader, size: int64) -> (&ParsedTrace, Error) {
    let mutable cr = CountingReader { r: rr }
    let (mutable r, err) = trace::new_reader(&cr)
    if err != nil {
        return (nil, fmt::errorf("failed to create trace reader: %w", err))
    }
    let mutable s = trace::new_summarizer()
    let mutable t = &ParsedTrace {}
    let mutable valid_bytes: int64 = 0
    let mutable valid_events: integer = 0
    loop {
        let (ev, err) = r.read_event()
        if err == io::eof {
            valid_bytes = cr.bytes_read.load()
            valid_events = t.events.length()
            break
        }
        if err != nil {
            t.err = err
            break
        }
        t.events = t.events.appending(ev)
        s.event(&t.events[t.events.length() - 1])
        if ev.kind() == trace::EVENT_SYNC {
            valid_bytes = cr.bytes_read.load()
            valid_events = t.events.length()
        }
    }
    if valid_events == 0 {
        return (nil, fmt::errorf("failed to parse any useful part of the trace: %v", t.err))
    }
    t.summary = s.finalize()
    t.valid = valid_bytes
    t.size = size
    t.events = t.events[..<valid_events]
    return (t, nil)
}

function (t: &ParsedTrace).start_time() -> trace::Time {
    return t.events[0].time()
}

function (t: &ParsedTrace).end_time() -> trace::Time {
    return t.events[t.events.length() - 1].time()
}

// split_trace splits the trace into a number of ranges, each resulting in approx 100 MiB of
// json output (the trace viewer can hardly handle more).
function split_trace(parsed: &ParsedTrace) -> ([traceviewer::Range], Error) {
    let (s, c) = traceviewer::splitting_trace_consumer(100 << 20)
    {
        let err = generate_trace(parsed, default_gen_opts(), c)
        if err != nil {
            return (nil, err)
        }
    }
    return (s.ranges, nil)
}

function debug_processed_events(trc: io::Reader) -> Error {
    let (mutable tr, err) = trace::new_reader(trc)
    if err != nil {
        return err
    }
    loop {
        let (ev, err) = tr.read_event()
        if err == io::eof {
            return nil
        } else if err != nil {
            return err
        }
        fmt::println(ev.string())
    }
}

function debug_raw_events(trc: io::Reader) -> Error {
    let (mutable rr, err) = raw::new_reader(trc)
    if err != nil {
        return err
    }
    loop {
        let (mutable ev, err) = rr.read_event()
        if err == io::eof {
            return nil
        } else if err != nil {
            return err
        }
        fmt::println(ev.string())
    }
}

function debug_events_footprint(trc: io::Reader) -> Error {
    let mutable cr = CountingReader { r: trc }
    let (mutable tr, err) = raw::new_reader(&cr)
    if err != nil {
        return err
    }
    struct EventStats {
        typ: tracev2::EventType,
        count: integer,
        bytes: integer,
    }
    let mutable stats: [EventStats; 256] = ([EventStats; 256])::zero()
    for i in 0..<stats.length() {
        stats[i].typ = i as tracev2::EventType
    }
    let mutable events_read = 0
    loop {
        let (mutable e, err) = tr.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            return err
        }
        let mutable s = &stats[e.ev]
        s.count += 1
        s.bytes += e.encoded_size()
        events_read += 1
    }
    slices::sort_func(stats[..], function(a: EventStats, b: EventStats) -> integer {
        return cmp::compare(b.bytes, a.bytes)
    })
    let specs = tr.version().specs()
    let mutable w = tabwriter::new_writer(os::stdout, 3, 8, 2, ' ', 0)
    fmt::fprintf(w, "Event\tBytes\t%%\tCount\t%%\n")
    fmt::fprintf(w, "-\t-\t-\t-\t-\n")
    for i in 0..<stats.length() {
        let stat = &stats[i]
        let mutable name = ""
        if stat.typ as integer >= specs.length() {
            name = fmt::sprintf("<unknown (%d)>", stat.typ)
        } else {
            name = specs[stat.typ].name
        }
        let bytes_pct = (stat.bytes as float) / (cr.bytes_read.load() as float) * 100
        let count_pct = (stat.count as float) / (events_read as float) * 100
        fmt::fprintf(w, "%s\t%d\t%.2f%%\t%d\t%.2f%%\n", name, stat.bytes, bytes_pct, stat.count, count_pct)
    }
    w.flush()
    return nil
}

struct CountingReader {
    r: io::Reader,
    bytes_read: atomic::Int64,
}

export function (mutable c: &CountingReader).read(buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = c.r.read(buf)
    c.bytes_read.add(n as int64)
    return (n, err)
}

type ByteCount = int64

export function (b: ByteCount).string() -> string {
    let mutable suffix: string = ""
    let mutable divisor: int64 = 0
    when {
        b < 1 << 10 => {
            suffix = "B"
            divisor = 1
        }
        b < 1 << 20 => {
            suffix = "KiB"
            divisor = 1 << 10
        }
        b < 1 << 30 => {
            suffix = "MiB"
            divisor = 1 << 20
        }
        b < 1 << 40 => {
            suffix = "GiB"
            divisor = 1 << 30
        }
    }
    if divisor == 1 {
        return fmt::sprintf("%d %s", b, suffix)
    }
    return fmt::sprintf("%.1f %s", (b as float) / (divisor as float), suffix)
}
