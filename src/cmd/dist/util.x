// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/dist/util.go
module main

import bytes
import flag
import fmt
import io
import os
import os.exec
import path.filepath
import sort
import strconv
import strings
import sync
import time
import unsafe as _

// pathf is fmt.Sprintf for generating paths
// (on windows it turns / into \ after the printf).
function pathf(format: string, args: [any]...) -> string {
    return filepath::clean(fmt::sprintf(format, args...))
}

// filter returns a slice containing the elements x from list for which f(x) == true.
function filter(list: [string], f: (string) -> boolean) -> [string] {
    let mutable out: [string] = nil
    for x in list {
        if f(x) {
            out = out.appending(x)
        }
    }
    return out
}

// uniq returns a sorted slice containing the unique elements of list.
function uniq(list: [string]) -> [string] {
    let out = ([string])::with_length(list.length())
    out.copy_from(list)
    sort::strings(out)
    let mutable keep = out[..<0]
    for x in out {
        if keep.length() == 0 or keep[keep.length() - 1] != x {
            keep = keep.appending(x)
        }
    }
    return keep
}

export const CHECK_EXIT = 1

export const SHOW_OUTPUT = 2

export const BACKGROUND = 4

//go:linkname output_lock cmd/dist.outputLock
let mutable output_lock: sync::Mutex

// run is like runEnv with no additional environment.
function run(dir: string, mode: integer, cmd: [string]...) -> string {
    return run_env(dir, mode, nil, cmd...)
}

//go:linkname run_env cmd/dist.runEnv
// run_env runs the command line cmd in dir with additional environment env.
// If mode has ShowOutput set and Background unset, run passes cmd's output to
// stdout/stderr directly. Otherwise, run returns cmd's output as a string.
// If mode has CheckExit set and the command fails, run calls fatalf.
// If mode has Background set, this command is being run as a
// Background job. Only bgrun should use the Background mode,
// not other callers.
function run_env(dir: string, mode: integer, env: [string], cmd: [string]...) -> string {
    if vflag > 1 {
        errprintf("run: %s\n", strings::join(cmd, " "))
    }
    let mutable xcmd = exec::command(cmd[0], cmd[1..]...)
    if env != nil {
        xcmd.env = os::environ().extend(env)
    }
    set_dir(xcmd, dir)
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    if mode & (BACKGROUND | SHOW_OUTPUT) == SHOW_OUTPUT {
        xcmd.stdout = os::stdout
        xcmd.stderr = os::stderr
        err = xcmd.run()
    } else {
        (data, err) = xcmd.combined_output()
    }
    if err != nil and mode & CHECK_EXIT != 0 {
        output_lock.lock()
        if data.length() > 0 {
            xprintf("%s\n", data)
        }
        output_lock.unlock()
        if mode & BACKGROUND != 0 {
            bghelpers.done()
        }
        fatalf("FAILED: %v: %v", strings::join(cmd, " "), err)
    }
    if mode & SHOW_OUTPUT != 0 {
        output_lock.lock()
        os::stdout.write(data)
        output_lock.unlock()
    }
    if vflag > 2 {
        errprintf("run: %s DONE\n", strings::join(cmd, " "))
    }
    return data as string
}

let mutable maxbg = 4

let bgwork = Channel<() -> unit>::new(1e5)

let mutable bghelpers: sync::WaitGroup

//go:linkname die_once cmd/dist.dieOnce
let mutable die_once: sync::Once

let dying = Channel<struct {}>::new()

function bginit() {
    bghelpers.add(maxbg)
    {
        let mutable i = 0
        while i < maxbg {
            concurrently { bghelper() }
            i += 1
        }
    }
}

function bghelper() {
    defer bghelpers.done()
    loop {
        wait race {
            dying.receive() => {
                return
            }
            let w = bgwork.receive() => {
                wait race {
                    dying.receive() => {
                        return
                    }
                    _ => {
                        w()
                    }
                }
            }
        }
    }
}

