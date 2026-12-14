// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && (dragonfly || freebsd || linux || netbsd || openbsd || solaris)

// Translated from go1.27.5 src/cmd/link/internal/ld/elf_test.go
module ld

import debug.elf
import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import sort
import strings
import testing

export function test_dyn_sym_sh_info(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    const PROG = "\npackage main\n\nimport \"net\"\n\nfunc main() {\n\tnet.Dial(\"\", \"\")\n}\n"
    let src = filepath::join(dir, "issue33358.go")
    {
        let err = os::write_file(src, PROG as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let bin_file = filepath::join(dir, "issue33358")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", bin_file, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("%v: %v:\n%s", cmd.args, err, out)
        }
    }
    let (mutable fi, mutable err) = os::open(bin_file)
    if err != nil {
        t.common.fatalf("failed to open built file: %v", err)
    }
    defer fi.close()
    let mutable elf_file: &elf::File = nil
    (elf_file, err) = elf::new_file(fi)
    if err != nil {
        t.common.fatal(err)
    }
    let section = elf_file.section(".dynsym")
    if section == nil {
        t.common.fatal("no dynsym")
    }
    let mutable symbols: [elf::Symbol] = nil
    (symbols, err) = elf_file.dynamic_symbols()
    if err != nil {
        t.common.fatalf("failed to get dynamic symbols: %v", err)
    }
    let mutable num_local_symbols: uint32 = 0
    for (i, s) in symbols {
        if elf::st_bind(s.info) != elf::STB_LOCAL {
            num_local_symbols = (i + 1) as uint32
            break
        }
    }
    if section.section_header.info != num_local_symbols {
        t.common.fatalf("Unexpected sh info, want greater than 0, got: %d", section.section_header.info)
    }
}

export function test_no_duplicate_needed_entries(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let pair = runtime::GOOS + "-" + runtime::GOARCH
    when pair is {
        "linux-amd64" | "linux-arm64" | "freebsd-amd64" | "openbsd-amd64" => {
        }
        _ => {
            t.common.skip("no need for test on " + pair)
        }
    }
    t.parallel()
    let dir = t.common.temp_dir()
    let path = filepath::join(dir, "x")
    let argv = ["build", "-o", path, "./testdata/issue39256"]
    let (out, mutable err) = testenv::command(t, testenv::go_tool_path(t), argv...).combined_output()
    if err != nil {
        t.common.fatalf("Build failure: %s\n%s\n", err, out as string)
    }
    let mutable f: &elf::File = nil
    (f, err) = elf::open(path)
    if err != nil {
        t.common.fatalf("Failed to open ELF file: %v", err)
    }
    let mutable libs: [string] = nil
    (libs, err) = f.imported_libraries()
    if err != nil {
        t.common.fatalf("Failed to read imported libraries: %v", err)
    }
    let mutable count: integer = 0
    for lib in libs {
        if lib == "libc.so" or strings::has_prefix(lib, "libc.so.") {
            count += 1
        }
    }
    {
        let got = count
        let want = 1
        if got != want {
            t.common.errorf("Got %d entries for `libc.so`, want %d", got, want)
        }
    }
}

