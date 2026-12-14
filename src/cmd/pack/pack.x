// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/pack/pack.go
module main

import cmd.internal.archive
import cmd.internal.objabi
import cmd.internal.telemetry.counter
import fmt
import io
import io.fs
import log
import os
import path.filepath

const USAGE_MESSAGE = "Usage: pack op file.a [name....]\nWhere op is one of cprtx optionally followed by v for verbose output.\nFor compatibility with old Go build environments the op string grc is\naccepted as a synonym for c.\n\nFor more information, run\n\tgo doc cmd/pack"

function usage() {
    fmt::fprintln(os::stderr, USAGE_MESSAGE)
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("pack: ")
    counter::open()
    objabi::flagparse(usage)
    if os::args.length() < 3 {
        log::print("not enough arguments")
        fmt::fprintln(os::stderr)
        usage()
    }
    set_op(os::args[1])
    counter::inc("pack/invocations")
    counter::inc("pack/op:" + (op as string))
    let mutable ar: &Archive = nil
    when op is {
        'p' => {
            ar = open_archive(os::args[2], os::O_RDONLY, os::args[3..])
            ar.scan(ar.print_contents)
        }
        'r' => {
            ar = open_archive(os::args[2], os::O_RDWR | os::O_CREATE, os::args[3..])
            ar.add_files()
        }
        'c' => {
            ar = open_archive(os::args[2], os::O_RDWR | os::O_TRUNC | os::O_CREATE, os::args[3..])
            ar.add_pkgdef()
            ar.add_files()
        }
        't' => {
            ar = open_archive(os::args[2], os::O_RDONLY, os::args[3..])
            ar.scan(ar.table_of_contents)
        }
        'x' => {
            ar = open_archive(os::args[2], os::O_RDONLY, os::args[3..])
            ar.scan(ar.extract_contents)
        }
        _ => {
            log::printf("invalid operation %q", os::args[1])
            fmt::fprintln(os::stderr)
            usage()
        }
    }
    if ar.files.length() > 0 {
        log::fatalf("file %q not in archive", ar.files[0])
    }
}

let mutable op: character = '\0'

let mutable verbose: boolean = false

// set_op parses the operation string (first argument).
function set_op(mutable arg: string) {
    if arg == "grc" {
        arg = "c"
    }
    for r in arg {
        when r is {
            'c' | 'p' | 'r' | 't' | 'x' => {
                if op != 0 {
                    usage()
                }
                op = r
            }
            'v' => {
                if verbose {
                    usage()
                }
                verbose = true
            }
            _ => {
                usage()
            }
        }
    }
}

const AR_HEADER = "!<arch>\n"

// An Archive represents an open archive file. It is always scanned sequentially
// from start to end, without backing up.
export struct Archive {
    a: &archive::Archive,
    files: [string],
    pad: integer,
    match_all: boolean,
}

// archive opens (and if necessary creates) the named archive.
function open_archive(name: string, mode: integer, files: [string]) -> &Archive {
    let (f, mutable err) = os::open_file(name, mode, 0o666)
    if err != nil {
        log::fatal(err)
    }
    let mutable a: &archive::Archive = nil
    if mode & os::O_TRUNC != 0 {
        (a, err) = archive::new(f)
    } else {
        (a, err) = archive::parse(f, verbose)
        if err != nil and mode & os::O_CREATE != 0 {
            (a, err) = archive::new(f)
        }
    }
    if err != nil {
        log::fatal(err)
    }
    for f in a.entries {
        if not filepath::is_local(f.name) or filepath::base(f.name) != f.name {
            log::fatalf("%q: invalid name", f.name)
        }
    }
    return &Archive { a: a, files: files, match_all: files.length() == 0 }
}

// Archive.scan scans the archive and executes the specified action on each entry.
function (mutable ar: &Archive).scan(action: (&archive::Entry) -> unit) {
    for i in 0..<ar.a.entries.length() {
        let e = &ar.a.entries[i]
        action(e)
    }
}

// list_entry prints to standard output a line describing the entry.
function list_entry(mutable e: &archive::Entry, verbose: boolean) {
    if verbose {
        fmt::fprintf(stdout, "%s\n", e.string())
    } else {
        fmt::fprintf(stdout, "%s\n", e.name)
    }
}

// Archive.output copies the entry to the specified writer.
function (mutable ar: &Archive).output(e: &archive::Entry, w: io::Writer) {
    let r = io::new_section_reader(ar.a.file(), e.data.offset, e.data.size)
    let (n, err) = io::copy(w, r)
    if err != nil {
        log::fatal(err)
    }
    if n != e.data.size {
        log::fatal("short file")
    }
}

// Archive.match reports whether the entry matches the argument list.
// If it does, it also drops the file from the to-be-processed list.
function (mutable ar: &Archive).match(e: &archive::Entry) -> boolean {
    if ar.match_all {
        return true
    }
    for (i, name) in ar.files {
        if e.name == name {
            ar.files[i..].copy_from(ar.files[i + 1..])
            ar.files = ar.files[..<ar.files.length() - 1]
            return true
        }
    }
    return false
}

