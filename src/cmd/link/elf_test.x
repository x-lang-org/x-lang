// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/cmd/link/elf_test.go
module main

import cmd.internal.buildid
import cmd.internal.hash
import cmd.link.internal.ld
import debug.elf
import encoding.binary
import fmt
import internal.platform
import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import strings
import sync
import testing
import text.template
import unsafe

function get_cc_and_ccflags(mutable t: &testing::T, env: [string]) -> (string, [string]) {
    let go_tool = testenv::go_tool_path(t)
    let mutable cmd = testenv::command(t, go_tool, "env", "CC")
    cmd.env = env
    let (ccb, mutable err) = cmd.output()
    if err != nil {
        t.common.fatal(err)
    }
    let cc = strings::trim_space(ccb as string)
    cmd = testenv::command(t, go_tool, "env", "GOGCCFLAGS")
    cmd.env = env
    let mutable cflagsb: [byte] = nil
    (cflagsb, err) = cmd.output()
    if err != nil {
        t.common.fatal(err)
    }
    let cflags = strings::fields(cflagsb as string)
    return (cc, cflags)
}

let asm_source = "\n\t.section .text1,\"ax\"\ns1:\n\t.byte 0\n\t.section .text2,\"ax\"\ns2:\n\t.byte 0\n"

let go_source = "\npackage main\nfunc main() {}\n"

let go_source_with_data = "\npackage main\nvar globalVar = 42\nfunc main() { println(&globalVar) }\n"