export function test_sh_str_tab_attributes_issue62600(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    const PROG = "\npackage main\n\nfunc main() {\n\tprintln(\"whee\")\n}\n"
    let src = filepath::join(dir, "issue62600.go")
    {
        let err = os::write_file(src, PROG as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let bin_file = filepath::join(dir, "issue62600")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", bin_file, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("%v: %v:\n%s", cmd.args, err, out)
        }
    }
    let (mutable fi, mutable err) = os::open(bin_file)
    if err != nil {
        t.common.fatalf("failed to open built file: %v", err)
    }
    defer fi.close()
    let mutable elf_file: &elf::File = nil
    (elf_file, err) = elf::new_file(fi)
    if err != nil {
        t.common.fatal(err)
    }
    let section = elf_file.section(".shstrtab")
    if section == nil {
        t.common.fatal("no .shstrtab")
    }
    if section.section_header.addr != 0 {
        t.common.fatalf("expected Addr == 0 for .shstrtab got %x", section.section_header.addr)
    }
    if section.section_header.size == 0 {
        t.common.fatal("expected nonzero Size for .shstrtab got 0")
    }
    if section.section_header.flags & elf::SHF_ALLOC != 0 {
        t.common.fatal("expected zero alloc flag got nonzero for .shstrtab")
    }
    for (idx, p) in elf_file.progs {
        if section.section_header.offset >= p.prog_header.off and section.section_header.offset < p.prog_header.off + p.prog_header.filesz {
            t.common.fatalf("badly formed .shstrtab, is contained in segment %d", idx)
        }
    }
}

