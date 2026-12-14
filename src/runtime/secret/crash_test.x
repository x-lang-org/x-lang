// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.runtimesecret && linux

// Translated from go1.27.5 src/runtime/secret/crash_test.go
module secret

import bytes
import debug.elf
import fmt
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import io
import os
import os.exec
import path.filepath
import runtime
import strings
import syscall
import testing
import unsafe as _

//go:linkname can_generate_core runtime/secret.canGenerateCore
// Copied from runtime/runtime-gdb_unix_test.go
function can_generate_core(mutable t: &testing::T) -> boolean {
    let mutable lim = syscall::Rlimit {}
    let mutable err = syscall::getrlimit(syscall::RLIMIT_CORE, &lim)
    if err != nil {
        t.fatalf("error getting rlimit: %v", err)
    }
    // Minimum RLIMIT_CORE max to allow. This is a conservative estimate.
    // Most systems allow infinity.
    const MIN_RLIMIT_CORE = 100 << 20
    if lim.max < MIN_RLIMIT_CORE {
        t.skipf("RLIMIT_CORE max too low: %#+v", lim)
    }
    let mutable b: [byte] = nil
    (b, err) = os::read_file("/proc/sys/kernel/core_pattern")
    if err != nil {
        t.fatalf("error reading core_pattern: %v", err)
    }
    if b as string != "core\n" {
        t.skipf("Unexpected core pattern %q", b as string)
    }
    let mutable core_uses_pid = false
    (b, err) = os::read_file("/proc/sys/kernel/core_uses_pid")
    if err == nil {
        when bytes::trim_space(b) as string is {
            "0" => {
            }
            "1" => {
                core_uses_pid = true
            }
            _ => {
                t.skipf("unexpected core_uses_pid value %q", b as string)
            }
        }
    }
    return core_uses_pid
}

//go:linkname test_core runtime/secret.TestCore
export function test_core(mutable t: &testing::T) {
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.skip("unsupported arch")
        }
    }
    let core_uses_pid = can_generate_core(t)
    let tmp_dir = t.temp_dir()
    let mutable err = copy_to_dir("./testdata/crash.go", tmp_dir, nil)
    if err != nil {
        t.fatalf("error copying directory %v", err)
    }
    err = copy_to_dir("./asm_amd64.s", tmp_dir, function(s: string) -> string {
        return strings::replace_all(s, "runtime∕secret·", "main·")
    })
    if err != nil {
        t.fatalf("error copying file %v", err)
    }
    err = copy_to_dir("./asm_arm64.s", tmp_dir, function(s: string) -> string {
        return strings::replace_all(s, "runtime∕secret·", "main·")
    })
    if err != nil {
        t.fatalf("error copying file %v", err)
    }
    err = copy_to_dir("./stubs.go", tmp_dir, function(s: string) -> string {
        return strings::replace(s, "package secret", "package main", 1)
    })
    if err != nil {
        t.fatalf("error copying file %v", err)
    }
    let offsets = "\n\tpackage main\n\tconst (\n\t\toffsetX86HasAVX    = %v\n\t\toffsetX86HasAVX512 = %v\n\t)\n\t"
    err = os::write_file(filepath::join(tmp_dir, "offsets.go"), fmt::sprintf(offsets, OFFSET_X86_HAS_AVX, OFFSET_X86_HAS_AVX512) as [byte], 0o666)
    if err != nil {
        t.fatalf("error writing offset file %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "mod", "init", "crashtest")
    cmd.dir = tmp_dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("error initing module %v\n%s", err, out)
    }
    let mutable args = ["build", "-o", filepath::join(tmp_dir, "a.exe")]
    if msan::ENABLED {
        args = args.appending("-msan")
    }
    if asan::ENABLED {
        args = args.appending("-asan")
    }
    if race::ENABLED {
        args = args.appending("-race")
    }
    cmd = exec::command(testenv::go_tool_path(t), args...)
    cmd.dir = tmp_dir
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("error building source %v\n%s", err, out)
    }
    cmd = testenv::command_context(t, t.context(), "./a.exe")
    cmd.dir = tmp_dir
    let mutable stdout = strings::Builder {}
    cmd.stdout = &stdout
    cmd.stderr = &stdout
    err = cmd.run()
    t.logf("\n\n\n--- START SUBPROCESS ---\n\n\n%s\n\n--- END SUBPROCESS ---\n\n\n", stdout.string())
    if err == nil {
        t.fatalf("test binary did not crash")
    }
    let (mutable e_err, ok) = try_as<&exec::ExitError>(err)
    if not ok {
        t.fatalf("error is not exit error: %v", err)
    }
    if e_err.process_state.exited() {
        t.fatalf("process exited instead of being terminated: %v", e_err)
    }
    rummage(t, tmp_dir, e_err.process_state.pid(), core_uses_pid)
}

