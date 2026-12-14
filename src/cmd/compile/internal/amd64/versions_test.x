// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// When using GOEXPERIMENT=boringcrypto, the test program links in the boringcrypto syso,
// which does not respect GOAMD64, so we skip the test if boringcrypto is enabled.
//go:build !boringcrypto

// Translated from go1.27.5 src/cmd/compile/internal/amd64/versions_test.go
module amd64_test

import bufio
import debug.elf
import debug.macho
import errors
import fmt
import go.build
import internal.testenv
import io
import math
import math.bits
import os
import os.exec
import regexp
import runtime
import strconv
import strings
import testing

// Test to make sure that when building for GOAMD64=v1, we don't
// use any >v1 instructions.
export function test_go_amd64v1(mutable t: &testing::T) {
    if runtime::GOARCH != "amd64" {
        t.common.skip("amd64-only test")
    }
    if runtime::GOOS != "linux" and runtime::GOOS != "darwin" {
        t.common.skip("test only works on elf or macho platforms")
    }
    for tag in build::default.tool_tags {
        if tag == "amd64.v2" {
            t.common.skip("compiling for GOAMD64=v2 or higher")
        }
    }
    if os::getenv("TESTGOAMD64V1") != "" {
        t.common.skip("recursive call")
    }
    let (mutable dst, mutable err) = os::create_temp("", "TestGoAMD64v1")
    if err != nil {
        t.common.fatalf("failed to create temp file: %v", err)
    }
    defer os::remove(dst.name())
    dst.chmod(0o500)
    let mutable opcodes = ({string: boolean})::new()
    let mutable features: [string] = nil
    for (feature, opcode_list) in feature_to_opcodes {
        if runtime_features[feature] {
            features = features.appending(fmt::sprintf("cpu.%s=off", feature))
        }
        for op in opcode_list {
            opcodes[op] = true
        }
    }
    clobber(t, os::args[0], dst, opcodes)
    {
        err = dst.close()
        if err != nil {
            t.common.fatalf("can't close binary: %v", err)
        }
    }
    let mutable cmd = testenv::command(t, dst.name())
    testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("TESTGOAMD64V1=yes")
    cmd.env = cmd.env.appending(fmt::sprintf("GODEBUG=%s,fips140=off", strings::join(features, ",")))
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("couldn't execute test: %s\n%s", err, out)
    }
    let mutable success = false
    let lines = strings::split(out as string, "\n")
    if lines.length() == 2 {
        success = lines[0] == "PASS" and lines[1] == ""
    } else if lines.length() == 3 {
        success = lines[0] == "PASS" and strings::has_prefix(lines[1], "coverage") and lines[2] == ""
    }
    if not success {
        t.common.fatalf("test reported error: %s lines=%+v", out as string, lines)
    }
}