// bgrun is like run but runs the command in the background.
// CheckExit|ShowOutput mode is implied (since output cannot be returned).
// bgrun adds 1 to wg immediately, and calls Done when the work completes.
function bgrun(mutable wg: &sync::WaitGroup, dir: string, cmd: [string]...) {
    wg.add(1)
    bgwork.send(function() {
        defer wg.done()
        run(dir, CHECK_EXIT | SHOW_OUTPUT | BACKGROUND, cmd...)
    })
}

// bgwait waits for pending bgruns to finish.
// bgwait must be called from only a single task at a time.
function bgwait(mutable wg: &sync::WaitGroup) {
    let done = Channel<struct {}>::new()
    concurrently { function() {
        wg.wait()
        done.close()
    }() }
    wait race {
        done.receive() => {
        }
        dying.receive() => {
            wait race {
            }
        }
    }
}

// xgetwd returns the current directory.
function xgetwd() -> string {
    let (wd, err) = os::getwd()
    if err != nil {
        fatalf("%s", err)
    }
    return wd
}

// xrealwd returns the 'real' name for the given path.
// real is defined as what xgetwd returns in that directory.
function xrealwd(path: string) -> string {
    let old = xgetwd()
    {
        let err = os::chdir(path)
        if err != nil {
            fatalf("chdir %s: %v", path, err)
        }
    }
    let real = xgetwd()
    {
        let err = os::chdir(old)
        if err != nil {
            fatalf("chdir %s: %v", old, err)
        }
    }
    return real
}

// isdir reports whether p names an existing directory.
function isdir(p: string) -> boolean {
    let (fi, err) = os::stat(p)
    return err == nil and fi.is_dir()
}

// isfile reports whether p names an existing file.
function isfile(p: string) -> boolean {
    let (fi, err) = os::stat(p)
    return err == nil and fi.mode().is_regular()
}

// mtime returns the modification time of the file p.
function mtime(p: string) -> time::Time {
    let (fi, err) = os::stat(p)
    if err != nil {
        return time::Time {}
    }
    return fi.mod_time()
}

// readfile returns the content of the named file.
function readfile(file: string) -> string {
    let (data, err) = os::read_file(file)
    if err != nil {
        fatalf("%v", err)
    }
    return data as string
}

const WRITE_EXEC = 1

const WRITE_SKIP_SAME = 2

// writefile writes text to the named file, creating it if needed.
// if exec is non-zero, marks the file as executable.
// If the file already exists and has the expected content,
// it is not rewritten, to avoid changing the time stamp.
function writefile(text: string, file: string, flag: integer) {
    let new = text as [byte]
    if flag & WRITE_SKIP_SAME != 0 {
        let (old, err) = os::read_file(file)
        if err == nil and bytes::equal(old, new) {
            return
        }
    }
    let mutable mode = 0o666 as os::FileMode
    if flag & WRITE_EXEC != 0 {
        mode = 0o777
    }
    xremove(file)
    let err = os::write_file(file, new, mode)
    if err != nil {
        fatalf("%v", err)
    }
}

// xmkdir creates the directory p.
function xmkdir(p: string) {
    let err = os::mkdir(p, 0o777)
    if err != nil {
        fatalf("%v", err)
    }
}

// xmkdirall creates the directory p and its parents, as needed.
function xmkdirall(p: string) {
    let err = os::mkdir_all(p, 0o777)
    if err != nil {
        fatalf("%v", err)
    }
}

// xremove removes the file p.
function xremove(p: string) {
    if vflag > 2 {
        errprintf("rm %s\n", p)
    }
    os::remove(p)
}

// xremoveall removes the file or directory tree rooted at p.
function xremoveall(p: string) {
    if vflag > 2 {
        errprintf("rm -r %s\n", p)
    }
    os::remove_all(p)
}