// Archive.add_files adds files to the archive. The archive is known to be
// sane and we are positioned at the end. No attempt is made
// to check for existing files.
function (mutable ar: &Archive).add_files() {
    if ar.files.length() == 0 {
        usage()
    }
    for file in ar.files {
        if verbose {
            fmt::printf("%s\n", file)
        }
        let (mutable f, mutable err) = os::open(file)
        if err != nil {
            log::fatal(err)
        }
        let mutable aro: &archive::Archive = nil
        (aro, err) = archive::parse(f, false)
        if err != nil or not is_go_compiler_obj_file(aro) {
            f.seek(0, io::SEEK_START)
            ar.add_file(f)
            jump 'close
        }
        for e in aro.entries {
            if e.type != archive::ENTRY_GO_OBJ or e.name != "_go_.o" {
                continue
            }
            ar.a.add_entry(archive::ENTRY_GO_OBJ, filepath::base(file), 0, 0, 0, 0o644, e.data.size, io::new_section_reader(f, e.data.offset, e.data.size))
        }
        label 'close:
        f.close()
    }
    ar.files = nil
}

// FileLike abstracts the few methods we need, so we can test without needing real files.
export interface FileLike {
    function name() -> string
    function stat() -> (fs::FileInfo, Error)
    function read(_: [byte]) -> (integer, Error)
    function close() -> Error
}

// Archive.add_file adds a single file to the archive
function (mutable ar: &Archive).add_file(fd: FileLike) {
    let (info, err) = fd.stat()
    if err != nil {
        log::fatal(err)
    }
    let mtime = 0 as int64
    let uid = 0
    let gid = 0
    ar.a.add_entry(archive::ENTRY_NATIVE_OBJ, info.name(), mtime, uid, gid, info.mode(), info.size(), fd)
}

// Archive.add_pkgdef adds the __.PKGDEF file to the archive, copied
// from the first Go object file on the file list, if any.
// The archive is known to be empty.
function (mutable ar: &Archive).add_pkgdef() {
    let mutable done = false
    for file in ar.files {
        let (mutable f, mutable err) = os::open(file)
        if err != nil {
            log::fatal(err)
        }
        let mutable aro: &archive::Archive = nil
        (aro, err) = archive::parse(f, false)
        if err != nil or not is_go_compiler_obj_file(aro) {
            jump 'close
        }
        for e in aro.entries {
            if e.type != archive::ENTRY_PKG_DEF {
                continue
            }
            if verbose {
                fmt::printf("__.PKGDEF # %s\n", file)
            }
            ar.a.add_entry(archive::ENTRY_PKG_DEF, "__.PKGDEF", 0, 0, 0, 0o644, e.data.size, io::new_section_reader(f, e.data.offset, e.data.size))
            done = true
        }
        label 'close:
        f.close()
        if done {
            break
        }
    }
}

// can be modified for testing.
let stdout: io::Writer = os::stdout

// Archive.print_contents implements the 'p' command.
function (mutable ar: &Archive).print_contents(e: &archive::Entry) {
    ar.extract_contents1(e, stdout)
}

// Archive.table_of_contents implements the 't' command.
function (mutable ar: &Archive).table_of_contents(e: &archive::Entry) {
    if ar.match(e) {
        list_entry(e, verbose)
    }
}

// Archive.extract_contents implements the 'x' command.
function (mutable ar: &Archive).extract_contents(e: &archive::Entry) {
    ar.extract_contents1(e, nil)
}

function (mutable ar: &Archive).extract_contents1(e: &archive::Entry, mutable out: io::Writer) {
    if ar.match(e) {
        if verbose {
            list_entry(e, false)
        }
        if out == nil {
            let (mutable f, err) = os::open_file(e.name, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o444)
            if err != nil {
                log::fatal(err)
            }
            defer f.close()
            out = f
        }
        ar.output(e, out)
    }
}

// is_go_compiler_obj_file reports whether file is an object file created
// by the Go compiler, which is an archive file with exactly one entry
// of __.PKGDEF, or _go_.o, or both entries.
function is_go_compiler_obj_file(a: &archive::Archive) -> boolean {
    when a.entries.length() is {
        1 => {
            return (a.entries[0].type == archive::ENTRY_GO_OBJ and a.entries[0].name == "_go_.o") or (a.entries[0].type == archive::ENTRY_PKG_DEF and a.entries[0].name == "__.PKGDEF")
        }
        2 => {
            let mutable found_pkg_def: boolean = false
            let mutable found_go: boolean = false
            for e in a.entries {
                if e.type == archive::ENTRY_PKG_DEF and e.name == "__.PKGDEF" {
                    found_pkg_def = true
                }
                if e.type == archive::ENTRY_GO_OBJ and e.name == "_go_.o" {
                    found_go = true
                }
            }
            return found_pkg_def and found_go
        }
        _ => {
            return false
        }
    }
}