//go:linkname copy_to_dir runtime/secret.copyToDir
function copy_to_dir(name: string, dir: string, replace: (string) -> string) -> Error {
    let (mutable f, err) = os::read_file(name)
    if err != nil {
        return err
    }
    if replace != nil {
        f = replace(f as string) as [byte]
    }
    return os::write_file(filepath::join(dir, filepath::base(name)), f, 0o666)
}

struct Violation {
    id: byte,
    off: uint64,
}

//go:linkname secret_store runtime/secret.secretStore
// A secret value that should never appear in a core dump,
// except for this global variable itself.
// The first byte of the secret is variable, to track
// different instances of it.
// If this value is changed, update ./internal/crashsecret/main.go
// TODO: this is little-endian specific.
let secret_store = ([byte; 8]) { 0x00, 0x81, 0xa0, 0xc6, 0xb3, 0x01, 0x66, 0x53 }

function rummage(mutable t: &testing::T, tmp_dir: string, pid: integer, core_uses_pid: boolean) {
    let mutable core_file_name = "core"
    if core_uses_pid {
        core_file_name += fmt::sprintf(".%d", pid)
    }
    let (core, mutable err) = os::open(filepath::join(tmp_dir, core_file_name))
    if err != nil {
        t.fatalf("core file not found: %v", err)
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(core)
    if err != nil {
        t.fatalf("can't read core file: %v", err)
    }
    let mutable core_elf: &elf::File = nil
    (core_elf, err) = elf::new_file(core)
    if err != nil {
        t.fatalf("can't parse core file: %v", err)
    }
    let mutable violations: [Violation] = nil
    let mutable i = 0
    loop {
        let mutable j = bytes::index(b[i..], secret_store[1..])
        if j < 0 {
            break
        }
        j -= 1
        i += j
        t.errorf("secret %d found at offset %x in core file", b[i], i)
        violations = violations.appending(Violation { id: b[i], off: i as uint64 })
        i += secret_store.length()
    }
    let regions = elf_regions(t, core, core_elf)
    for r in regions {
        for v in violations {
            if v.off >= r.min and v.off < r.max {
                let mutable addr: string = ""
                if r.addr_min != 0 {
                    addr = fmt::sprintf(" addr=%x", r.addr_min + v.off - r.min)
                }
                t.logf("additional info: secret %d at offset %x in %s%s", v.id, v.off - r.min, r.name, addr)
            }
        }
    }
}

struct ElfRegion {
    name: string,
    min: uint64,
    max: uint64,
    addr_min: uint64,
    addr_max: uint64,
}

//go:linkname elf_regions runtime/secret.elfRegions
function elf_regions(mutable t: &testing::T, core: &os::File, core_elf: &elf::File) -> [ElfRegion] {
    let mutable regions: [ElfRegion] = nil
    for p in core_elf.progs {
        regions = regions.appending(ElfRegion {
            name: fmt::sprintf("%s[%s]", p.prog_header.type, p.prog_header.flags),
            min: p.prog_header.off,
            max: p.prog_header.off + min(p.prog_header.filesz, p.prog_header.memsz),
            addr_min: p.prog_header.vaddr,
            addr_max: p.prog_header.vaddr + min(p.prog_header.filesz, p.prog_header.memsz),
        })
    }
    if runtime::GOARCH == "amd64" {
        regions = regions.extend(thread_regions(t, core, core_elf))
    }
    for (i, r1) in regions {
        for (j, r2) in regions {
            if i == j {
                continue
            }
            if r1.max <= r2.min or r2.max <= r1.min {
                continue
            }
            t.fatalf("overlapping regions %v %v", r1, r2)
        }
    }
    return regions
}

//go:linkname thread_regions runtime/secret.threadRegions
function thread_regions(mutable t: &testing::T, mutable core: &os::File, core_elf: &elf::File) -> [ElfRegion] {
    let mutable regions: [ElfRegion] = nil
    for prog in core_elf.progs {
        if prog.prog_header.type != elf::PT_NOTE {
            continue
        }
        let mutable b = ([byte])::with_length(prog.prog_header.filesz)
        let (_, err) = core.read_at(b, prog.prog_header.off as int64)
        if err != nil {
            t.fatalf("can't read core file %v", err)
        }
        let mutable prefix = "unk"
        let b0 = b
        while b.length() > 0 {
            let namesz = core_elf.file_header.byte_order.uint32(b)
            b = b[4..]
            let descsz = core_elf.file_header.byte_order.uint32(b)
            b = b[4..]
            let typ = core_elf.file_header.byte_order.uint32(b) as elf::NType
            b = b[4..]
            let name = b[..<namesz - 1] as string
            b = b[(namesz + 3) / 4 * 4..]
            let mutable off = prog.prog_header.off + ((b0.length() - b.length()) as uint64)
            let desc = b[..<descsz]
            b = b[(descsz + 3) / 4 * 4..]
            if name != "CORE" and name != "LINUX" {
                continue
            }
            let end = off + (desc.length() as uint64)
            when typ is {
                elf::NT_PRSTATUS => {
                    let pid = core_elf.file_header.byte_order.uint32(desc[32..<36])
                    prefix = fmt::sprintf("thread%d: ", pid)
                    regions = regions.appending(ElfRegion { name: prefix + "prstatus header", min: off, max: off + 112 })
                    off += 112
                    let greg = [
                        "r15", "r14", "r13", "r12", "rbp", "rbx", "r11", "r10", "r9", "r8", "rax", "rcx", "rdx",
                        "rsi", "rdi", "orig_rax", "rip", "cs", "eflags", "rsp", "ss", "fs_base", "gs_base", "ds",
                        "es", "fs", "gs"
                    ]
                    for r in greg {
                        regions = regions.appending(ElfRegion { name: prefix + r, min: off, max: off + 8 })
                        off += 8
                    }
                    regions = regions.appending(ElfRegion { name: prefix + "prstatus footer", min: off, max: off + 8 })
                    off += 8
                }
                elf::NT_FPREGSET => {
                    regions = regions.appending(ElfRegion { name: prefix + "fpregset header", min: off, max: off + 32 })
                    off += 32
                    {
                        let mutable i = 0
                        while i < 8 {
                            regions = regions.appending(ElfRegion { name: prefix + fmt::sprintf("mmx%d", i), min: off, max: off + 16 })
                            off += 16
                            i += 1
                        }
                    }
                    {
                        let mutable i = 0
                        while i < 16 {
                            regions = regions.appending(ElfRegion { name: prefix + fmt::sprintf("xmm%d", i), min: off, max: off + 16 })
                            off += 16
                            i += 1
                        }
                    }
                    regions = regions.appending(ElfRegion { name: prefix + "fpregset footer", min: off, max: off + 96 })
                    off += 96
                }
                _ => {
                    regions = regions.appending(ElfRegion { name: fmt::sprintf("%s/%s", name, typ), min: off, max: off + (desc.length() as uint64) })
                    off += desc.length() as uint64
                }
            }
            if off != end {
                t.fatalf("note section incomplete")
            }
        }
    }
    return regions
}
