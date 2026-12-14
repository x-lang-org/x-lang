// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/main.go
module main

import cmd.internal.sys
import cmd.link.internal.amd64
import cmd.link.internal.arm
import cmd.link.internal.arm64
import cmd.link.internal.ld
import cmd.link.internal.loong64
import cmd.link.internal.mips
import cmd.link.internal.mips64
import cmd.link.internal.ppc64
import cmd.link.internal.riscv64
import cmd.link.internal.s390x
import cmd.link.internal.wasm
import cmd.link.internal.x86
import fmt
import internal.buildcfg
import os

function main() {
    let mutable arch: &sys::Arch = nil
    let mutable the_arch = ld::Arch {}
    buildcfg::check()
    when buildcfg::goarch is {
        "386" => {
            (arch, the_arch) = x86::init()
        }
        "amd64" => {
            (arch, the_arch) = amd64::init()
        }
        "arm" => {
            (arch, the_arch) = arm::init()
        }
        "arm64" => {
            (arch, the_arch) = arm64::init()
        }
        "loong64" => {
            (arch, the_arch) = loong64::init()
        }
        "mips" | "mipsle" => {
            (arch, the_arch) = mips::init()
        }
        "mips64" | "mips64le" => {
            (arch, the_arch) = mips64::init()
        }
        "ppc64" | "ppc64le" => {
            (arch, the_arch) = ppc64::init()
        }
        "riscv64" => {
            (arch, the_arch) = riscv64::init()
        }
        "s390x" => {
            (arch, the_arch) = s390x::init()
        }
        "wasm" => {
            (arch, the_arch) = wasm::init()
        }
        _ => {
            fmt::fprintf(os::stderr, "link: unknown architecture %q\n", buildcfg::goarch)
            os::exit(2)
        }
    }
    ld::main(arch, the_arch)
}