export function test_elf_bind_now(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    const PROG = "package main; func main() {}"
    // with default buildmode code compiles in a statically linked binary, hence CGO
    const PROG_C = "package main; import \"C\"; func main() {}"
    let tests: [struct { name: string, args: [string], prog: string, want_secs_ro: [string], want_secs_ro_if_present: [string], must_have_build_mode_pie: boolean, must_have_cgo: boolean, must_internal_link: boolean, want_df_bind_now: boolean, want_df1_now: boolean, want_df1_pie: boolean }] = [struct { name: string, args: [string], prog: string, want_secs_ro: [string], want_secs_ro_if_present: [string], must_have_build_mode_pie: boolean, must_have_cgo: boolean, must_internal_link: boolean, want_df_bind_now: boolean, want_df1_now: boolean, want_df1_pie: boolean } { name: "default", prog: PROG }, struct { name: string, args: [string], prog: string, want_secs_ro: [string], want_secs_ro_if_present: [string], must_have_build_mode_pie: boolean, must_have_cgo: boolean, must_internal_link: boolean, want_df_bind_now: boolean, want_df1_now: boolean, want_df1_pie: boolean } {
        name: "pie-linkmode-internal",
        args: ["-buildmode=pie", "-ldflags", "-linkmode=internal"],
        prog: PROG,
        must_have_build_mode_pie: true,
        must_internal_link: true,
        want_df1_pie: true,
        want_secs_ro: [".dynamic"],
        want_secs_ro_if_present: [".got"],
    }, struct { name: string, args: [string], prog: string, want_secs_ro: [string], want_secs_ro_if_present: [string], must_have_build_mode_pie: boolean, must_have_cgo: boolean, must_internal_link: boolean, want_df_bind_now: boolean, want_df1_now: boolean, want_df1_pie: boolean } {
        name: "bindnow-linkmode-internal",
        args: ["-ldflags", "-bindnow -linkmode=internal"],
        prog: PROG_C,
        must_have_cgo: true,
        must_internal_link: true,
        want_df_bind_now: true,
        want_df1_now: true,
    }, struct { name: string, args: [string], prog: string, want_secs_ro: [string], want_secs_ro_if_present: [string], must_have_build_mode_pie: boolean, must_have_cgo: boolean, must_internal_link: boolean, want_df_bind_now: boolean, want_df1_now: boolean, want_df1_pie: boolean } {
        name: "bindnow-pie-linkmode-internal",
        args: ["-buildmode=pie", "-ldflags", "-bindnow -linkmode=internal"],
        prog: PROG,
        must_have_build_mode_pie: true,
        must_internal_link: true,
        want_df_bind_now: true,
        want_df1_now: true,
        want_df1_pie: true,
        want_secs_ro: [".dynamic"],
        want_secs_ro_if_present: [".got", ".got.plt"],
    }, struct { name: string, args: [string], prog: string, want_secs_ro: [string], want_secs_ro_if_present: [string], must_have_build_mode_pie: boolean, must_have_cgo: boolean, must_internal_link: boolean, want_df_bind_now: boolean, want_df1_now: boolean, want_df1_pie: boolean } {
        name: "bindnow-pie-linkmode-external",
        args: ["-buildmode=pie", "-ldflags", "-bindnow -linkmode=external"],
        prog: PROG,
        must_have_build_mode_pie: true,
        must_have_cgo: true,
        want_df_bind_now: true,
        want_df1_now: true,
        want_df1_pie: true,
        want_secs_ro: [".dynamic"],
    }]
    let got_dyn_flag = function(flags: [uint64], dyn_flag: uint64) -> boolean {
        for flag in flags {
            {
                let got_flag = dyn_flag & flag != 0
                if got_flag {
                    return true
                }
            }
        }
        return false
    }
    let seg_contains_sec = function(p: &elf::Prog, s: &elf::Section) -> boolean {
        return s.section_header.addr >= p.prog_header.vaddr and s.section_header.addr + s.section_header.file_size <= p.prog_header.vaddr + p.prog_header.filesz
    }
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            if test.must_internal_link {
                testenv::must_internal_link(t, testenv::SpecialBuildTypes { cgo: test.must_have_cgo })
            }
            if test.must_have_cgo {
                testenv::must_have_cgo(t)
            }
            if test.must_have_build_mode_pie {
                testenv::must_have_build_mode(t, "pie")
            }
            if test.must_have_build_mode_pie and test.must_internal_link {
                testenv::must_internal_link_pie(t)
            }
            let dir = t.common.temp_dir()
            let src = filepath::join(dir, fmt::sprintf("elf_%s.go", test.name))
            let bin_file = filepath::join(dir, test.name)
            {
                let err = os::write_file(src, test.prog as [byte], 0o666)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let cmd_args = ["build", "-o", bin_file].extend(test.args.appending(src))
            let mutable cmd = testenv::command(t, testenv::go_tool_path(t), cmd_args...)
            {
                let (out, err) = cmd.combined_output()
                if err != nil {
                    t.common.fatalf("failed to build %v: %v:\n%s", cmd.args, err, out)
                }
            }
            let (mutable fi, mutable err) = os::open(bin_file)
            if err != nil {
                t.common.fatalf("failed to open built file: %v", err)
            }
            defer fi.close()
            let mutable elf_file: &elf::File = nil
            (elf_file, err) = elf::new_file(fi)
            if err != nil {
                t.common.fatal(err)
            }
            defer elf_file.close()
            let mutable flags: [uint64] = nil
            (flags, err) = elf_file.dyn_value(elf::DT_FLAGS)
            if err != nil {
                t.common.fatalf("failed to get DT_FLAGS: %v", err)
            }
            let mutable flags1: [uint64] = nil
            (flags1, err) = elf_file.dyn_value(elf::DT_FLAGS_1)
            if err != nil {
                t.common.fatalf("failed to get DT_FLAGS_1: %v", err)
            }
            let got_df_bind_now = got_dyn_flag(flags, elf::DF_BIND_NOW as uint64)
            let got_df1_now = got_dyn_flag(flags1, elf::DF_1_NOW as uint64)
            let mutable bind_now_flags_match = got_df_bind_now == test.want_df_bind_now and got_df1_now == test.want_df1_now
            if not test.must_internal_link {
                bind_now_flags_match = got_df_bind_now == test.want_df_bind_now or got_df1_now == test.want_df1_now
            }
            if not bind_now_flags_match {
                t.common.fatalf("Dynamic flags mismatch:\n" + "DT_FLAGS BIND_NOW	got: %v,	want: %v\n" + "DT_FLAGS_1 DF_1_NOW	got: %v,	want: %v", got_df_bind_now, test.want_df_bind_now, got_df1_now, test.want_df1_now)
            }
            {
                let got_df1_pie = got_dyn_flag(flags1, elf::DF_1_PIE as uint64)
                if got_df1_pie != test.want_df1_pie {
                    t.common.fatalf("DT_FLAGS_1 DF_1_PIE got: %v, want: %v", got_df1_pie, test.want_df1_pie)
                }
            }
            let wsrolists: [[string]] = [test.want_secs_ro, test.want_secs_ro_if_present]
            for (k, wsrolist) in wsrolists {
                for wsroname in wsrolist {
                    let mutable wsro: &elf::Section = nil
                    for s in elf_file.sections {
                        if s.section_header.name == wsroname {
                            wsro = s
                            break
                        }
                    }
                    if wsro == nil {
                        if k == 0 {
                            t.common.fatalf("test %s: can't locate %q section", test.name, wsroname)
                        }
                        continue
                    }
                    let mutable found_ro = false
                    let mutable found_segs = []
                    for p in elf_file.progs {
                        if seg_contains_sec(p, wsro) {
                            found_segs = found_segs.appending(p)
                            if p.prog_header.flags == elf::PF_R {
                                found_ro = true
                            }
                        }
                    }
                    if not found_ro {
                        t.common.logf("test %s: %q section not in readonly segment", wsro.section_header.name, test.name)
                        t.common.logf("section %s location: st=0x%x en=0x%x\n", wsro.section_header.name, wsro.section_header.addr, wsro.section_header.addr + wsro.section_header.file_size)
                        t.common.logf("sec %s found in these segments: ", wsro.section_header.name)
                        for p in found_segs {
                            t.common.logf(" %q", p.prog_header.type)
                        }
                        t.common.logf("\nall segments: \n")
                        for (k, p) in elf_file.progs {
                            t.common.logf("%d t=%s fl=%s st=0x%x en=0x%x\n", k, p.prog_header.type, p.prog_header.flags, p.prog_header.vaddr, p.prog_header.vaddr + p.prog_header.filesz)
                        }
                        t.common.fatalf("test %s failed", test.name)
                    }
                }
            }
        })
    }
}

