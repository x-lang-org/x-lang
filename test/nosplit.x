// run
//x:build !nacl && !js && !aix && !openbsd && !wasip1 && !gcflags_noopt && gc
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/nosplit.x
module main

import bytes
import fmt
import io.ioutil
import log
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings

const DEBUG = false

let tests = "\n# These are test cases for the linker analysis that detects chains of\n# nosplit functions that would cause a stack overflow.\n#\n# Lines beginning with # are comments.\n#\n# Each test case describes a sequence of functions, one per line.\n# Each function definition is the function name, then the frame size,\n# then optionally the keyword 'nosplit', then the body of the function.\n# The body is assembly code, with some shorthands.\n# The shorthand 'call x' stands for CALL x(SB).\n# The shorthand 'callind' stands for 'CALL R0', where R0 is a register.\n# Each test case must define a function named start, and it must be first.\n# That is, a line beginning \"start \" indicates the start of a new test case.\n# Within a stanza, ; can be used instead of \\n to separate lines.\n#\n# After the function definition, the test case ends with an optional\n# REJECT line, specifying the architectures on which the case should\n# be rejected. \"REJECT\" without any architectures means reject on all architectures.\n# The linker should accept the test case on systems not explicitly rejected.\n#\n# 64-bit systems do not attempt to execute test cases with frame sizes\n# that are only 32-bit aligned.\n\n# Ordinary function should work\nstart 0\n\n# Large frame marked nosplit is always wrong.\n# Frame is so large it overflows cmd/link's int16.\nstart 100000 nosplit\nREJECT\n\n# Calling a large frame is okay.\nstart 0 call big\nbig 10000\n\n# But not if the frame is nosplit.\nstart 0 call big\nbig 10000 nosplit\nREJECT\n\n# Recursion is okay.\nstart 0 call start\n\n# Recursive nosplit runs out of space.\nstart 0 nosplit call start\nREJECT\n\n# Non-trivial recursion runs out of space.\nstart 0 call f1\nf1 0 nosplit call f2\nf2 0 nosplit call f1\nREJECT\n# Same but cycle starts below nosplit entry.\nstart 0 call f1\nf1 0 nosplit call f2\nf2 0 nosplit call f3\nf3 0 nosplit call f2\nREJECT\n\n# Chains of ordinary functions okay.\nstart 0 call f1\nf1 80 call f2\nf2 80\n\n# Chains of nosplit must fit in the stack limit, 128 bytes.\nstart 0 call f1\nf1 80 nosplit call f2\nf2 80 nosplit\nREJECT\n\n# Larger chains.\nstart 0 call f1\nf1 16 call f2\nf2 16 call f3\nf3 16 call f4\nf4 16 call f5\nf5 16 call f6\nf6 16 call f7\nf7 16 call f8\nf8 16 call end\nend 1000\n\nstart 0 call f1\nf1 16 nosplit call f2\nf2 16 nosplit call f3\nf3 16 nosplit call f4\nf4 16 nosplit call f5\nf5 16 nosplit call f6\nf6 16 nosplit call f7\nf7 16 nosplit call f8\nf8 16 nosplit call end\nend 1000\nREJECT\n\n# Two paths both go over the stack limit.\nstart 0 call f1\nf1 80 nosplit call f2 call f3\nf2 40 nosplit call f4\nf3 96 nosplit\nf4 40 nosplit\nREJECT\n\n# Test cases near the 128-byte limit.\n\n# Ordinary stack split frame is always okay.\nstart 112\nstart 116\nstart 120\nstart 124\nstart 128\nstart 132\nstart 136\n\n# A nosplit leaf can use the whole 128-CallSize bytes available on entry.\n# (CallSize is 32 on ppc64, 8 on amd64 for frame pointer.)\nstart 96 nosplit\nstart 100 nosplit; REJECT ppc64 ppc64le\nstart 104 nosplit; REJECT ppc64 ppc64le arm64\nstart 108 nosplit; REJECT ppc64 ppc64le\nstart 112 nosplit; REJECT ppc64 ppc64le arm64\nstart 116 nosplit; REJECT ppc64 ppc64le\nstart 120 nosplit; REJECT ppc64 ppc64le amd64 arm64\nstart 124 nosplit; REJECT ppc64 ppc64le amd64\nstart 128 nosplit; REJECT\nstart 132 nosplit; REJECT\nstart 136 nosplit; REJECT\n\n# Calling a nosplit function from a nosplit function requires\n# having room for the saved caller PC and the called frame.\n# Because ARM doesn't save LR in the leaf, it gets an extra 4 bytes.\n# Because arm64 doesn't save LR in the leaf, it gets an extra 8 bytes.\n# ppc64 doesn't save LR in the leaf, but CallSize is 32, so it gets 24 bytes.\n# Because AMD64 uses frame pointer, it has 8 fewer bytes.\nstart 96 nosplit call f; f 0 nosplit\nstart 100 nosplit call f; f 0 nosplit; REJECT ppc64 ppc64le\nstart 104 nosplit call f; f 0 nosplit; REJECT ppc64 ppc64le arm64\nstart 108 nosplit call f; f 0 nosplit; REJECT ppc64 ppc64le\nstart 112 nosplit call f; f 0 nosplit; REJECT ppc64 ppc64le amd64 arm64\nstart 116 nosplit call f; f 0 nosplit; REJECT ppc64 ppc64le amd64\nstart 120 nosplit call f; f 0 nosplit; REJECT ppc64 ppc64le amd64 arm64\nstart 124 nosplit call f; f 0 nosplit; REJECT ppc64 ppc64le amd64 386\nstart 128 nosplit call f; f 0 nosplit; REJECT\nstart 132 nosplit call f; f 0 nosplit; REJECT\nstart 136 nosplit call f; f 0 nosplit; REJECT\n\n# Calling a splitting function from a nosplit function requires\n# having room for the saved caller PC of the call but also the\n# saved caller PC for the call to morestack.\n# Architectures differ in the same way as before.\nstart 96 nosplit call f; f 0 call f\nstart 100 nosplit call f; f 0 call f; REJECT ppc64 ppc64le\nstart 104 nosplit call f; f 0 call f; REJECT ppc64 ppc64le amd64 arm64\nstart 108 nosplit call f; f 0 call f; REJECT ppc64 ppc64le amd64\nstart 112 nosplit call f; f 0 call f; REJECT ppc64 ppc64le amd64 arm64\nstart 116 nosplit call f; f 0 call f; REJECT ppc64 ppc64le amd64\nstart 120 nosplit call f; f 0 call f; REJECT ppc64 ppc64le amd64 386 arm64\nstart 124 nosplit call f; f 0 call f; REJECT ppc64 ppc64le amd64 386\nstart 128 nosplit call f; f 0 call f; REJECT\nstart 132 nosplit call f; f 0 call f; REJECT\nstart 136 nosplit call f; f 0 call f; REJECT\n\n# Indirect calls are assumed to be splitting functions.\nstart 96 nosplit callind\nstart 100 nosplit callind; REJECT ppc64 ppc64le\nstart 104 nosplit callind; REJECT ppc64 ppc64le amd64 arm64\nstart 108 nosplit callind; REJECT ppc64 ppc64le amd64\nstart 112 nosplit callind; REJECT ppc64 ppc64le amd64 arm64\nstart 116 nosplit callind; REJECT ppc64 ppc64le amd64\nstart 120 nosplit callind; REJECT ppc64 ppc64le amd64 386 arm64\nstart 124 nosplit callind; REJECT ppc64 ppc64le amd64 386\nstart 128 nosplit callind; REJECT\nstart 132 nosplit callind; REJECT\nstart 136 nosplit callind; REJECT\n\n# Issue 7623\nstart 0 call f; f 112\nstart 0 call f; f 116\nstart 0 call f; f 120\nstart 0 call f; f 124\nstart 0 call f; f 128\nstart 0 call f; f 132\nstart 0 call f; f 136\n"

