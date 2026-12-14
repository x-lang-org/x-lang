// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/gofmt/gofmt.go
module main

import bytes
import context
import flag
import fmt
import go.ast
import go.parser
import go.printer
import go.scanner
import go.token
import internal.diff
import io
import io.fs
import math.rand
import os
import path.filepath
import runtime
import runtime.pprof
import strconv
import strings
import cmd.internal.telemetry.counter
import "golang.org/x/sync/semaphore"

// main operation modes
let list = flag::bool_val("l", false, "list files whose formatting differs from gofmt's")

let write = flag::bool_val("w", false, "write result to (source) file instead of stdout")

let rewrite_rule = flag::string_val("r", "", "rewrite rule (e.g., 'a[b:len(a)] -> a[b:]')")

let simplify_ast = flag::bool_val("s", false, "simplify code")

let do_diff = flag::bool_val("d", false, "display diffs instead of rewriting files")

let all_errors = flag::bool_val("e", false, "report all errors (not just the first 10 on different lines)")

// debugging
let cpuprofile = flag::string_val("cpuprofile", "", "write cpu profile to this file")

// errors
let err_formatting_differs = fmt::errorf("formatting differs from gofmt's")

const TAB_WIDTH = 8

const PRINTER_MODE = printer::USE_SPACES | printer::TAB_INDENT | PRINTER_NORMALIZE_NUMBERS

// PRINTER_NORMALIZE_NUMBERS means to canonicalize number literal prefixes
// and exponents while printing. See https://golang.org/doc/go1.13#gofmt.
// This value is defined in go/printer specifically for go/format and cmd/gofmt.
const PRINTER_NORMALIZE_NUMBERS = 1 << 30

// fd_sem guards the number of concurrently-open file descriptors.
// For now, this is arbitrarily set to 200, based on the observation that many
// platforms default to a kernel limit of 256. Ideally, perhaps we should derive
// it from rlimit on platforms that support that system call.
// File descriptors opened from outside of this package are not tracked,
// so this limit may be approximate.
let fd_sem = Channel<boolean>::new(200)

let mutable rewrite: (&token::FileSet, &ast::File) -> &ast::File

let mutable parser_mode: parser::Mode

function usage() {
    fmt::fprintf(os::stderr, "usage: gofmt [flags] [path ...]\n")
    flag::print_defaults()
}

function init_parser_mode() {
    parser_mode = parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION
    if *all_errors {
        parser_mode |= parser::ALL_ERRORS
    }
    if *rewrite_rule == "" {
        parser_mode |= parser::SKIP_OBJECT_RESOLUTION
    }
}

function is_go_filename(name: string) -> boolean {
    return not strings::has_prefix(name, ".") and strings::has_suffix(name, ".go")
}

// A sequencer performs concurrent tasks that may write output, but emits that
// output in a deterministic order.
struct Sequencer {
    max_weight: int64,
    sem: &semaphore::Weighted,
    prev: Channel<&ReporterState>,
}

// new_sequencer returns a sequencer that allows concurrent tasks up to maxWeight
// and writes tasks' output to out and err.
function new_sequencer(max_weight: int64, out: io::Writer, err: io::Writer) -> &Sequencer {
    let sem = semaphore::new_weighted(max_weight)
    let prev = Channel<&ReporterState>::new(1)
    prev.send(&ReporterState { out: out, err: err })
    return &Sequencer { max_weight: max_weight, sem: sem, prev: prev }
}

// EXCLUSIVE is a weight that can be passed to a sequencer to cause
// a task to be executed without any other concurrent tasks.
const EXCLUSIVE = -1

