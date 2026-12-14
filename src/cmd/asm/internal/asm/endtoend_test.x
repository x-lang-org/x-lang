// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/asm/endtoend_test.go
module asm

import bufio
import bytes
import fmt
import internal.buildcfg
import os
import path.filepath
import regexp
import sort
import strconv
import strings
import testing
import cmd.asm.internal.lex
import cmd.internal.obj

function test_end_to_end(mutable t: &testing::T, goarch: string, file: string) {
    let input = filepath::join("testdata", file + ".s")
    let (architecture, mutable ctxt) = set_arch(goarch)
    architecture.link_arch.init(ctxt)
    let lexer = lex::new_lexer(input)
    let mutable parser = new_parser(ctxt, architecture, lexer)
    let mutable p_list = &obj::Plist {}
    let mutable ok: boolean = false
    test_out = &strings::Builder {}
    ctxt.bso = bufio::new_writer(os::stdout)
    ctxt.is_asm = true
    defer ctxt.bso.flush()
    let mutable failed = false
    ctxt.diag_func = function(format: string, args: [any]...) {
        failed = true
        t.common.errorf(format, args...)
    }
    (p_list.firstpc, ok) = parser.parse()
    if not ok or failed {
        t.common.errorf("asm: %s assembly failed", goarch)
        return
    }
    let mutable output = strings::split(test_out.string(), "\n")
    let (data, err) = os::read_file(input)
    if err != nil {
        t.common.error(err)
        return
    }
    let mutable lineno = 0
    let mutable seq = 0
    let mutable hex_by_line = ({string: string})::new()
    let lines = strings::split_after(data as string, "\n")
    label 'diff:
    for line in lines {
        lineno += 1
        if strings::has_prefix(line, "#include ") {
            continue
        }
        if strings::has_prefix(line, "GLOBL ") {
            continue
        }
        let parts = strings::split(line, "//")
        let mutable printed = strings::trim_space(parts[0])
        if printed == "" or strings::has_suffix(printed, ":") {
            continue
        }
        seq += 1
        let mutable hexes: string = ""
        when parts.length() is {
            1 => {
            }
            2 => {
                let note = strings::trim_space(parts[1])
                if is_hexes(note) {
                    hexes = note
                } else {
                    printed = note
                }
            }
            3 => {
                printed = strings::trim_space(parts[1])
                hexes = strings::trim_space(parts[2])
                if not is_hexes(hexes) {
                    t.common.errorf("%s:%d: malformed hex instruction encoding: %s", input, lineno, line)
                }
            }
            _ => {
                t.common.errorf("%s:%d: unable to understand comments: %s", input, lineno, line)
            }
        }
        if hexes != "" {
            hex_by_line[fmt::sprintf("%s:%d", input, lineno)] = hexes
        }
        let mutable buf: [byte] = nil
        let mutable nest = 0
        {
            let mutable i = 0
            while i < printed.length() {
                let c = printed[i]
                when c is {
                    '{' | '[' => {
                        nest += 1
                    }
                    '}' | ']' => {
                        nest -= 1
                    }
                    ',' => {
                        buf = buf.appending(',')
                        if nest == 0 {
                            buf = buf.appending(' ')
                        }
                        while i + 1 < printed.length() and (printed[i + 1] == ' ' or printed[i + 1] == '\t') {
                            i += 1
                        }
                        i += 1
                        continue
                    }
                }
                buf = buf.appending(c)
                i += 1
            }
        }
        let mutable f = strings::fields(buf as string)
        if f.length() > 0 and strings::contains(printed, "(PC)") {
            let mutable index = f.length() - 1
            let mutable suf = "(PC)"
            while not strings::has_suffix(f[index], suf) {
                index -= 1
                suf = "(PC),"
            }
            let str = f[index]
            let (n, err) = strconv::atoi(str[..<str.length() - suf.length()])
            if err == nil {
                f[index] = fmt::sprintf("%d%s", seq + n, suf)
            }
        }
        if f.length() == 1 {
            printed = f[0]
        } else {
            printed = f[0] + "\t" + strings::join(f[1..], " ")
        }
        let want = fmt::sprintf("%05d (%s:%d)\t%s", seq, input, lineno, printed)
        while output.length() > 0 and (output[0] < want or (output[0] != want and output[0].length() >= 5 and output[0][..<5] == want[..<5])) {
            if output[0].length() >= 5 and output[0][..<5] == want[..<5] {
                t.common.errorf("mismatched output:\nhave %s\nwant %s", output[0], want)
                output = output[1..]
                continue 'diff
            }
            t.common.errorf("unexpected output: %q", output[0])
            output = output[1..]
        }
        if output.length() > 0 and output[0] == want {
            output = output[1..]
        } else {
            t.common.errorf("missing output: %q", want)
        }
    }
    while output.length() > 0 {
        if output[0] == "" {
            output = output[1..]
            continue
        }
        t.common.errorf("unexpected output: %q", output[0])
        output = output[1..]
    }
    let top = p_list.firstpc
    let mutable text: &obj::LSym = nil
    ok = true
    ctxt.diag_func = function(format: string, args: [any]...) {
        t.common.errorf(format, args...)
        ok = false
    }
    obj::flushplist(ctxt, p_list, nil)
    if not ok {
        t.common.fail_now()
    }
    {
        let mutable p = top
        while p != nil {
            if p.as == obj::ATEXT {
                text = p.from.sym
            }
            let hexes = hex_by_line[p.line()]
            if hexes == "" {
                p = p.link
                continue
            }
            hex_by_line.remove(p.line())
            if text == nil {
                t.common.errorf("%s: instruction outside TEXT", p)
            }
            let mutable size = (text.p.length() as int64) - p.pc
            if p.link != nil {
                size = p.link.pc - p.pc
            } else if p.isize != 0 {
                size = p.isize as int64
            }
            let mutable code: [byte] = nil
            if p.pc < text.p.length() as int64 {
                code = text.p[p.pc..]
                if size < code.length() as int64 {
                    code = code[..<size]
                }
            }
            let mutable code_hex = fmt::sprintf("%x", code)
            if code_hex == "" {
                code_hex = "empty"
            }
            let mutable ok = false
            for hex in strings::split(hexes, " or ") {
                if code_hex == hex {
                    ok = true
                    break
                }
            }
            if not ok {
                t.common.errorf("%s: have encoding %s, want %s", p, code_hex, hexes)
            }
            p = p.link
        }
    }
    if hex_by_line.length() > 0 {
        let mutable missing: [string] = nil
        for key in hex_by_line.keys() {
            missing = missing.appending(key)
        }
        sort::strings(missing)
        for line in missing {
            t.common.errorf("%s: did not find instruction encoding", line)
        }
    }
}

