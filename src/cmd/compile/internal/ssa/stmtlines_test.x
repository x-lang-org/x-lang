// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/stmtlines_test.go
module ssa_test

import cmd.internal.dwarf as cmddwarf
import cmd.internal.quoted
import cmp
import debug.dwarf
import debug.elf
import debug.macho
import debug.pe
import fmt
import internal.platform
import internal.testenv
import internal.xcoff
import io
import os
import runtime
import slices
import strings
import testing
import unsafe as _

function open(path: string) -> (&dwarf::Data, Error) {
    {
        let (mutable fh, err) = elf::open(path)
        if err == nil {
            return fh.dwarf()
        }
    }
    {
        let (mutable fh, err) = pe::open(path)
        if err == nil {
            return fh.dwarf()
        }
    }
    {
        let (mutable fh, err) = macho::open(path)
        if err == nil {
            return fh.dwarf()
        }
    }
    {
        let (mutable fh, err) = xcoff::open(path)
        if err == nil {
            return fh.dwarf()
        }
    }
    return (nil, fmt::errorf("unrecognized executable format"))
}

function must(err: Error) {
    if err != nil {
        panic(err)
    }
}

export struct Line {
    export file: string,
    export line: integer,
}

//go:linkname test_stmt_lines cmd/compile/internal/ssa.TestStmtLines
export function test_stmt_lines(mutable t: &testing::T) {
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
    if runtime::GOOS == "aix" {
        let mutable extld = os::getenv("CC")
        if extld == "" {
            extld = "gcc"
        }
        let (extld_args, mutable err) = quoted::split(extld)
        if err != nil {
            t.fatal(err)
        }
        let mutable enabled: boolean = false
        (enabled, err) = cmddwarf::is_dwarf_enabled_on_aix_ld(extld_args)
        if err != nil {
            t.fatal(err)
        }
        if not enabled {
            t.skip("skipping on aix: no DWARF with ld version < 7.2.2 ")
        }
    }
    let dir = t.temp_dir()
    let (out, mutable err) = testenv::command(t, testenv::go_tool_path(t), "build", "-ldflags=-w=0", "-o", dir + "/test.exe", "cmd/go").combined_output()
    if err != nil {
        t.fatalf("go build: %v\n%s", err, out)
    }
    let mutable lines = ({Line: boolean})::new()
    let mutable dw: &dwarf::Data = nil
    (dw, err) = open(dir + "/test.exe")
    must(err)
    let mutable rdr = dw.reader()
    rdr.seek(0)
    loop {
        let (mutable e, mutable err) = rdr.next()
        must(err)
        if e == nil {
            break
        }
        if e.tag != dwarf::TAG_COMPILE_UNIT {
            continue
        }
        let (pkgname, _) = try_as<string>(e.val(dwarf::ATTR_NAME))
        if pkgname == "runtime" {
            continue
        }
        if pkgname == "crypto/internal/fips140/nistec/fiat" or pkgname == "crypto/internal/fips140/nistec" {
            continue
        }
        if e.val(dwarf::ATTR_STMT_LIST) == nil {
            continue
        }
        let mutable lrdr: &dwarf::LineReader = nil
        (lrdr, err) = dw.line_reader(e)
        must(err)
        let mutable le = dwarf::LineEntry {}
        loop {
            let err = lrdr.next(&le)
            if err == io::eof {
                break
            }
            must(err)
            if le.end_sequence {
                continue
            }
            let fl = Line { file: le.file.name, line: le.line }
            lines[fl] = lines[fl] or le.is_stmt
        }
    }
    let mutable non_stmt_lines: [Line] = []
    for (line, isstmt) in lines {
        if not isstmt {
            non_stmt_lines = non_stmt_lines.appending(line)
        }
    }
    let mutable m: float = 0.0
    when runtime::GOARCH is {
        "amd64" => {
            m = 0.015
        }
        "riscv64" => {
            m = 0.03
        }
        _ => {
            m = 0.02
        }
    }
    if non_stmt_lines.length() as float > m * (lines.length() as float) {
        t.errorf("Saw too many (%s, > %.1f%%) lines without statement marks, total=%d, nostmt=%d ('-run TestStmtLines -v' lists failing lines)\n", runtime::GOARCH, m * 100, lines.length(), non_stmt_lines.length())
    }
    t.logf("Saw %d out of %d lines without statement marks", non_stmt_lines.length(), lines.length())
    if testing::verbose() {
        slices::sort_func(non_stmt_lines, function(a: Line, b: Line) -> integer {
            if a.file != b.file {
                return strings::compare(a.file, b.file)
            }
            return cmp::compare(a.line, b.line)
        })
        for l in non_stmt_lines {
            t.logf("%s:%d has no DWARF is_stmt mark\n", l.file, l.line)
        }
    }
    t.logf("total=%d, nostmt=%d\n", lines.length(), non_stmt_lines.length())
}
