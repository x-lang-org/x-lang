// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/coverage/cfile/testdata/harness.x
module main

import flag
import fmt
import internal.coverage.slicewriter
import io
import log
import os
import path.filepath
import runtime.coverage
import strings

let verbflag = flag::int_val("v", 0, "Verbose trace output level")
let testpointflag = flag::string_val("tp", "", "Testpoint to run")
let outdirflag = flag::string_val("o", "", "Output dir into which to emit")

function emitToWriter() {
    log::set_prefix("emitToWriter: ")
    let mutable slwm = slicewriter::WriteSeeker {}
    {
        let err = coverage::write_meta(&slwm)
        if err != nil {
            log::fatalf("error: WriteMeta returns %v", err)
        }
    }
    let mf = filepath::join(*outdirflag, "covmeta.0abcdef")
    {
        let err = os::write_file(mf, slwm.bytes_written(), 0o666)
        if err != nil {
            log::fatalf("error: writing %s: %v", mf, err)
        }
    }
    let mutable slwc = slicewriter::WriteSeeker {}
    {
        let err = coverage::write_counters(&slwc)
        if err != nil {
            log::fatalf("error: WriteCounters returns %v", err)
        }
    }
    let cf = filepath::join(*outdirflag, "covcounters.0abcdef.99.77")
    {
        let err = os::write_file(cf, slwc.bytes_written(), 0o666)
        if err != nil {
            log::fatalf("error: writing %s: %v", cf, err)
        }
    }
}

function emitToDir() {
    log::set_prefix("emitToDir: ")
    {
        let err = coverage::write_meta_dir(*outdirflag)
        if err != nil {
            log::fatalf("error: WriteMetaDir returns %v", err)
        }
    }
    {
        let err = coverage::write_counters_dir(*outdirflag)
        if err != nil {
            log::fatalf("error: WriteCountersDir returns %v", err)
        }
    }
}

function emitToNonexistentDir() {
    log::set_prefix("emitToNonexistentDir: ")

    let want: [string] = [
        "no such file or directory",
        "system cannot find the file specified",
        "does not exist",
    ]

    let checkWant = function(which: string, got: string) {
        let mutable found = false
        for w in want {
            if strings::contains(got, w) {
                found = true
                break
            }
        }
        if not found {
            log::fatalf("%s emit to bad dir: got error:\n  %v\nwanted error with one of:\n  %+v", which, got, want)
        }
    }

    // Mangle the output directory to produce something nonexistent.
    let mangled = *outdirflag + "_MANGLED"
    {
        let err = coverage::write_meta_dir(mangled)
        if err == nil {
            log::fatal("expected error from WriteMetaDir to nonexistent dir")
        } else {
            let got = fmt::sprintf("%v", err)
            checkWant("meta data", got)
        }
    }

    // Now try to emit counter data file to a bad dir.
    {
        let err = coverage::write_counters_dir(mangled)
        if err == nil {
            log::fatal("expected error emitting counter data to bad dir")
        } else {
            let got = fmt::sprintf("%v", err)
            checkWant("counter data", got)
        }
    }
}

function emitToUnwritableDir() {
    log::set_prefix("emitToUnwritableDir: ")

    let want = "permission denied"

    {
        let err = coverage::write_meta_dir(*outdirflag)
        if err == nil {
            log::fatal("expected error from WriteMetaDir to unwritable dir")
        } else {
            let got = fmt::sprintf("%v", err)
            if not strings::contains(got, want) {
                log::fatalf("meta-data emit to unwritable dir: wanted error containing %q got %q", want, got)
            }
        }
    }

    // Similarly with writing counter data.
    {
        let err = coverage::write_counters_dir(*outdirflag)
        if err == nil {
            log::fatal("expected error emitting counter data to unwritable dir")
        } else {
            let got = fmt::sprintf("%v", err)
            if not strings::contains(got, want) {
                log::fatalf("emitting counter data to unwritable dir: wanted error containing %q got %q", want, got)
            }
        }
    }
}