function is_hexes(s: string) -> boolean {
    if s == "" {
        return false
    }
    if s == "empty" {
        return true
    }
    for f in strings::split(s, " or ") {
        if f == "" or f.length() % 2 != 0 or strings::trim_left(f, "0123456789abcdef") != "" {
            return false
        }
    }
    return true
}

// It would be nice if the error messages always began with
// the standard file:line: prefix,
// but that's not where we are today.
// It might be at the beginning but it might be in the middle of the printed instruction.
let mutable file_line_re = regexp::must_compile("(?:^|\\()(testdata[/\\\\][\\da-z]+\\.s:\\d+)(?:$|\\)|:)")

let mutable err_re = regexp::must_compile("// ERROR ?(.*)")

let mutable err_quotes_re = regexp::must_compile("\"([^\"]*)\"")

function test_errors(mutable t: &testing::T, goarch: string, file: string, flags: [string]...) {
    let input = filepath::join("testdata", file + ".s")
    let (architecture, mutable ctxt) = set_arch(goarch)
    architecture.link_arch.init(ctxt)
    let lexer = lex::new_lexer(input)
    let mutable parser = new_parser(ctxt, architecture, lexer)
    let mutable p_list = &obj::Plist {}
    let mutable ok: boolean = false
    ctxt.bso = bufio::new_writer(os::stdout)
    ctxt.is_asm = true
    defer ctxt.bso.flush()
    let mutable failed = false
    let mutable err_buf = bytes::Buffer {}
    parser.error_writer = &err_buf
    ctxt.diag_func = function(format: string, args: [any]...) {
        failed = true
        let mutable s = fmt::sprintf(format, args...)
        if not strings::has_suffix(s, "\n") {
            s += "\n"
        }
        err_buf.write_string(s)
    }
    for flag in flags {
        when flag is {
            "dynlink" => {
                ctxt.flag_dynlink = true
            }
            _ => {
                t.common.errorf("unknown flag %s", flag)
            }
        }
    }
    (p_list.firstpc, ok) = parser.parse()
    obj::flushplist(ctxt, p_list, nil)
    if ok and not failed {
        t.common.errorf("asm: %s had no errors", file)
    }
    let mutable errors = ({string: string})::new()
    for line in strings::split(err_buf.string(), "\n") {
        if line == "" or strings::has_prefix(line, "\t") {
            continue
        }
        let m = file_line_re.find_string_submatch(line)
        if m == nil {
            t.common.errorf("unexpected error: %v", line)
            continue
        }
        let fileline = m[1]
        if errors[fileline] != "" and errors[fileline] != line {
            t.common.errorf("multiple errors on %s:\n\t%s\n\t%s", fileline, errors[fileline], line)
            continue
        }
        errors[fileline] = line
    }
    let (data, err) = os::read_file(input)
    if err != nil {
        t.common.error(err)
        return
    }
    let mutable lineno = 0
    let lines = strings::split(data as string, "\n")
    for line in lines {
        lineno += 1
        let fileline = fmt::sprintf("%s:%d", input, lineno)
        {
            let m = err_re.find_string_submatch(line)
            if m != nil {
                let all = m[1]
                let mm = err_quotes_re.find_all_string_submatch(all, -1)
                if mm.length() != 1 {
                    t.common.errorf("%s: invalid errorcheck line:\n%s", fileline, line)
                } else {
                    {
                        let err = errors[fileline]
                        if err == "" {
                            t.common.errorf("%s: missing error, want %s", fileline, all)
                        } else if not strings::contains(err, mm[0][1]) {
                            t.common.errorf("%s: wrong error for %s:\n%s", fileline, all, err)
                        }
                    }
                }
            } else {
                if errors[fileline] != "" {
                    t.common.errorf("unexpected error on %s: %v", fileline, errors[fileline])
                }
            }
        }
        errors.remove(fileline)
    }
    let mutable extra: [string] = nil
    for key in errors.keys() {
        extra = extra.appending(key)
    }
    sort::strings(extra)
    for fileline in extra {
        t.common.errorf("unexpected error on %s: %v", fileline, errors[fileline])
    }
}