// Clobber copies the binary src to dst, replacing all the instructions in opcodes with
// faulting instructions.
function clobber(mutable t: &testing::T, src: string, dst: &os::File, opcodes: {string: boolean}) {
    let mutable re: &regexp::Regexp = nil
    let mutable disasm: io::Reader = nil
    if false {
        let mutable cmd = testenv::command(t, "go", "tool", "objdump", src)
        let mutable err: Error = nil
        (disasm, err) = cmd.stdout_pipe()
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = cmd.start()
            if err != nil {
                t.common.fatal(err)
            }
        }
        t.common.cleanup(function() {
            {
                let err = cmd.wait()
                if err != nil {
                    t.common.error(err)
                }
            }
        })
        re = regexp::must_compile("^[^:]*:[-\\d]+\\s+0x([\\da-f]+)\\s+([\\da-f]+)\\s+([A-Z]+)")
    } else {
        let mutable cmd = testenv::command(t, "objdump", "-d", src)
        let mutable err: Error = nil
        (disasm, err) = cmd.stdout_pipe()
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = cmd.start()
            if err != nil {
                if errors::is(err, exec::err_not_found) {
                    t.common.skipf("can't run test due to missing objdump: %s", err)
                }
                t.common.fatal(err)
            }
        }
        t.common.cleanup(function() {
            {
                let err = cmd.wait()
                if err != nil {
                    t.common.error(err)
                }
            }
        })
        re = regexp::must_compile("^\\s*([\\da-f]+):\\s*((?:[\\da-f][\\da-f] )+)\\s*([a-z\\d]+)")
    }
    let mutable virtual_edits = ({uint64: boolean})::new()
    let mutable scanner = bufio::new_scanner(disasm)
    while scanner.scan() {
        let line = scanner.text()
        let parts = re.find_string_submatch(line)
        if parts.length() == 0 {
            continue
        }
        let (addr, err) = strconv::parse_uint(parts[1], 16, 64)
        if err != nil {
            continue
        }
        let opcode = strings::to_lower(parts[3])
        if not opcodes[opcode] {
            continue
        }
        t.common.logf("clobbering instruction %s", line)
        let n = (parts[2].length() - strings::count(parts[2], " ")) / 2
        {
            let mutable i = 0
            while i < n {
                virtual_edits[addr + (i as uint64)] = true
                i += 1
            }
        }
    }
    let mutable physical_edits = ({uint64: boolean})::new()
    {
        let (e, err) = elf::open(src)
        if err == nil {
            for sec in e.sections {
                let vaddr = sec.section_header.addr
                let paddr = sec.section_header.offset
                let size = sec.section_header.size
                for a in virtual_edits.keys() {
                    if a >= vaddr and a < vaddr + size {
                        physical_edits[paddr + a - vaddr] = true
                    }
                }
            }
        } else {
            {
                let (m, err2) = macho::open(src)
                if err2 == nil {
                    for sec in m.sections {
                        let vaddr = sec.section_header.addr
                        let paddr = sec.section_header.offset as uint64
                        let size = sec.section_header.size
                        for a in virtual_edits.keys() {
                            if a >= vaddr and a < vaddr + size {
                                physical_edits[paddr + a - vaddr] = true
                            }
                        }
                    }
                } else {
                    t.common.log(err)
                    t.common.log(err2)
                    t.common.fatal("executable format not elf or macho")
                }
            }
        }
    }
    if virtual_edits.length() != physical_edits.length() {
        t.common.fatal("couldn't find an instruction in text sections")
    }
    let (mutable f, err) = os::open(src)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable r = bufio::new_reader(f)
    let mutable w = bufio::new_writer(dst)
    let mutable a = 0 as uint64
    let mutable done = 0
    loop {
        let (mutable b, mutable err) = r.read_byte()
        if err == io::eof {
            break
        }
        if err != nil {
            t.common.fatal("can't read")
        }
        if physical_edits[a] {
            b = 0xcc
            done += 1
        }
        err = w.write_byte(b)
        if err != nil {
            t.common.fatal("can't write")
        }
        a += 1
    }
    if done != physical_edits.length() {
        t.common.fatal("physical edits remaining")
    }
    w.flush()
    f.close()
}

function set_of(keys: [string]...) -> {string: boolean} {
    let mutable m = ({string: boolean})::with_capacity(keys.length())
    for key in keys {
        m[key] = true
    }
    return m
}

let runtime_features = set_of("adx", "aes", "avx", "avx2", "bmi1", "bmi2", "erms", "fma", "pclmulqdq", "popcnt", "rdtscp", "sse3", "sse41", "sse42", "ssse3", "avx512f", "avx512dq")

let feature_to_opcodes = {
    "popcnt": ["popcntq", "popcntl", "popcnt"],
    "bmi1": [
        "andnq", "andnl", "andn", "blsiq", "blsil", "blsi", "blsmskq", "blsmskl", "blsmsk",
        "blsrq", "blsrl", "blsr", "tzcntq", "tzcntl", "tzcnt"
    ],
    "bmi2": ["sarxq", "sarxl", "sarx", "shlxq", "shlxl", "shlx", "shrxq", "shrxl", "shrx"],
    "sse41": [
        "roundsd", "pinsrq", "pinsrl", "pinsrd", "pinsrb", "pinsr", "pextrq", "pextrl", "pextrd",
        "pextrb", "pextr", "pminsb", "pminsd", "pminuw", "pminud", "pmaxsb", "pmaxsd", "pmaxuw",
        "pmaxud", "pmovzxbw", "pmovzxbd", "pmovzxbq", "pmovzxwd", "pmovzxwq", "pmovzxdq",
        "pmovsxbw", "pmovsxbd", "pmovsxbq", "pmovsxwd", "pmovsxwq", "pmovsxdq", "pblendvb"
    ],
    "fma": ["vfmadd231sd"],
    "movbe": ["movbeqq", "movbeq", "movbell", "movbel", "movbe"],
    "lzcnt": ["lzcntq", "lzcntl", "lzcnt"],
    "avx2": ["vmovsd", "vpbroadcastq", "vmulpd", "vpextrq"],
}