// This program is intended to be just big/complicated enough that
// we wind up with a decent-sized .data.rel.ro.go.type section.
const IFACECALLS_PROG = "\npackage main\n\nimport \"reflect\"\n\ntype A string\ntype B int\ntype C float64\n\ntype describer interface{ What() string }\ntype timer interface{ When() int }\ntype rationale interface{ Why() error }\n\nfunc (a *A) What() string { return \"string\" }\nfunc (b *B) What() string { return \"int\" }\nfunc (b *B) When() int    { return int(*b) }\nfunc (b *B) Why() error   { return nil }\nfunc (c *C) What() string { return \"float64\" }\n\nfunc i_am_dead(c C) {\n\tvar d describer = &c\n\tprintln(d.What())\n}\n\nfunc example(a A, b B) describer {\n\tif b == 1 {\n\t\treturn &a\n\t}\n\treturn &b\n}\n\nfunc ouch(a any, what string) string {\n\tcv := reflect.ValueOf(a).MethodByName(what).Call(nil)\n\treturn cv[0].String()\n}\n\nfunc main() {\n\tprintln(example(\"\", 1).What())\n\tprintln(ouch(example(\"\", 1), \"What\"))\n}\n\n"

export function test_relro_section_overlap_issue67261(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_have_build_mode(t, "pie")
    testenv::must_internal_link_pie(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "e.go")
    let bin_file = filepath::join(dir, "e.exe")
    {
        let err = os::write_file(src, IFACECALLS_PROG as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let cmd_args = ["build", "-o", bin_file, "-buildmode=pie", "-ldflags=linkmode=internal", src]
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), cmd_args...)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("failed to build %v: %v:\n%s", cmd.args, err, out)
        }
    }
    let (mutable fi, mutable err) = os::open(bin_file)
    if err != nil {
        t.common.fatalf("failed to open built file: %v", err)
    }
    defer fi.close()
    let mutable elf_file: &elf::File = nil
    (elf_file, err) = elf::new_file(fi)
    if err != nil {
        t.common.fatal(err)
    }
    defer elf_file.close()
    let mutable secs = []
    for s in elf_file.sections {
        if s.section_header.type != elf::SHT_PROGBITS and s.section_header.type != elf::SHT_DYNAMIC {
            continue
        }
        if s.section_header.addr == 0 or s.section_header.size == 0 {
            continue
        }
        secs = secs.appending(s)
    }
    let sec_overlaps = function(s1: &elf::Section, s2: &elf::Section) -> boolean {
        let st1 = s1.section_header.addr
        let st2 = s2.section_header.addr
        let en1 = s1.section_header.addr + s1.section_header.size
        let en2 = s2.section_header.addr + s2.section_header.size
        return max(st1, st2) < min(en1, en2)
    }
    sort::slice_stable(secs, function(i: integer, j: integer) -> boolean {
        return secs[i].section_header.addr < secs[j].section_header.addr
    })
    let mutable found_overlap = false
    {
        let mutable i = 0
        while i < secs.length() - 1 {
            {
                let mutable j = i + 1
                while j < secs.length() {
                    let s = secs[i]
                    let sn = secs[j]
                    if sec_overlaps(s, sn) {
                        t.common.errorf("unexpected: section %d:%q (addr=%x size=%x) overlaps section %d:%q (addr=%x size=%x)", i, s.section_header.name, s.section_header.addr, s.section_header.size, i + 1, sn.section_header.name, sn.section_header.addr, sn.section_header.size)
                        found_overlap = true
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    if found_overlap {
        t.common.logf("** section list follows\n")
        for i in 0..<secs.length() {
            let s = secs[i]
            fmt::printf(" | %2d: ad=0x%08x en=0x%08x sz=0x%08x t=%s %q\n", i, s.section_header.addr, s.section_header.addr + s.section_header.size, s.section_header.size, s.section_header.type, s.section_header.name)
        }
    }
    testenv::must_have_cgo(t)
    let mutable strip_execs = []
    let mutable ecmd = testenv::command(t, testenv::go_tool_path(t), "env", "CC")
    {
        let (out, err) = ecmd.combined_output()
        if err != nil {
            t.common.fatalf("go env CC failed: %v:\n%s", err, out)
        } else {
            let ccprog = strings::trim_space(out as string)
            let tries = ["strip", "llvm-strip"]
            for try in tries {
                let mutable cmd = testenv::command(t, ccprog, "-print-prog-name=" + try)
                {
                    let (out, err) = cmd.combined_output()
                    if err != nil {
                        t.common.fatalf("print-prog-name failed: %+v %v:\n%s", cmd.args, err, out)
                    } else {
                        let sprog = strings::trim_space(out as string)
                        strip_execs = strip_execs.appending(sprog)
                    }
                }
            }
        }
    }
    for (k, sprog) in strip_execs {
        {
            let (_, err) = os::stat(sprog)
            if err != nil {
                let (sp1, err) = exec::look_path(sprog)
                if err != nil or sp1 == "" {
                    continue
                }
                sprog = sp1
            }
        }
        let targ = fmt::sprintf("p%d.exe", k)
        let mutable scmd = testenv::command(t, sprog, "-o", targ, bin_file)
        scmd.dir = dir
        {
            let (sout, serr) = scmd.combined_output()
            if serr != nil {
                t.common.fatalf("failed to strip %v: %v:\n%s", scmd.args, serr, sout)
            } else {
                if (sout as string).length() != 0 {
                    t.common.errorf("unexpected output from %s:\n%s\n", sprog, sout as string)
                }
            }
        }
        let mutable rcmd = testenv::command(t, filepath::join(dir, targ))
        {
            let (out, err) = rcmd.combined_output()
            if err != nil {
                t.common.errorf("binary stripped by %s failed: %v:\n%s", scmd.args, err, out as string)
            }
        }
    }
}