export function test386_end_to_end(t: &testing::T) {
    test_end_to_end(t, "386", "386")
}

export function test_arm_end_to_end(mutable t: &testing::T) {
    defer function(old: integer) {
        buildcfg::goarm.version = old
    }(buildcfg::goarm.version)
    for goarm in [5, 6, 7] {
        t.common.logf("GOARM=%d", goarm)
        buildcfg::goarm.version = goarm
        test_end_to_end(t, "arm", "arm")
        if goarm == 6 {
            test_end_to_end(t, "arm", "armv6")
        }
    }
}

export function test_go_build_errors(t: &testing::T) {
    test_errors(t, "amd64", "buildtagerror")
}

export function test_generic_errors(t: &testing::T) {
    test_errors(t, "amd64", "duperror")
}

export function test_arm_errors(t: &testing::T) {
    test_errors(t, "arm", "armerror")
}

export function test_arm64_end_to_end(t: &testing::T) {
    test_end_to_end(t, "arm64", "arm64")
}

export function test_arm64_encoder(t: &testing::T) {
    test_end_to_end(t, "arm64", "arm64enc")
}

export function test_arm64_sve_encoder(mutable t: &testing::T) {
    if not buildcfg::experiment.flags.simd {
        t.common.skip("test requires GOEXPERIMENT=simd")
    }
    test_end_to_end(t, "arm64", "arm64sveenc")
}