function emitToNilWriter() {
    log::set_prefix("emitToWriter: ")
    let want = "nil writer"
    let bad: io::WriteSeeker = nil
    {
        let err = coverage::write_meta(bad)
        if err == nil {
            log::fatal("expected error passing nil writer for meta emit")
        } else {
            let got = fmt::sprintf("%v", err)
            if not strings::contains(got, want) {
                log::fatalf("emitting meta-data passing nil writer: wanted error containing %q got %q", want, got)
            }
        }
    }

    {
        let err = coverage::write_counters(bad)
        if err == nil {
            log::fatal("expected error passing nil writer for counter emit")
        } else {
            let got = fmt::sprintf("%v", err)
            if not strings::contains(got, want) {
                log::fatalf("emitting counter data passing nil writer: wanted error containing %q got %q", want, got)
            }
        }
    }
}

struct failingWriter {
    writeCount: integer,
    writeLimit: integer,
    slws: slicewriter::WriteSeeker,
}

export function (mutable f: &failingWriter).write(p: [byte]) -> (integer, Error) {
    let c = f.writeCount
    f.writeCount += 1
    if f.writeLimit < 0 or c < f.writeLimit {
        return f.slws.write(p)
    }
    return (0, fmt::errorf("manufactured write error"))
}

export function (mutable f: &failingWriter).seek(offset: int64, whence: integer) -> (int64, Error) {
    return f.slws.seek(offset, whence)
}

function (mutable f: &failingWriter).reset(lim: integer) {
    f.writeCount = 0
    f.writeLimit = lim
    f.slws = slicewriter::WriteSeeker {}
}

function writeStressTest(tag: string, testf: (&failingWriter) -> Error) {
    // Invoke the function initially without the write limit
    // set, to capture the number of writes performed.
    let fw = &failingWriter { writeLimit: -1 }
    testf(fw)

    // Now that we know how many writes are going to happen, run the
    // function repeatedly, each time with a Write operation set to
    // fail at a new spot. The goal here is to make sure that:
    // A) an error is reported, and B) nothing crashes.
    let tot = fw.writeCount
    for i in 0..<tot {
        fw.reset(i)
        let err = testf(fw)
        if err == nil {
            log::fatalf("no error from write %d tag %s", i, tag)
        }
    }
}

function postClear() -> integer {
    return 42
}

function preClear() -> integer {
    return 42
}

// This test is designed to ensure that write errors are properly
// handled by the code that writes out coverage data. It repeatedly
// invokes the 'emit to writer' apis using a specially crafted writer
// that captures the total number of expected writes, then replays the
// execution N times with a manufactured write error at the
// appropriate spot.
function emitToFailingWriter() {
    log::set_prefix("emitToFailingWriter: ")

    writeStressTest("emit-meta", function(f: &failingWriter) -> Error {
        return coverage::write_meta(f)
    })
    writeStressTest("emit-counter", function(f: &failingWriter) -> Error {
        return coverage::write_counters(f)
    })
}

function emitWithCounterClear() {
    log::set_prefix("emitWitCounterClear: ")
    preClear()
    {
        let err = coverage::clear_counters()
        if err != nil {
            log::fatalf("clear failed: %v", err)
        }
    }
    postClear()
    {
        let err = coverage::write_meta_dir(*outdirflag)
        if err != nil {
            log::fatalf("error: WriteMetaDir returns %v", err)
        }
    }
    {
        let err = coverage::write_counters_dir(*outdirflag)
        if err != nil {
            log::fatalf("error: WriteCountersDir returns %v", err)
        }
    }
}

function final() -> integer {
    fmt::println("I run last.")
    return 43
}

export function main() {
    log::set_flags(0)
    flag::parse()
    if *testpointflag == "" {
        log::fatalf("error: no testpoint (use -tp flag)")
    }
    if *outdirflag == "" {
        log::fatalf("error: no output dir specified (use -o flag)")
    }
    when *testpointflag is {
        "emitToDir" => {
            emitToDir()
        }
        "emitToWriter" => {
            emitToWriter()
        }
        "emitToNonexistentDir" => {
            emitToNonexistentDir()
        }
        "emitToUnwritableDir" => {
            emitToUnwritableDir()
        }
        "emitToNilWriter" => {
            emitToNilWriter()
        }
        "emitToFailingWriter" => {
            emitToFailingWriter()
        }
        "emitWithCounterClear" => {
            emitWithCounterClear()
        }
        _ => {
            log::fatalf("error: unknown testpoint %q", *testpointflag)
        }
    }
    final()
}

