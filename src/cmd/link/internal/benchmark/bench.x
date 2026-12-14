// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package benchmark provides a Metrics object that enables memory and CPU
// profiling for the linker. The Metrics objects can be used to mark stages
// of the code, and name the measurements during that stage. There is also
// optional GCs that can be performed at the end of each stage, so you
// can get an accurate measurement of how each stage changes live memory.

// Translated from go1.27.5 src/cmd/link/internal/benchmark/bench.go
module benchmark

import fmt
import io
import os
import runtime
import runtime.pprof
import time
import unicode

export type Flags = integer

export const GC = 1

export const NO_GC: Flags = 0

export struct Metrics {
    gc: Flags,
    marks: [&Mark],
    cur_mark: &Mark,
    filebase: string,
    pprof_file: &os::File,
}

struct Mark {
    name: string,
    start_m: runtime::MemStats,
    end_m: runtime::MemStats,
    gc_m: runtime::MemStats,
    start_t: time::Time,
    end_t: time::Time,
}

// new creates a new Metrics object.
// Typical usage should look like:
// func main() {
// filename := "" // Set to enable per-phase pprof file output.
// bench := benchmark.New(benchmark.GC, filename)
// defer bench.Report(os.Stdout)
// // etc
// bench.Start("foo")
// foo()
// bench.Start("bar")
// bar()
// }
// Note that a nil Metrics object won't cause any errors, so one could write
// code like:
// func main() {
// enableBenchmarking := flag.Bool("enable", true, "enables benchmarking")
// flag.Parse()
// var bench *benchmark.Metrics
// if *enableBenchmarking {
// bench = benchmark.New(benchmark.GC)
// }
// bench.Start("foo")
// // etc.
// }
export function new(gc: Flags, filebase: string) -> &Metrics {
    if gc == GC {
        runtime::gc()
    }
    return &Metrics { gc: gc, filebase: filebase }
}

// Metrics.report reports the metrics.
// Closes the currently Start(ed) range, and writes the report to the given io.Writer.
export function (mutable m: &Metrics).report(w: io::Writer) {
    if m == nil {
        return
    }
    m.close_mark()
    let mutable gc_string = ""
    if m.gc == GC {
        gc_string = "_GC"
    }
    let mutable tot_time: time::Duration = 0
    for cur_mark in m.marks {
        let dur = cur_mark.end_t.sub(cur_mark.start_t)
        tot_time += dur
        fmt::fprintf(w, "%s 1 %d ns/op", make_bench_string(cur_mark.name + gc_string), dur.nanoseconds())
        fmt::fprintf(w, "\t%d B/op", cur_mark.end_m.total_alloc - cur_mark.start_m.total_alloc)
        fmt::fprintf(w, "\t%d allocs/op", cur_mark.end_m.mallocs - cur_mark.start_m.mallocs)
        if m.gc == GC {
            fmt::fprintf(w, "\t%d live-B", cur_mark.gc_m.heap_alloc)
        } else {
            fmt::fprintf(w, "\t%d heap-B", cur_mark.end_m.heap_alloc)
        }
        fmt::fprintf(w, "\n")
    }
    fmt::fprintf(w, "%s 1 %d ns/op\n", make_bench_string("total time" + gc_string), tot_time.nanoseconds())
}

// Metrics.start marks the beginning of a new measurement phase.
// Once a metric is started, it continues until either a Report is issued, or another Start is called.
export function (mutable m: &Metrics).start(name: string) {
    if m == nil {
        return
    }
    m.close_mark()
    m.cur_mark = &Mark { name: name }
    if m.should_p_prof() {
        let (f, mutable err) = os::create(make_p_prof_filename(m.filebase, name, "cpuprof"))
        if err != nil {
            panic(err)
        }
        m.pprof_file = f
        {
            err = pprof::start_cpu_profile(m.pprof_file)
            if err != nil {
                panic(err)
            }
        }
    }
    runtime::read_mem_stats(&m.cur_mark.start_m)
    m.cur_mark.start_t = time::now()
}

function (mutable m: &Metrics).close_mark() {
    if m == nil or m.cur_mark == nil {
        return
    }
    m.cur_mark.end_t = time::now()
    if m.should_p_prof() {
        pprof::stop_cpu_profile()
        m.pprof_file.close()
        m.pprof_file = nil
    }
    runtime::read_mem_stats(&m.cur_mark.end_m)
    if m.gc == GC {
        runtime::gc()
        runtime::read_mem_stats(&m.cur_mark.gc_m)
        if m.should_p_prof() {
            runtime::gc()
            let (mutable f, mutable err) = os::create(make_p_prof_filename(m.filebase, m.cur_mark.name, "memprof"))
            if err != nil {
                panic(err)
            }
            err = pprof::write_heap_profile(f)
            if err != nil {
                panic(err)
            }
            err = f.close()
            if err != nil {
                panic(err)
            }
        }
    }
    m.marks = m.marks.appending(m.cur_mark)
    m.cur_mark = nil
}

// Metrics.should_p_prof returns true if we should be doing pprof runs.
function (m: &Metrics).should_p_prof() -> boolean {
    return m != nil and m.filebase.length() > 0
}

// make_bench_string makes a benchmark string consumable by Go's benchmarking tools.
function make_bench_string(name: string) -> string {
    let mutable need_cap = true
    let mutable ret = "Benchmark" as [character]
    for r in name {
        if unicode::is_space(r) {
            need_cap = true
            continue
        }
        if need_cap {
            r = unicode::to_upper(r)
            need_cap = false
        }
        ret = ret.appending(r)
    }
    return ret as string
}

function make_p_prof_filename(filebase: string, name: string, typ: string) -> string {
    return fmt::sprintf("%s_%s.%s", filebase, make_bench_string(name), typ)
}