// Test to use POPCNT instruction, if available
export function test_pop_cnt(mutable t: &testing::T) {
    for tt in [struct { x: uint64, want: integer } { x: 0b00001111, want: 4 }, struct { x: uint64, want: integer } { x: 0b00001110, want: 3 }, struct { x: uint64, want: integer } { x: 0b00001100, want: 2 }, struct { x: uint64, want: integer } { x: 0b00000000, want: 0 }] {
        {
            let got = bits::ones_count64(tt.x)
            if got != tt.want {
                t.common.errorf("OnesCount64(%#x) = %d, want %d", tt.x, got, tt.want)
            }
        }
        {
            let got = bits::ones_count32(tt.x as uint32)
            if got != tt.want {
                t.common.errorf("OnesCount32(%#x) = %d, want %d", tt.x, got, tt.want)
            }
        }
    }
}

// Test to use ANDN, if available
export function test_and_not(mutable t: &testing::T) {
    for tt in [struct { x: uint64, y: uint64, want: uint64 } { x: 0b00001111, y: 0b00000011, want: 0b1100 }, struct { x: uint64, y: uint64, want: uint64 } { x: 0b00001111, y: 0b00001100, want: 0b0011 }, struct { x: uint64, y: uint64, want: uint64 } { x: 0b00000000, y: 0b00000000, want: 0b0000 }] {
        {
            let got = tt.x & ~tt.y
            if got != tt.want {
                t.common.errorf("%#x &^ %#x = %#x, want %#x", tt.x, tt.y, got, tt.want)
            }
        }
        {
            let got = (tt.x as uint32) & ~(tt.y as uint32)
            if got != tt.want as uint32 {
                t.common.errorf("%#x &^ %#x = %#x, want %#x", tt.x, tt.y, got, tt.want)
            }
        }
    }
}

// Test to use BLSI, if available
export function test_blsi(mutable t: &testing::T) {
    for tt in [
        struct { x: uint64, want: uint64 } { x: 0b00001111, want: 0b001 },
        struct { x: uint64, want: uint64 } { x: 0b00001110, want: 0b010 },
        struct { x: uint64, want: uint64 } { x: 0b00001100, want: 0b100 },
        struct { x: uint64, want: uint64 } { x: 0b11000110, want: 0b010 },
        struct { x: uint64, want: uint64 } { x: 0b00000000, want: 0b000 }
    ] {
        {
            let got = tt.x & -tt.x
            if got != tt.want {
                t.common.errorf("%#x & (-%#x) = %#x, want %#x", tt.x, tt.x, got, tt.want)
            }
        }
        {
            let got = (tt.x as uint32) & -(tt.x as uint32)
            if got != tt.want as uint32 {
                t.common.errorf("%#x & (-%#x) = %#x, want %#x", tt.x, tt.x, got, tt.want)
            }
        }
    }
}

// Test to use BLSMSK, if available
export function test_blsmsk(mutable t: &testing::T) {
    for tt in [
        struct { x: uint64, want: uint64 } { x: 0b00001111, want: 0b001 },
        struct { x: uint64, want: uint64 } { x: 0b00001110, want: 0b011 },
        struct { x: uint64, want: uint64 } { x: 0b00001100, want: 0b111 },
        struct { x: uint64, want: uint64 } { x: 0b11000110, want: 0b011 },
        struct { x: uint64, want: uint64 } { x: 0b00000000, want: (1 << 64) - 1 }
    ] {
        {
            let got = tt.x ^ (tt.x - 1)
            if got != tt.want {
                t.common.errorf("%#x ^ (%#x-1) = %#x, want %#x", tt.x, tt.x, got, tt.want)
            }
        }
        {
            let got = (tt.x as uint32) ^ ((tt.x as uint32) - 1)
            if got != tt.want as uint32 {
                t.common.errorf("%#x ^ (%#x-1) = %#x, want %#x", tt.x, tt.x, got, tt.want as uint32)
            }
        }
    }
}