// Sequencer.add blocks until the sequencer has enough weight to spare, then adds f as a
// task to be executed concurrently.
// If the weight is either negative or larger than the sequencer's maximum
// weight, Add blocks until all other tasks have completed, then the task
// executes exclusively (blocking all other calls to Add until it completes).
// f may run concurrently in a task, but its output to the passed-in
// reporter will be sequential relative to the other tasks in the sequencer.
// If f invokes a method on the reporter, execution of that method may block
// until the previous task has finished. (To maximize concurrency, f should
// avoid invoking the reporter until it has finished any parallelizable work.)
// If f returns a non-nil error, that error will be reported after f's output
// (if any) and will cause a nonzero final exit code.
export function (mutable s: &Sequencer).add(mutable weight: int64, mutable f: (&Reporter) -> Error) {
    if weight < 0 or weight > s.max_weight {
        weight = s.max_weight
    }
    {
        let err = s.sem.acquire(context::todo(), weight)
        if err != nil {
            weight = 0
            f = function(_: &Reporter) -> Error {
                return err
            }
        }
    }
    let mutable r = &Reporter { prev: s.prev }
    let next = Channel<&ReporterState>::new(1)
    s.prev = next
    concurrently { function() {
        {
            let err = f(r)
            if err != nil {
                r.report(err)
            }
        }
        next.send(r.get_state())
        s.sem.release(weight)
    }() }
}

// Sequencer.add_report prints an error to s after the output of any previously-added
// tasks, causing the final exit code to be nonzero.
export function (mutable s: &Sequencer).add_report(err: Error) {
    s.add(0, function(_: &Reporter) -> Error {
        return err
    })
}

// Sequencer.get_exit_code waits for all previously-added tasks to complete, then returns an
// exit code for the sequence suitable for passing to os.Exit.
export function (mutable s: &Sequencer).get_exit_code() -> integer {
    let c = Channel<integer>::new(1)
    s.add(0, function(mutable r: &Reporter) -> Error {
        c.send(r.exit_code())
        return nil
    })
    return c.receive()
}

// A reporter reports output, warnings, and errors.
struct Reporter {
    prev: Channel<&ReporterState>,
    state: &ReporterState,
}

// ReporterState carries the state of a reporter instance.
// Only one reporter at a time may have access to a reporterState.
struct ReporterState {
    out: io::Writer,
    err: io::Writer,
    exit_code: integer,
}

// Reporter.get_state blocks until any prior reporters are finished with the reporter
// state, then returns the state for manipulation.
function (mutable r: &Reporter).get_state() -> &ReporterState {
    if r.state == nil {
        r.state = r.prev.receive()
    }
    return r.state
}

// Reporter.warnf emits a warning message to the reporter's error stream,
// without changing its exit code.
export function (mutable r: &Reporter).warnf(format: string, args: [any]...) {
    fmt::fprintf(r.get_state().err, format, args...)
}

// Reporter.write emits a slice to the reporter's output stream.
// Any error is returned to the caller, and does not otherwise affect the
// reporter's exit code.
export function (mutable r: &Reporter).write(p: [byte]) -> (integer, Error) {
    return r.get_state().out.write(p)
}

// Reporter.report emits a non-nil error to the reporter's error stream,
// changing its exit code to a nonzero value.
export function (mutable r: &Reporter).report(err: Error) {
    if err == nil {
        panic("Report with nil error")
    }
    let mutable st = r.get_state()
    if err == err_formatting_differs {
        st.exit_code = 1
    } else {
        scanner::print_error(st.err, err)
        st.exit_code = 2
    }
}

export function (mutable r: &Reporter).exit_code() -> integer {
    return r.get_state().exit_code
}

