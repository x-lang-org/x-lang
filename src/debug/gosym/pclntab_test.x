// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/gosym/pclntab_test.go
module gosym

import bytes
import compress.gzip
import debug.elf
import internal.testenv
import io
import os
import os.exec
import path.filepath
import runtime
import strings
import testing

let mutable pcline_temp_dir: string = ""

let mutable pclinetest_binary: string = ""

function dotest(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOARCH != "amd64" {
        t.common.skipf("skipping on non-AMD64 system %s", runtime::GOARCH)
    }
    if runtime::GOOS != "linux" and testing::short() {
        t.common.skipf("skipping in short mode on non-Linux system %s", runtime::GOARCH)
    }
    let mutable err: Error = nil
    (pcline_temp_dir, err) = os::mkdir_temp("", "pclinetest")
    if err != nil {
        t.common.fatal(err)
    }
    pclinetest_binary = filepath::join(pcline_temp_dir, "pclinetest")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", pclinetest_binary)
    cmd.dir = "testdata"
    cmd.env = os::environ().appending("GOOS=linux")
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    {
        let err = cmd.run()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

function endtest() {
    if pcline_temp_dir != "" {
        os::remove_all(pcline_temp_dir)
        pcline_temp_dir = ""
        pclinetest_binary = ""
    }
}

// skip_if_not_elf skips the test if we are not running on an ELF system.
// These tests open and examine the test binary, and use elf.Open to do so.
function skip_if_not_elf(mutable t: &testing::T) {
    when runtime::GOOS is {
        "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" | "solaris" | "illumos" => {
        }
        _ => {
            t.common.skipf("skipping on non-ELF system %s", runtime::GOOS)
        }
    }
}

function get_table(t: &testing::T) -> &Table {
    let (mutable f, tab) = crack(os::args[0], t)
    f.close()
    return tab
}

function crack(file: string, mutable t: &testing::T) -> (&elf::File, &Table) {
    let (f, err) = elf::open(file)
    if err != nil {
        t.common.fatal(err)
    }
    return parse(file, f, t)
}

function parse(file: string, mutable f: &elf::File, mutable t: &testing::T) -> (&elf::File, &Table) {
    let mutable s = f.section(".gosymtab")
    if s == nil {
        t.common.skip("no .gosymtab section")
    }
    let (symdat, mutable err) = s.data()
    if err != nil {
        f.close()
        t.common.fatalf("reading %s gosymtab: %v", file, err)
    }
    let mutable pclndat: [byte] = nil
    (pclndat, err) = f.section(".gopclntab").data()
    if err != nil {
        f.close()
        t.common.fatalf("reading %s gopclntab: %v", file, err)
    }
    let pcln = new_line_table(pclndat, f.section(".text").section_header.addr)
    let mutable tab: &Table = nil
    (tab, err) = new_table(symdat, pcln)
    if err != nil {
        f.close()
        t.common.fatalf("parsing %s gosymtab: %v", file, err)
    }
    return (f, tab)
}

export function test_line_from_aline(mutable t: &testing::T) {
    skip_if_not_elf(t)
    let mutable tab = get_table(t)
    if tab.go12line != nil {
        t.common.skip("not relevant to Go 1.2 symbol table")
    }
    let mutable pkg = tab.lookup_func("debug/gosym.TestLineFromAline").obj
    if pkg == nil {
        t.common.fatalf("nil pkg")
    }
    let mutable lastline = ({string: integer})::new()
    let mutable final = -1
    {
        let mutable i = 0
        while i < 10000 {
            let (path, line) = pkg.line_from_aline(i)
            if path == "" {
                if final == -1 {
                    final = i - 1
                }
                i += 1
                continue
            } else if final != -1 {
                t.common.fatalf("reached end of package at absolute line %d, but absolute line %d mapped to %s:%d", final, i, path, line)
            }
            if line == 1 {
                lastline[path] = 1
                i += 1
                continue
            }
            let (ll, ok) = lastline[path]
            if not ok {
                t.common.errorf("file %s starts on line %d", path, line)
            } else if line != ll + 1 {
                t.common.fatalf("expected next line of file %s to be %d, got %d", path, ll + 1, line)
            }
            lastline[path] = line
            i += 1
        }
    }
    if final == -1 {
        t.common.errorf("never reached end of object")
    }
}

export function test_line_aline(mutable t: &testing::T) {
    skip_if_not_elf(t)
    let tab = get_table(t)
    if tab.go12line != nil {
        t.common.skip("not relevant to Go 1.2 symbol table")
    }
    for o in tab.files.values() {
        let mutable found = ({string: integer})::new()
        {
            let mutable i = 0
            while i < 1000 {
                let (path, line) = o.line_from_aline(i)
                if path == "" {
                    break
                }
                if path.length() > 4 and path[path.length() - 4..] == ".cgo" {
                    i += 1
                    continue
                }
                {
                    let (minline, ok) = found[path]
                    if path != "" and ok {
                        if minline >= line {
                            i += 1
                            continue
                        }
                    }
                }
                found[path] = line
                let (a, err) = o.aline_from_line(path, line)
                if err != nil {
                    t.common.errorf("absolute line %d in object %s maps to %s:%d, but mapping that back gives error %s", i, o.paths[0].name, path, line, err)
                } else if a != i {
                    t.common.errorf("absolute line %d in object %s maps to %s:%d, which maps back to absolute line %d\n", i, o.paths[0].name, path, line, a)
                }
                i += 1
            }
        }
    }
}

export function test_pc_line(mutable t: &testing::T) {
    dotest(t)
    defer endtest()
    let (mutable f, mutable tab) = crack(pclinetest_binary, t)
    defer f.close()
    let mutable text = f.section(".text")
    let (textdat, err) = text.data()
    if err != nil {
        t.common.fatalf("reading .text: %v", err)
    }
    let mutable sym = tab.lookup_func("main.linefrompc")
    let mutable want_line = 0
    {
        let mutable pc = sym.entry
        while pc < sym.end {
            let off = pc - text.section_header.addr
            if textdat[off] == 255 {
                break
            }
            want_line += textdat[off] as integer
            t.common.logf("off is %d %#x (max %d)", off, textdat[off], sym.end - pc)
            let (file, line, fn) = tab.pc_to_line(pc)
            if fn == nil {
                t.common.errorf("failed to get line of PC %#x", pc)
            } else if not strings::has_suffix(file, "pclinetest.s") or line != want_line or fn != sym {
                t.common.errorf("PCToLine(%#x) = %s:%d (%s), want %s:%d (%s)", pc, file, line, fn.sym.name, "pclinetest.s", want_line, sym.sym.name)
            }
            pc += 1
        }
    }
    sym = tab.lookup_func("main.pcfromline")
    let mutable lookupline = -1
    want_line = 0
    let mutable off = 0 as uint64
    {
        let mutable pc = sym.sym.value
        while pc < sym.end {
            let (file, line, fn) = tab.pc_to_line(pc)
            off = pc - text.section_header.addr
            if textdat[off] == 255 {
                break
            }
            want_line += textdat[off] as integer
            if line != want_line {
                t.common.errorf("expected line %d at PC %#x in pcfromline, got %d", want_line, pc, line)
                off = pc + 1 - text.section_header.addr
                pc += 2 + (textdat[off] as uint64)
                continue
            }
            if lookupline == -1 {
                lookupline = line
            }
            while lookupline <= line {
                let (pc2, fn2, err) = tab.line_to_pc(file, lookupline)
                if lookupline != line {
                    if err == nil {
                        t.common.errorf("expected no PC at line %d, got %#x (%s)", lookupline, pc2, fn2.sym.name)
                    }
                } else if err != nil {
                    t.common.errorf("failed to get PC of line %d: %s", lookupline, err)
                } else if pc != pc2 {
                    t.common.errorf("expected PC %#x (%s) at line %d, got PC %#x (%s)", pc, fn.sym.name, line, pc2, fn2.sym.name)
                }
                lookupline += 1
            }
            off = pc + 1 - text.section_header.addr
            pc += 2 + (textdat[off] as uint64)
        }
    }
}

export function test_sym_version(mutable t: &testing::T) {
    skip_if_not_elf(t)
    let table = get_table(t)
    if table.go12line == nil {
        t.common.skip("not relevant to Go 1.2+ symbol table")
    }
    for fn in table.funcs {
        if fn.sym.go_version == VER_UNKNOWN {
            t.common.fatalf("unexpected symbol version: %v", fn)
        }
    }
}

// read115_executable returns a hello world executable compiled by Go 1.15.
// The file was compiled in /tmp/hello.go:
// package main
// func main() {
// println("hello")
// }
function read115_executable(tb: testing::TB) -> [byte] {
    let (zipped_dat, mutable err) = os::read_file("testdata/pcln115.gz")
    if err != nil {
        tb.fatal(err)
    }
    let mutable gz_reader: &gzip::Reader = nil
    (gz_reader, err) = gzip::new_reader(bytes::new_buffer(zipped_dat))
    if err != nil {
        tb.fatal(err)
    }
    let mutable dat: [byte] = nil
    (dat, err) = io::read_all(gz_reader)
    if err != nil {
        tb.fatal(err)
    }
    return dat
}

// Test that we can parse a pclntab from 1.15.
export function test115_pcln_parsing(mutable t: &testing::T) {
    let dat = read115_executable(t)
    const TEXT_START = 0x1001000
    let pcln = new_line_table(dat, TEXT_START)
    let (mutable tab, mutable err) = new_table(nil, pcln)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable f: &Func = nil
    let mutable pc: uint64 = 0
    (pc, f, err) = tab.line_to_pc("/tmp/hello.go", 3)
    if err != nil {
        t.common.fatal(err)
    }
    if pcln.version != VER12 {
        t.common.fatal("Expected pcln to parse as an older version")
    }
    if pc != 0x105c280 {
        t.common.fatalf("expect pc = 0x105c280, got 0x%x", pc)
    }
    if f.sym.name != "main.main" {
        t.common.fatalf("expected to parse name as main.main, got %v", f.sym.name)
    }
}

let mutable sink_line_table: &LineTable = nil

let mutable sink_table: &Table = nil

export function benchmark115(mutable b: &testing::B) {
    let dat = read115_executable(b)
    const TEXT_START = 0x1001000
    b.run("NewLineTable", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                sink_line_table = new_line_table(dat, TEXT_START)
                i += 1
            }
        }
    })
    let pcln = new_line_table(dat, TEXT_START)
    b.run("NewTable", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                let mutable err: Error = nil
                (sink_table, err) = new_table(nil, pcln)
                if err != nil {
                    b.common.fatal(err)
                }
                i += 1
            }
        }
    })
    let (mutable tab, mutable err) = new_table(nil, pcln)
    if err != nil {
        b.common.fatal(err)
    }
    b.run("LineToPC", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                let mutable f: &Func = nil
                let mutable pc: uint64 = 0
                (pc, f, err) = tab.line_to_pc("/tmp/hello.go", 3)
                if err != nil {
                    b.common.fatal(err)
                }
                if pcln.version != VER12 {
                    b.common.fatalf("want version=%d, got %d", VER12, pcln.version)
                }
                if pc != 0x105c280 {
                    b.common.fatalf("want pc=0x105c280, got 0x%x", pc)
                }
                if f.sym.name != "main.main" {
                    b.common.fatalf("want name=main.main, got %q", f.sym.name)
                }
                i += 1
            }
        }
    })
    b.run("PCToLine", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                let (file, line, fn) = tab.pc_to_line(0x105c280)
                if file != "/tmp/hello.go" {
                    b.common.fatalf("want name=/tmp/hello.go, got %q", file)
                }
                if line != 3 {
                    b.common.fatalf("want line=3, got %d", line)
                }
                if fn.sym.name != "main.main" {
                    b.common.fatalf("want name=main.main, got %q", fn.sym.name)
                }
                i += 1
            }
        }
    })
}
