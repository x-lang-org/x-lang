// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/dist/main.x
module main

import flag
import fmt
import os
import runtime
import strings

function usage() {
    xprintf("usage: go tool dist [command]\nCommands are:\n\nbanner                  print installation banner\nbootstrap               rebuild everything\nclean                   deletes all built files\nenv [-p]                print environment (-p: include $PATH)\ninstall [dir]           install individual directory\nlist [-json] [-broken]  list all supported platforms\ntest [-h]               run Go test(s)\nversion                 print Go version\n\nAll commands take -v flags to emit extra information.\n")
    xexit(2)
}

// commands records the available commands.
let commands: {string: () -> unit} = {
    "banner": cmdbanner,
    "bootstrap": cmdbootstrap,
    "clean": cmdclean,
    "env": cmdenv,
    "install": cmdinstall,
    "list": cmdlist,
    "test": cmdtest,
    "version": cmdversion,
}

// main takes care of OS-specific startup and dispatches to xmain.
function main() {
    os::setenv("TERM", "dumb")
    if os::args.length() > 1 and os::args[1] == "-check-armv6k" {
        use_ar_mv6_k()
        println("ARMv6K supported.")
        os::exit(0)
    }
    gohostos = runtime::GOOS
    when gohostos is {
        "aix" => {
            gohostarch = "ppc64"
        }
        "plan9" => {
            gohostarch = os::getenv("objtype")
            if gohostarch == "" {
                fatalf("$objtype is unset")
            }
        }
        "solaris" | "illumos" => {
            let out = run("", CHECK_EXIT, "isainfo", "-n")
            if strings::contains(out, "amd64") {
                gohostarch = "amd64"
            }
            if strings::contains(out, "i386") {
                gohostarch = "386"
            }
        }
        "windows" => {
            exe = ".exe"
        }
    }
    sysinit()
    if gohostarch == "" {
        let out = run("", CHECK_EXIT, "uname", "-m")
        let out_all = run("", CHECK_EXIT, "uname", "-a")
        when {
            strings::contains(out_all, "RELEASE_ARM64") => {
                gohostarch = "arm64"
            }
            strings::contains(out, "x86_64") | strings::contains(out, "amd64") => {
                gohostarch = "amd64"
            }
            strings::contains(out, "86") => {
                gohostarch = "386"
                if gohostos == "darwin" {
                    gohostarch = "amd64"
                }
            }
            strings::contains(out, "aarch64") | strings::contains(out, "arm64") => {
                gohostarch = "arm64"
            }
            strings::contains(out, "arm") => {
                gohostarch = "arm"
                if gohostos == "netbsd" and strings::contains(run("", CHECK_EXIT, "uname", "-p"), "aarch64") {
                    gohostarch = "arm64"
                }
            }
            strings::contains(out, "ppc64le") => {
                gohostarch = "ppc64le"
            }
            strings::contains(out, "ppc64") => {
                gohostarch = "ppc64"
            }
            strings::contains(out, "mips64") => {
                gohostarch = "mips64"
                if elf_is_little_endian(os::args[0]) {
                    gohostarch = "mips64le"
                }
            }
            strings::contains(out, "mips") => {
                gohostarch = "mips"
                if elf_is_little_endian(os::args[0]) {
                    gohostarch = "mipsle"
                }
            }
            strings::contains(out, "loongarch64") => {
                gohostarch = "loong64"
            }
            strings::contains(out, "riscv64") => {
                gohostarch = "riscv64"
            }
            strings::contains(out, "s390x") => {
                gohostarch = "s390x"
            }
            gohostos == "darwin" | gohostos == "ios" => {
                if strings::contains(run("", CHECK_EXIT, "uname", "-v"), "RELEASE_ARM64_") {
                    gohostarch = "arm64"
                }
            }
            gohostos == "freebsd" => {
                if strings::contains(run("", CHECK_EXIT, "uname", "-p"), "riscv64") {
                    gohostarch = "riscv64"
                }
            }
            gohostos == "openbsd" and strings::contains(out, "powerpc64") => {
                gohostarch = "ppc64"
            }
            _ => {
                fatalf("unknown architecture: %s", out)
            }
        }
    }
    if gohostarch == "arm" or gohostarch == "mips64" or gohostarch == "mips64le" {
        maxbg = min(maxbg, runtime::num_cpu())
    }
    if runtime::gomaxprocs(0) == 1 {
        maxbg = 1
    }
    bginit()
    if os::args.length() > 1 and os::args[1] == "-check-goarm" {
        use_vf_pv1()
        println("VFPv1 OK.")
        use_vf_pv3()
        println("VFPv3 OK.")
        os::exit(0)
    }
    xinit()
    xmain()
    xexit(0)
}

// The OS-specific main calls into the portable code here.
function xmain() {
    if os::args.length() < 2 {
        usage()
    }
    let cmd = os::args[1]
    os::args = os::args[1..]
    flag::usage = function() {
        fmt::fprintf(os::stderr, "usage: go tool dist %s [options]\n", cmd)
        flag::print_defaults()
        os::exit(2)
    }
    {
        let (f, ok) = commands[cmd]
        if ok {
            f()
        } else {
            xprintf("unknown command %s\n", cmd)
            usage()
        }
    }
}