// If info == nil, we are formatting stdin instead of a file.
// If in == nil, the source is the contents of the file with the given filename.
function process_file(filename: string, info: fs::FileInfo, in: io::Reader, mutable r: &Reporter) -> Error {
    let (src, mutable err) = read_file(filename, info, in)
    if err != nil {
        return err
    }
    let file_set = token::new_file_set()
    let fragment_ok = info == nil
    let mutable file: &ast::File = nil
    let mutable source_adj: ([byte], integer) -> [byte] = nil
    let mutable indent_adj: integer = 0
    (file, source_adj, indent_adj, err) = parse(file_set, filename, src, fragment_ok)
    if err != nil {
        return err
    }
    if rewrite != nil {
        if source_adj == nil {
            file = rewrite(file_set, file)
        } else {
            r.warnf("warning: rewrite ignored for incomplete programs\n")
        }
    }
    ast::sort_imports(file_set, file)
    if *simplify_ast {
        simplify(file)
    }
    let mutable res: [byte] = nil
    (res, err) = format(file_set, file, source_adj, indent_adj, src, printer::Config { mode: PRINTER_MODE, tabwidth: TAB_WIDTH })
    if err != nil {
        return err
    }
    if not bytes::equal(src, res) {
        if *list {
            fmt::fprintln(r, filename)
        }
        if *write {
            if info == nil {
                panic("-w should not have been allowed with stdin")
            }
            let perm = info.mode().perm()
            {
                let err = write_file(filename, src, res, perm)
                if err != nil {
                    return err
                }
            }
        }
        if *do_diff {
            let new_name = filepath::to_slash(filename)
            let old_name = new_name + ".orig"
            r.write(diff::diff(old_name, src, new_name, res))
            return err_formatting_differs
        }
    }
    if not (*list) and not (*write) and not (*do_diff) {
        (_, err) = r.write(res)
    }
    return err
}

// read_file reads the contents of filename, described by info.
// If in is non-nil, readFile reads directly from it.
// Otherwise, readFile opens and reads the file itself,
// with the number of concurrently-open files limited by fdSem.
function read_file(filename: string, info: fs::FileInfo, mutable in: io::Reader) -> ([byte], Error) {
    if in == nil {
        fd_sem.send(true)
        let mutable err: Error = nil
        let mutable f: &os::File = nil
        (f, err) = os::open(filename)
        if err != nil {
            return (nil, err)
        }
        in = f
        defer function() {
            f.close()
            fd_sem.receive()
        }()
    }
    let mutable size = -1
    if info != nil and info.mode().is_regular() and info.size() as integer as int64 == info.size() {
        size = info.size() as integer
    }
    if size + 1 <= 0 {
        let mutable err: Error = nil
        let mutable src: [byte] = nil
        (src, err) = io::read_all(in)
        if err != nil {
            return (nil, err)
        }
        return (src, nil)
    }
    let src = ([byte])::with_length(size + 1)
    let (n, err) = io::read_full(in, src)
    when err is {
        nil | io::eof | io::err_unexpected_eof => {
        }
        _ => {
            return (nil, err)
        }
    }
    if n < size {
        return (nil, fmt::errorf("error: size of %s changed during reading (from %d to %d bytes)", filename, size, n))
    } else if n > size {
        return (nil, fmt::errorf("error: size of %s changed during reading (from %d to >=%d bytes)", filename, size, src.length()))
    }
    return (src[..<n], nil)
}

function main() {
    let max_weight = (2 << 20) * (runtime::gomaxprocs(0) as int64)
    let mutable s = new_sequencer(max_weight, os::stdout, os::stderr)
    gofmt_main(s)
    os::exit(s.get_exit_code())
}