// The linker used to crash if an ELF input file had multiple text sections
// with the same name.
export function test_sections_with_same_name(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let (objcopy, err) = exec::look_path("objcopy")
    if err != nil {
        t.common.skipf("can't find objcopy: %v", err)
    }
    let dir = t.common.temp_dir()
    let gopath = filepath::join(dir, "GOPATH")
    let gopath_env = "GOPATH=" + gopath
    let env = os::environ().appending(gopath_env)
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module elf_test\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let asm_file = filepath::join(dir, "x.s")
    {
        let err = os::write_file(asm_file, asm_source as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (cc, cflags) = get_cc_and_ccflags(t, env)
    let asm_obj = filepath::join(dir, "x.o")
    t.common.logf("%s %v -c -o %s %s", cc, cflags, asm_obj, asm_file)
    {
        let (out, err) = testenv::command(t, cc, cflags.appending_all(["-c", "-o", asm_obj, asm_file])...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    let asm2_obj = filepath::join(dir, "x2.syso")
    t.common.logf("%s --rename-section .text2=.text1 %s %s", objcopy, asm_obj, asm2_obj)
    {
        let (out, err) = testenv::command(t, objcopy, "--rename-section", ".text2=.text1", asm_obj, asm2_obj).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    for s in [asm_file, asm_obj] {
        {
            let err = os::remove(s)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let go_file = filepath::join(dir, "main.go")
    {
        let err = os::write_file(go_file, go_source as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = go_cmd(t, "build")
    cmd.dir = dir
    cmd.env = cmd.env.appending(gopath_env)
    t.common.logf("%s build", testenv::go_tool_path(t))
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
}

let c_sources35779 = ["\nstatic int blah() { return 42; }\nint Cfunc1() { return blah(); }\n", "\nstatic int blah() { return 42; }\nint Cfunc2() { return blah(); }\n"]

// test_minus_r_syms_with_same_name tests a corner case in the new
// loader. Prior to the fix this failed with the error 'loadelf:
// $WORK/b001/_pkg_.a(ldr.syso): duplicate symbol reference: blah in
// both main(.text) and main(.text)'. See issue #35779.
export function test_minus_r_syms_with_same_name(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let dir = t.common.temp_dir()
    let gopath = filepath::join(dir, "GOPATH")
    let gopath_env = "GOPATH=" + gopath
    let env = os::environ().appending(gopath_env)
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module elf_test\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (cc, cflags) = get_cc_and_ccflags(t, env)
    let mutable objs = []
    let mutable csrcs = []
    for (i, content) in c_sources35779 {
        let csrc_file = filepath::join(dir, fmt::sprintf("x%d.c", i))
        csrcs = csrcs.appending(csrc_file)
        {
            let err = os::write_file(csrc_file, content as [byte], 0o444)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let obj = filepath::join(dir, fmt::sprintf("x%d.o", i))
        objs = objs.appending(obj)
        t.common.logf("%s %v -c -o %s %s", cc, cflags, obj, csrc_file)
        {
            let (out, err) = testenv::command(t, cc, cflags.appending_all(["-c", "-o", obj, csrc_file])...).combined_output()
            if err != nil {
                t.common.logf("%s", out)
                t.common.fatal(err)
            }
        }
    }
    let syso_obj = filepath::join(dir, "ldr.syso")
    t.common.logf("%s %v -nostdlib -r -o %s %v", cc, cflags, syso_obj, objs)
    {
        let (out, err) = testenv::command(t, cc, cflags.appending_all(["-nostdlib", "-r", "-o", syso_obj, objs[0], objs[1]])...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    let cruft: [[string]] = [objs, csrcs]
    for sl in cruft {
        for s in sl {
            {
                let err = os::remove(s)
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
    }
    let go_file = filepath::join(dir, "main.go")
    {
        let err = os::write_file(go_file, go_source as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    t.common.logf("%s build", testenv::go_tool_path(t))
    let mutable cmd = go_cmd(t, "build")
    cmd.dir = dir
    cmd.env = cmd.env.appending(gopath_env)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
}

export function test_gnu_build_id(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let go_file = filepath::join(tmpdir, "notes.go")
    {
        let err = os::write_file(go_file, go_source as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    // Use a specific Go buildid for testing.
    const GOBUILDID = "testbuildid"
    let h = hash::sum32(GOBUILDID as [byte])
    let gobuildid_hash = h[..<20] as string
    let mutable tests: [struct { name: string, ldflags: string, expect: string }] = [struct { name: string, ldflags: string, expect: string } { name: "default", ldflags: "", expect: gobuildid_hash }, struct { name: string, ldflags: string, expect: string } { name: "gobuildid", ldflags: "-B=gobuildid", expect: gobuildid_hash }, struct { name: string, ldflags: string, expect: string } { name: "specific", ldflags: "-B=0x0123456789abcdef", expect: "\x01\x23\x45\x67\x89\xab\xcd\xef" }, struct { name: string, ldflags: string, expect: string } { name: "none", ldflags: "-B=none", expect: "" }]
    if testenv::has_cgo() and runtime::GOOS != "solaris" and runtime::GOOS != "illumos" {
        for test in tests {
            let mutable t1 = test
            t1.name += "_external"
            t1.ldflags += " -linkmode=external"
            tests = tests.appending(t1)
        }
    }
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let exe = filepath::join(tmpdir, test.name)
            let mutable cmd = go_cmd(t, "build", "-ldflags=-buildid=" + GOBUILDID + " " + test.ldflags, "-o", exe, go_file)
            {
                let (out, err) = cmd.combined_output()
                if err != nil {
                    t.common.fatalf("%v: %v:\n%s", cmd.args, err, out)
                }
            }
            let (gnu_build_id, err) = buildid::read_elf_note(exe, ld::elf_note_buildinfo_name as string, ld::ELF_NOTE_BUILDINFO_TAG)
            if err != nil {
                t.common.fatalf("can't read GNU build ID")
            }
            if gnu_build_id as string != test.expect {
                t.common.errorf("build id mismatch: got %x, want %x", gnu_build_id, test.expect)
            }
        })
    }
}

export function test_merge_note_sections(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mutable expected = 1
    when runtime::GOOS is {
        "linux" | "dragonfly" => {
        }
        "openbsd" | "netbsd" | "freebsd" => {
            expected = 2
        }
        _ => {
            t.common.skip("We should only test on elf output.")
        }
    }
    t.parallel()
    let go_file = filepath::join(t.common.temp_dir(), "notes.go")
    {
        let err = os::write_file(go_file, go_source as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let out_file = filepath::join(t.common.temp_dir(), "notes.exe")
    let id = "0xf4e8cd51ce8bae2996dc3b74639cdeaa1f7fee5f"
    let mutable cmd = go_cmd(t, "build", "-o", out_file, "-ldflags", "-B " + id, go_file)
    cmd.dir = t.common.temp_dir()
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    let (mutable ef, err) = elf::open(out_file)
    if err != nil {
        t.common.fatalf("open elf file failed:%v", err)
    }
    defer ef.close()
    let mutable sec = ef.section(".note.gnu.build-id")
    if sec == nil {
        t.common.fatalf("can't find gnu build id")
    }
    sec = ef.section(".note.go.buildid")
    if sec == nil {
        t.common.fatalf("can't find go build id")
    }
    let mutable cnt = 0
    for ph in ef.progs {
        if ph.prog_header.type == elf::PT_NOTE {
            cnt += 1
        }
    }
    if cnt != expected {
        t.common.fatalf("want %d PT_NOTE segment, got %d", expected, cnt)
    }
}

const PIE_SOURCE_TEMPLATE = "\npackage main\n\nimport \"fmt\"\n\n// Force the creation of a lot of type descriptors that will go into\n// the .data.rel.ro section.\n{{range $index, $element := .}}var V{{$index}} interface{} = [{{$index}}]int{}\n{{end}}\n\nfunc main() {\n{{range $index, $element := .}}\tfmt.Println(V{{$index}})\n{{end}}\n}\n"

export function test_pie_size(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    if not platform::build_mode_supported(runtime::COMPILER, "pie", runtime::GOOS, runtime::GOARCH) {
        t.common.skip("-buildmode=pie not supported")
    }
    t.parallel()
    let mutable tmpl = template::must(template::new("pie").parse(PIE_SOURCE_TEMPLATE))
    let write_go = function(mutable t: &testing::T, dir: string) {
        let (mutable f, err) = os::create(filepath::join(dir, "pie.go"))
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = tmpl.execute(f, ([byte])::with_length(100))
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = f.close()
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let mutable linkmodes: [string] = nil
    if platform::internal_link_pie_supported(runtime::GOOS, runtime::GOARCH) {
        linkmodes = linkmodes.appending("internal")
    }
    linkmodes = linkmodes.appending("external")
    for linkmode in linkmodes {
        t.run(fmt::sprintf("TestPieSize-%v", linkmode), function(mutable t: &testing::T) {
            t.parallel()
            let dir = t.common.temp_dir()
            write_go(t, dir)
            let mutable binexe = filepath::join(dir, "exe")
            let mutable binpie = filepath::join(dir, "pie")
            binexe += linkmode
            binpie += linkmode
            let build = function(bin: string, mode: string) -> Error {
                let mutable cmd = go_cmd(t, "build", "-o", bin, "-buildmode=" + mode, "-ldflags=-linkmode=" + linkmode)
                cmd.args = cmd.args.appending("pie.go")
                cmd.dir = dir
                t.common.logf("%v", cmd.args)
                let (out, err) = cmd.combined_output()
                if out.length() > 0 {
                    t.common.logf("%s", out)
                }
                if err != nil {
                    t.common.log(err)
                }
                return err
            }
            let mutable errexe: Error = nil
            let mutable errpie: Error = nil
            let mutable wg = sync::WaitGroup {}
            wg.add(2)
            concurrently { function() {
                defer wg.done()
                errexe = build(binexe, "exe")
            }() }
            concurrently { function() {
                defer wg.done()
                errpie = build(binpie, "pie")
            }() }
            wg.wait()
            if errexe != nil or errpie != nil {
                if runtime::GOOS == "android" and runtime::GOARCH == "arm64" {
                    testenv::skip_flaky(t, 58806)
                }
                t.common.fatal("link failed")
            }
            let mutable sizeexe: uint64 = 0
            let mutable sizepie: uint64 = 0
            {
                let (fi, err) = os::stat(binexe)
                if err != nil {
                    t.common.fatal(err)
                } else {
                    sizeexe = fi.size() as uint64
                }
            }
            {
                let (fi, err) = os::stat(binpie)
                if err != nil {
                    t.common.fatal(err)
                } else {
                    sizepie = fi.size() as uint64
                }
            }
            let (mutable elfexe, mutable err) = elf::open(binexe)
            if err != nil {
                t.common.fatal(err)
            }
            defer elfexe.close()
            let mutable elfpie: &elf::File = nil
            (elfpie, err) = elf::open(binpie)
            if err != nil {
                t.common.fatal(err)
            }
            defer elfpie.close()
            let textsize = function(ef: &elf::File, name: string) -> uint64 {
                for s in ef.sections {
                    if s.section_header.name == ".text" {
                        return s.section_header.size
                    }
                }
                t.common.fatalf("%s: no .text section", name)
                return 0
            }
            let textexe = textsize(elfexe, binexe)
            let textpie = textsize(elfpie, binpie)
            let dynsize = function(ef: &elf::File) -> uint64 {
                let mutable ret: uint64 = 0
                for s in ef.sections {
                    if s.section_header.flags & elf::SHF_ALLOC == 0 {
                        continue
                    }
                    when s.section_header.type is {
                        elf::SHT_DYNSYM | elf::SHT_STRTAB | elf::SHT_REL | elf::SHT_RELA | elf::SHT_HASH | elf::SHT_GNU_HASH | elf::SHT_GNU_VERDEF | elf::SHT_GNU_VERNEED | elf::SHT_GNU_VERSYM => {
                            ret += s.section_header.size
                        }
                    }
                    if s.section_header.flags & elf::SHF_WRITE != 0 and (strings::contains(s.section_header.name, ".got") or strings::contains(s.section_header.name, ".plt")) {
                        ret += s.section_header.size
                    }
                }
                return ret
            }
            let dynexe = dynsize(elfexe)
            let dynpie = dynsize(elfpie)
            let extrasize = function(ef: &elf::File) -> uint64 {
                let mutable ret: uint64 = 0
                for s in ef.sections {
                    if s.section_header.flags & elf::SHF_ALLOC == 0 {
                        ret += s.section_header.size
                    }
                }
                let mutable prev: &elf::Prog = nil
                for seg in ef.progs {
                    if seg.prog_header.type != elf::PT_LOAD {
                        continue
                    }
                    if prev != nil {
                        ret += seg.prog_header.off - prev.prog_header.off - prev.prog_header.filesz
                    }
                    prev = seg
                }
                return ret
            }
            let extraexe = extrasize(elfexe)
            let extrapie = extrasize(elfpie)
            if sizepie < sizeexe or sizepie - extrapie < sizeexe - extraexe {
                return
            }
            let diff_real = sizepie - extrapie - (sizeexe - extraexe)
            let diff_expected = textpie + dynpie - (textexe + dynexe)
            t.common.logf("real size difference %#x, expected %#x", diff_real, diff_expected)
            if diff_real > diff_expected + diff_expected / 10 {
                t.common.errorf("PIE unexpectedly large: got difference of %d (%d - %d), expected difference %d", diff_real, sizepie, sizeexe, diff_expected)
            }
        })
    }
}

export function test_issue51939(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let td = t.common.temp_dir()
    let go_file = filepath::join(td, "issue51939.go")
    {
        let err = os::write_file(go_file, go_source as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let out_file = filepath::join(td, "issue51939.exe")
    let mutable cmd = go_cmd(t, "build", "-o", out_file, go_file)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    let (ef, err) = elf::open(out_file)
    if err != nil {
        t.common.fatal(err)
    }
    for s in ef.sections {
        if s.section_header.flags & elf::SHF_ALLOC == 0 and s.section_header.addr != 0 {
            t.common.errorf("section %s should not allocated with addr %x", s.section_header.name, s.section_header.addr)
        }
    }
}

export function test_flag_r(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, go_source as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable cmd = go_cmd(t, "build", "-ldflags=-R=0x100000", "-o", exe, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("build failed: %v, output:\n%s", err, out)
        }
    }
    cmd = testenv::command(t, exe)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("executable failed to run: %v\n%s", err, out)
        }
    }
}

export function test_flag_d(mutable t: &testing::T) {
    t.parallel()
    test_flag_d_inner(t, "0x10000000", "", 0x10000000)
}

export function test_flag_d_unaligned(mutable t: &testing::T) {
    t.parallel()
    test_flag_d_error(t, "0x10000123", "", "invalid -D value 0x10000123")
}

export function test_flag_d_with_r(mutable t: &testing::T) {
    t.parallel()
    test_flag_d_error(t, "0x30001234", "8192", "invalid -D value 0x30001234")
}

function test_flag_d_inner(mutable t: &testing::T, data_addr: string, round_quantum: string, expected_addr: uint64) {
    testenv::must_have_go_build(t)
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, go_source_with_data as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable ldflags = "-D=" + data_addr
    if round_quantum != "" {
        ldflags += " -R=" + round_quantum
    }
    let mutable cmd = go_cmd(t, "build", "-ldflags=" + ldflags, "-o", exe, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("build failed: %v, output:\n%s", err, out)
        }
    }
    cmd = testenv::command(t, exe)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("executable failed to run: %v\n%s", err, out)
        }
    }
    let (mutable ef, err) = elf::open(exe)
    if err != nil {
        t.common.fatalf("open elf file failed: %v", err)
    }
    defer ef.close()
    let mutable first_data_section: &elf::Section = nil
    for sec in ef.sections {
        if sec.section_header.type == elf::SHT_PROGBITS or sec.section_header.type == elf::SHT_NOBITS {
            let is_write = sec.section_header.flags & elf::SHF_WRITE != 0
            let is_exec = sec.section_header.flags & elf::SHF_EXECINSTR != 0
            let is_alloc = sec.section_header.flags & elf::SHF_ALLOC != 0
            let is_tls = sec.section_header.flags & elf::SHF_TLS != 0
            if is_write and not is_exec and is_alloc and not is_tls {
                if first_data_section == nil or sec.section_header.addr < first_data_section.section_header.addr {
                    first_data_section = sec
                }
            }
        }
    }
    if first_data_section == nil {
        t.common.fatalf("can't find any writable data sections")
    }
    if first_data_section.section_header.addr != expected_addr {
        t.common.errorf("data section starts at 0x%x for section %s, expected 0x%x", first_data_section.section_header.addr, first_data_section.section_header.name, expected_addr)
    }
}

function test_flag_d_error(mutable t: &testing::T, data_addr: string, round_quantum: string, expected_error: string) {
    testenv::must_have_go_build(t)
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, go_source_with_data as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable ldflags = "-D=" + data_addr
    if round_quantum != "" {
        ldflags += " -R=" + round_quantum
    }
    let mutable cmd = go_cmd(t, "build", "-ldflags=" + ldflags, "-o", exe, src)
    let (out, err) = cmd.combined_output()
    if err == nil {
        t.common.fatalf("expected build to fail with unaligned data address, but it succeeded")
    }
    if not strings::contains(out as string, expected_error) {
        t.common.errorf("expected error message to contain %q, got:\n%s", expected_error, out)
    }
}

export function test_elf_headers_sorted(mutable t: &testing::T) {
    for buildmode in ["exe", "pie"] {
        t.run(buildmode, function(t: &testing::T) {
            test_elf_headers_sorted_inner(t, buildmode)
        })
    }
}

function test_elf_headers_sorted_inner(mutable t: &testing::T, buildmode: string) {
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    if buildmode == "pie" {
        testenv::must_internal_link_pie(t)
    }
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, go_source_with_data as [byte], 0o444)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable cmd = go_cmd(t, "build", "-buildmode=" + buildmode, "-ldflags=-linkmode=internal", "-o", exe, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("build failed: %v, output:\n%s", err, out)
        }
    }
    let (mutable f, mutable err) = os::open(exe)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let ident: [byte; 16] = ([byte; 16])::zero()
    {
        let (_, err) = f.read(ident[..])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable bo: binary::ByteOrder = nil
    when ident[elf::EI_DATA] as elf::Data is {
        elf::ELFDATA2_LSB => {
            bo = binary::little_endian
        }
        elf::ELFDATA2_MSB => {
            bo = binary::big_endian
        }
        _ => {
            t.common.fatalf("unrecognized data encoding %d", ident[elf::EI_DATA])
        }
    }
    let mutable shoff: int64 = 0
    let mutable shsize: integer = 0
    when ident[elf::EI_CLASS] as elf::Class is {
        elf::ELFCLASS32 => {
            let hdr = elf::Header32 {}
            let data = ([byte])::with_length(unsafe::sizeof(hdr))
            {
                let (_, err) = f.read_at(data, 0)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            shoff = bo.uint32(data[unsafe::offsetof(hdr.shoff)..]) as int64
            shsize = unsafe::sizeof(elf::Section32 {}) as integer
        }
        elf::ELFCLASS64 => {
            let hdr = elf::Header64 {}
            let data = ([byte])::with_length(unsafe::sizeof(hdr))
            {
                let (_, err) = f.read_at(data, 0)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            shoff = bo.uint64(data[unsafe::offsetof(hdr.shoff)..]) as int64
            shsize = unsafe::sizeof(elf::Section64 {}) as integer
        }
        _ => {
            t.common.fatalf("unrecognized class %d", ident[elf::EI_CLASS])
        }
    }
    if shoff > 0 {
        let data = ([byte])::with_length(shsize)
        {
            let (_, err) = f.read_at(data, shoff)
            if err != nil {
                t.common.fatal(err)
            }
        }
        for (i, c) in data {
            if c != 0 {
                t.common.errorf("section header 0 byte %d is %d, should be zero", i, c)
            }
        }
    }
    let mutable ef: &elf::File = nil
    (ef, err) = elf::new_file(f)
    if err != nil {
        t.common.fatal(err)
    }
    defer ef.close()
    let mutable i = 1
    let mutable last_addr = 0 as uint64
    while i < ef.sections.length() {
        let sec = ef.sections[i]
        if sec.section_header.flags & elf::SHF_ALLOC == 0 {
            break
        }
        if sec.section_header.addr < last_addr {
            t.common.errorf("section %d %q address %#x less than previous address %#x", i, sec.section_header.name, sec.section_header.addr, last_addr)
        }
        last_addr = sec.section_header.addr
        i += 1
    }
    let first_unalc = i
    while i < ef.sections.length() {
        let sec = ef.sections[i]
        if sec.section_header.flags & elf::SHF_ALLOC != 0 {
            t.common.errorf("allocated section %d %q follows first unallocated section %d %q", i, sec.section_header.name, first_unalc, ef.sections[first_unalc].section_header.name)
        }
        i += 1
    }
}