export function test_arm64_sve_errors(mutable t: &testing::T) {
    if not buildcfg::experiment.flags.simd {
        t.common.skip("test requires GOEXPERIMENT=simd")
    }
    test_errors(t, "arm64", "arm64sveerror")
}

export function test_arm64_errors(t: &testing::T) {
    test_errors(t, "arm64", "arm64error")
}

export function test_amd64_end_to_end(t: &testing::T) {
    test_end_to_end(t, "amd64", "amd64")
}

export function test386_encoder(t: &testing::T) {
    test_end_to_end(t, "386", "386enc")
}

export function test_amd64_encoder(t: &testing::T) {
    let filenames: [string; 19] = [
        "amd64enc", "amd64enc_extra", "avx512enc/aes_avx512f", "avx512enc/gfni_avx512f",
        "avx512enc/vpclmulqdq_avx512f", "avx512enc/avx512bw", "avx512enc/avx512cd",
        "avx512enc/avx512dq", "avx512enc/avx512er", "avx512enc/avx512f", "avx512enc/avx512pf",
        "avx512enc/avx512_4fmaps", "avx512enc/avx512_4vnniw", "avx512enc/avx512_bitalg",
        "avx512enc/avx512_ifma", "avx512enc/avx512_vbmi", "avx512enc/avx512_vbmi2",
        "avx512enc/avx512_vnni", "avx512enc/avx512_vpopcntdq"
    ]
    for name in filenames {
        test_end_to_end(t, "amd64", name)
    }
}

export function test_amd64_errors(t: &testing::T) {
    test_errors(t, "amd64", "amd64error")
}

export function test_amd64_dyn_link_errors(t: &testing::T) {
    test_errors(t, "amd64", "amd64dynlinkerror", "dynlink")
}

export function test_mips_end_to_end(t: &testing::T) {
    test_end_to_end(t, "mips", "mips")
    test_end_to_end(t, "mips64", "mips64")
}

export function test_loong64_encoder(t: &testing::T) {
    test_end_to_end(t, "loong64", "loong64enc1")
    test_end_to_end(t, "loong64", "loong64enc2")
    test_end_to_end(t, "loong64", "loong64enc3")
    test_end_to_end(t, "loong64", "loong64enc4")
    test_end_to_end(t, "loong64", "loong64enc5")
    test_end_to_end(t, "loong64", "loong64enc6")
    test_end_to_end(t, "loong64", "loong64")
}

export function test_loong64_errors(t: &testing::T) {
    test_errors(t, "loong64", "loong64error")
}

export function test_ppc64_end_to_end(mutable t: &testing::T) {
    defer function(old: integer) {
        buildcfg::goppc64 = old
    }(buildcfg::goppc64)
    for goppc64 in [8, 9, 10] {
        t.common.logf("GOPPC64=power%d", goppc64)
        buildcfg::goppc64 = goppc64
        test_end_to_end(t, "ppc64", "ppc64")
        test_end_to_end(t, "ppc64", "ppc64_p10")
    }
}

function test_riscv64_all_profiles(mutable t: &testing::T, test_fn: (&testing::T) -> unit) {
    t.common.helper()
    defer function(orig: integer) {
        buildcfg::goriscv64 = orig
    }(buildcfg::goriscv64)
    for goriscv64 in [20, 22, 23] {
        t.run(fmt::sprintf("rva%vu64", goriscv64), function(t: &testing::T) {
            buildcfg::goriscv64 = goriscv64
            test_fn(t)
        })
    }
}

export function test_riscv64_end_to_end(t: &testing::T) {
    test_riscv64_all_profiles(t, function(t: &testing::T) {
        test_end_to_end(t, "riscv64", "riscv64")
    })
}

export function test_riscv64_errors(t: &testing::T) {
    test_riscv64_all_profiles(t, function(t: &testing::T) {
        test_errors(t, "riscv64", "riscv64error")
    })
}

export function test_riscv64_validation(t: &testing::T) {
    test_riscv64_all_profiles(t, function(t: &testing::T) {
        test_errors(t, "riscv64", "riscv64validation")
    })
}

export function test_s390_x_end_to_end(t: &testing::T) {
    test_end_to_end(t, "s390x", "s390x")
}