function gofmt_main(mutable s: &Sequencer) {
    counter::open()
    flag::usage = usage
    flag::parse()
    counter::inc("gofmt/invocations")
    counter::count_flags("gofmt/flag:", *flag::command_line)
    if *cpuprofile != "" {
        fd_sem.send(true)
        let (mutable f, err) = os::create(*cpuprofile)
        if err != nil {
            s.add_report(fmt::errorf("creating cpu profile: %s", err))
            return
        }
        defer function() {
            f.close()
            fd_sem.receive()
        }()
        pprof::start_cpu_profile(f)
        defer pprof::stop_cpu_profile()
    }
    init_parser_mode()
    init_rewrite()
    let args = flag::args()
    if args.length() == 0 {
        if *write {
            s.add_report(fmt::errorf("error: cannot use -w with standard input"))
            return
        }
        s.add(0, function(r: &Reporter) -> Error {
            return process_file("<standard input>", nil, os::stdin, r)
        })
        return
    }
    for arg in args {
        {
            let err = filepath::walk_dir(arg, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
                when {
                    err != nil => {
                        return err
                    }
                    d.is_dir() => {
                        return nil
                    }
                    path == arg => {
                    }
                    not is_go_filename(d.name()) => {
                        return nil
                    }
                }
                let mutable info: fs::FileInfo = nil
                (info, err) = d.info()
                if err != nil {
                    return err
                }
                s.add(file_weight(path, info), function(r: &Reporter) -> Error {
                    return process_file(path, info, nil, r)
                })
                return nil
            })
            if err != nil {
                s.add_report(err)
            }
        }
    }
}

function file_weight(path: string, mutable info: fs::FileInfo) -> int64 {
    if info == nil {
        return EXCLUSIVE
    }
    if info.mode().type() == fs::MODE_SYMLINK {
        let mutable err: Error = nil
        (info, err) = os::stat(path)
        if err != nil {
            return EXCLUSIVE
        }
    }
    if not info.mode().is_regular() {
        return EXCLUSIVE
    }
    return info.size()
}

// write_file updates a file with the new formatted data.
function write_file(filename: string, orig: [byte], formatted: [byte], perm: fs::FileMode) -> Error {
    let (bakname, mutable err) = backup_file(filename, orig, perm)
    if err != nil {
        return err
    }
    fd_sem.send(true)
    defer function() {
        fd_sem.receive()
    }()
    let mutable fout: &os::File = nil
    (fout, err) = os::open_file(filename, os::O_WRONLY, perm)
    if err != nil {
        os::remove(bakname)
        return err
    }
    defer fout.close()
    let restore_fail = function(err: Error) {
        fmt::fprintf(os::stderr, "gofmt: %s: error restoring file to original: %v; backup in %s\n", filename, err, bakname)
    }
    let mutable n: integer = 0
    (n, err) = fout.write(formatted)
    if err == nil {
        err = fout.truncate(n as int64)
    }
    if err != nil {
        if n == 0 {
            os::remove(bakname)
            return err
        }
        let (no, mutable erro) = fout.write_at(orig, 0)
        if erro != nil {
            restore_fail(erro)
            return err
        }
        if no < n {
            {
                erro = fout.truncate(no as int64)
                if erro != nil {
                    restore_fail(erro)
                    return err
                }
            }
        }
        {
            let erro = fout.close()
            if erro != nil {
                restore_fail(erro)
                return err
            }
        }
        os::remove(bakname)
        return err
    }
    {
        let err = fout.close()
        if err != nil {
            restore_fail(err)
            return err
        }
    }
    os::remove(bakname)
    return nil
}

// backup_file writes data to a new file named filename<number> with permissions perm,
// with <number> randomly chosen such that the file name is unique. backupFile returns
// the chosen file name.
function backup_file(filename: string, data: [byte], perm: fs::FileMode) -> (string, Error) {
    fd_sem.send(true)
    defer function() {
        fd_sem.receive()
    }()
    let next_random = function() -> string {
        return strconv::itoa(rand::int_val())
    }
    let (dir, base) = filepath::split(filename)
    let mutable bakname: string = ""
    let mutable f: &os::File = nil
    loop {
        bakname = filepath::join(dir, base + "." + next_random())
        let mutable err: Error = nil
        (f, err) = os::open_file(bakname, os::O_RDWR | os::O_CREATE | os::O_EXCL, perm)
        if err == nil {
            break
        }
        if not os::is_exist(err) {
            return ("", err)
        }
    }
    let (_, mutable err) = f.write(data)
    {
        let err1 = f.close()
        if err == nil {
            err = err1
        }
    }
    return (bakname, err)
}