let comment_re = regexp::must_compile("(?m)^#.*")

let reject_re = regexp::must_compile("(?s)\\A(.+?)((\\n|; *)REJECT(.*))?\\z")

let line_re = regexp::must_compile("(\\w+) (\\d+)( nosplit)?(.*)")

let call_re = regexp::must_compile("\\bcall (\\w+)\\b")

let callind_re = regexp::must_compile("\\bcallind\\b")

function main() {
    let mutable goarch = os::getenv("GOARCH")
    if goarch == "" {
        goarch = runtime::GOARCH
    }
    let (dir, err) = ioutil::temp_dir("", "go-test-nosplit")
    if err != nil {
        bug()
        fmt::printf("creating temp dir: %v\n", err)
        return
    }
    defer os::remove_all(dir)
    os::setenv("GOPATH", filepath::join(dir, "_gopath"))
    {
        let err = ioutil::write_file(filepath::join(dir, "go.mod"), "module go-test-nosplit\n" as [byte], 0o666)
        if err != nil {
            log::panic(err)
        }
    }
    tests = strings::replace(tests, "\t", " ", -1)
    tests = comment_re.replace_all_string(tests, "")
    let mutable nok = 0
    let mutable nfail = 0
    label 'test_cases:
    while tests.length() > 0 {
        let mutable stanza: string = ""
        let i = strings::index(tests, "\nstart ")
        if i < 0 {
            (stanza, tests) = (tests, "")
        } else {
            (stanza, tests) = (tests[..<i], tests[i + 1..])
        }
        let m = reject_re.find_string_submatch(stanza)
        if m == nil {
            bug()
            fmt::printf("invalid stanza:\n\t%s\n", indent(stanza))
            continue
        }
        let lines = strings::trim_space(m[1])
        let mutable reject = false
        if m[2] != "" {
            if strings::trim_space(m[4]) == "" {
                reject = true
            } else {
                for rej in strings::fields(m[4]) {
                    if rej == goarch {
                        reject = true
                    }
                }
            }
        }
        if lines == "" and not reject {
            continue
        }
        let mutable gobuf = bytes::Buffer {}
        fmt::fprintf(&gobuf, "package main\n")
        let mutable buf = bytes::Buffer {}
        let mutable ptr_size = 4
        when goarch is {
            "mips" | "mipsle" => {
                fmt::fprintf(&buf, "#define REGISTER (R0)\n")
            }
            "mips64" | "mips64le" => {
                ptr_size = 8
                fmt::fprintf(&buf, "#define REGISTER (R0)\n")
            }
            "loong64" => {
                ptr_size = 8
                fmt::fprintf(&buf, "#define REGISTER (R0)\n")
            }
            "ppc64" | "ppc64le" => {
                ptr_size = 8
                fmt::fprintf(&buf, "#define REGISTER (CTR)\n")
            }
            "arm" => {
                fmt::fprintf(&buf, "#define REGISTER (R0)\n")
            }
            "arm64" => {
                ptr_size = 8
                fmt::fprintf(&buf, "#define REGISTER (R0)\n")
            }
            "amd64" => {
                ptr_size = 8
                fmt::fprintf(&buf, "#define REGISTER AX\n")
            }
            "riscv64" => {
                ptr_size = 8
                fmt::fprintf(&buf, "#define REGISTER A0\n")
            }
            "s390x" => {
                ptr_size = 8
                fmt::fprintf(&buf, "#define REGISTER R10\n")
            }
            _ => {
                fmt::fprintf(&buf, "#define REGISTER AX\n")
            }
        }
        fmt::fprintf(&gobuf, "func main0()\n")
        fmt::fprintf(&gobuf, "func main() { main0() }\n")
        fmt::fprintf(&buf, "TEXT ·main0(SB),0,$0-0\n\tCALL ·start(SB)\n")
        let mutable adjusted = false
        for line in strings::split(lines, "\n") {
            line = strings::trim_space(line)
            if line == "" {
                continue
            }
            for subline in strings::split(line, ";") {
                subline = strings::trim_space(subline)
                if subline == "" {
                    continue
                }
                let m = line_re.find_string_submatch(subline)
                if m == nil {
                    bug()
                    fmt::printf("invalid function line: %s\n", subline)
                    continue 'test_cases
                }
                let name = m[1]
                let (mutable size, _) = strconv::atoi(m[2])
                if size % ptr_size == 4 {
                    continue 'test_cases
                }
                let mutable nosplit = m[3]
                let mutable body = m[4]
                if not adjusted and nosplit != "" {
                    const STACK_NOSPLIT_BASE = 800
                    adjusted = true
                    size += STACK_NOSPLIT_BASE - 128
                }
                if nosplit != "" {
                    nosplit = ",7"
                } else {
                    nosplit = ",0"
                }
                body = call_re.replace_all_string(body, "CALL ·$1(SB);")
                body = callind_re.replace_all_string(body, "CALL REGISTER;")
                fmt::fprintf(&gobuf, "func %s()\n", name)
                fmt::fprintf(&buf, "TEXT ·%s(SB)%s,$%d-0\n\t%s\n\tRET\n\n", name, nosplit, size, body)
            }
        }
        if DEBUG {
            fmt::printf("===\n%s\n", strings::trim_space(stanza))
            fmt::printf("-- main.go --\n%s", gobuf.string())
            fmt::printf("-- asm.s --\n%s", buf.string())
        }
        {
            let err = ioutil::write_file(filepath::join(dir, "asm.s"), buf.bytes(), 0o666)
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let err = ioutil::write_file(filepath::join(dir, "main.go"), gobuf.bytes(), 0o666)
            if err != nil {
                log::fatal(err)
            }
        }
        let mutable cmd = exec::command("go", "build")
        cmd.dir = dir
        let (output, err) = cmd.combined_output()
        if err == nil {
            nok += 1
            if reject {
                bug()
                fmt::printf("accepted incorrectly:\n\t%s\n", indent(strings::trim_space(stanza)))
            }
        } else {
            nfail += 1
            if not reject {
                bug()
                fmt::printf("rejected incorrectly:\n\t%s\n", indent(strings::trim_space(stanza)))
                fmt::printf("\n\tlinker output:\n\t%s\n", indent(output as string))
            }
        }
    }
    if not bugged and (nok == 0 or nfail == 0) {
        bug()
        fmt::printf("not enough test cases run\n")
    }
}

function indent(s: string) -> string {
    return strings::replace(s, "\n", "\n\t", -1)
}

let bugged = false

function bug() {
    if not bugged {
        bugged = true
        fmt::printf("BUG\n")
    }
}