// xreaddir replaces dst with a list of the names of the files and subdirectories in dir.
// The names are relative to dir; they are not full paths.
function xreaddir(dir: string) -> [string] {
    let (mutable f, mutable err) = os::open(dir)
    if err != nil {
        fatalf("%v", err)
    }
    defer f.close()
    let mutable names: [string] = nil
    (names, err) = f.readdirnames(-1)
    if err != nil {
        fatalf("reading %s: %v", dir, err)
    }
    return names
}

// xworkdir creates a new temporary directory to hold object files
// and returns the name of that directory.
function xworkdir() -> string {
    let (name, err) = os::mkdir_temp(os::getenv("GOTMPDIR"), "go-tool-dist-")
    if err != nil {
        fatalf("%v", err)
    }
    return name
}

// fatalf prints an error message to standard error and exits.
function fatalf(format: string, args: [any]...) {
    fmt::fprintf(os::stderr, "go tool dist: %s\n", fmt::sprintf(format, args...))
    die_once.do(function() {
        dying.close()
    })
    bghelpers.wait()
    xexit(2)
}

let mutable atexits: [() -> unit]

// xexit exits the process with return code n.
function xexit(n: integer) {
    {
        let mutable i = atexits.length() - 1
        while i >= 0 {
            atexits[i]()
            i -= 1
        }
    }
    os::exit(n)
}

// xatexit schedules the exit-handler f to be run when the program exits.
function xatexit(f: () -> unit) {
    atexits = atexits.appending(f)
}

// xprintf prints a message to standard output.
function xprintf(format: string, args: [any]...) {
    fmt::printf(format, args...)
}

// errprintf prints a message to standard output.
function errprintf(format: string, args: [any]...) {
    fmt::fprintf(os::stderr, format, args...)
}

function xgetgoarm() -> string {
    if gohostarch == "arm" and goarch == "arm" and goos == gohostos and goos != "android" {
        let out = run("", 0, os::args[0], "-check-goarm")
        let v1ok = strings::contains(out, "VFPv1 OK.")
        let v3ok = strings::contains(out, "VFPv3 OK.")
        if v1ok and v3ok {
            return "7"
        }
        if v1ok {
            return "6"
        }
        return "5"
    }
    return "7"
}

//go:linkname elf_is_little_endian cmd/dist.elfIsLittleEndian
// elf_is_little_endian detects if the ELF file is little endian.
function elf_is_little_endian(fn: string) -> boolean {
    let (mutable file, err) = os::open(fn)
    if err != nil {
        fatalf("failed to open file to determine endianness: %v", err)
    }
    defer file.close()
    let hdr: [byte; 16] = ([byte; 16])::zero()
    {
        let (_, err) = io::read_full(file, hdr[..])
        if err != nil {
            fatalf("failed to read ELF header to determine endianness: %v", err)
        }
    }
    when hdr[5] is {
        1 => {
            return true
        }
        2 => {
            return false
        }
        _ => {
            fatalf("unknown ELF endianness of %s: EI_DATA = %d", fn, hdr[5])
        }
    }
    panic("unreachable")
}

// Count is a flag.Value that is like a flag.Bool and a flag.Int.
// If used as -name, it increments the count, but -name=x sets the count.
// Used for verbose flag -v.
type Count = integer

export function (c: &Count).string() -> string {
    return fmt::sprint((*c) as integer)
}

export function (mutable c: &Count).set(s: string) -> Error {
    when s is {
        "true" => {
            *c += 1
        }
        "false" => {
            *c = 0
        }
        _ => {
            let (n, err) = strconv::atoi(s)
            if err != nil {
                return fmt::errorf("invalid count %q", s)
            }
            *c = n as Count
        }
    }
    return nil
}

export function (c: &Count).is_bool_flag() -> boolean {
    return true
}

function xflagparse(maxargs: integer) {
    flag::var((&vflag) as &Count, "v", "verbosity")
    flag::parse()
    if maxargs >= 0 and flag::n_arg() > maxargs {
        flag::usage()
    }
}