// Test to use BLSR, if available
export function test_blsr(mutable t: &testing::T) {
    for tt in [
        struct { x: uint64, want: uint64 } { x: 0b00001111, want: 0b00001110 },
        struct { x: uint64, want: uint64 } { x: 0b00001110, want: 0b00001100 },
        struct { x: uint64, want: uint64 } { x: 0b00001100, want: 0b00001000 },
        struct { x: uint64, want: uint64 } { x: 0b11000110, want: 0b11000100 },
        struct { x: uint64, want: uint64 } { x: 0b00000000, want: 0b00000000 }
    ] {
        {
            let got = tt.x & (tt.x - 1)
            if got != tt.want {
                t.common.errorf("%#x & (%#x-1) = %#x, want %#x", tt.x, tt.x, got, tt.want)
            }
        }
        {
            let got = (tt.x as uint32) & ((tt.x as uint32) - 1)
            if got != tt.want as uint32 {
                t.common.errorf("%#x & (%#x-1) = %#x, want %#x", tt.x, tt.x, got, tt.want)
            }
        }
    }
}

export function test_trailing_zeros(mutable t: &testing::T) {
    for tt in [
        struct { x: uint64, want: integer } { x: 0b00001111, want: 0 },
        struct { x: uint64, want: integer } { x: 0b00001110, want: 1 },
        struct { x: uint64, want: integer } { x: 0b00001100, want: 2 },
        struct { x: uint64, want: integer } { x: 0b00001000, want: 3 },
        struct { x: uint64, want: integer } { x: 0b00000000, want: 64 }
    ] {
        {
            let got = bits::trailing_zeros64(tt.x)
            if got != tt.want {
                t.common.errorf("TrailingZeros64(%#x) = %d, want %d", tt.x, got, tt.want)
            }
        }
        let mutable want = tt.want
        if want == 64 {
            want = 32
        }
        {
            let got = bits::trailing_zeros32(tt.x as uint32)
            if got != want {
                t.common.errorf("TrailingZeros64(%#x) = %d, want %d", tt.x, got, want)
            }
        }
    }
}

export function test_round(mutable t: &testing::T) {
    for tt in [
        struct { x: float, want: float } { x: 1.4, want: 1 },
        struct { x: float, want: float } { x: 1.5, want: 2 },
        struct { x: float, want: float } { x: 1.6, want: 2 },
        struct { x: float, want: float } { x: 2.4, want: 2 },
        struct { x: float, want: float } { x: 2.5, want: 2 },
        struct { x: float, want: float } { x: 2.6, want: 3 }
    ] {
        {
            let got = math::round_to_even(tt.x)
            if got != tt.want {
                t.common.errorf("RoundToEven(%f) = %f, want %f", tt.x, got, tt.want)
            }
        }
    }
}

export function test_fma(mutable t: &testing::T) {
    for tt in [struct { x: float, y: float, z: float, want: float } { x: 2, y: 3, z: 4, want: 10 }, struct { x: float, y: float, z: float, want: float } { x: 3, y: 4, z: 5, want: 17 }] {
        {
            let got = math::fma(tt.x, tt.y, tt.z)
            if got != tt.want {
                t.common.errorf("FMA(%f,%f,%f) = %f, want %f", tt.x, tt.y, tt.z, got, tt.want)
            }
        }
    }
}

export function test_loop(t: &testing::T) {
    test_loop1(6, 7)
    test_loop2(6, 7)
    test_loop3(6, 7)
}

//go:noinline
function test_loop1(n: integer, x: uint64) -> integer {
    let mutable r: integer = 0
    for _ in 0..<n {
        r += bits::ones_count64(x)
    }
    return r
}
