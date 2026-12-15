// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/main.x
module main

import cmd.compile.internal.amd64
import cmd.compile.internal.arm
import cmd.compile.internal.arm64
import cmd.compile.internal.base
import cmd.compile.internal.gc
import cmd.compile.internal.loong64
import cmd.compile.internal.mips
import cmd.compile.internal.mips64
import cmd.compile.internal.ppc64
import cmd.compile.internal.riscv64
import cmd.compile.internal.s390x
import cmd.compile.internal.ssagen
import cmd.compile.internal.wasm
import cmd.compile.internal.x86
import fmt
import internal.buildcfg
import log
import os

let arch_inits: {string: (&ssagen::ArchInfo) -> unit} = {
    "386": x86::init,
    "amd64": amd64::init,
    "arm": arm::init,
    "arm64": arm64::init,
    "loong64": loong64::init,
    "mips": mips::init,
    "mipsle": mips::init,
    "mips64": mips64::init,
    "mips64le": mips64::init,
    "ppc64": ppc64::init,
    "ppc64le": ppc64::init,
    "riscv64": riscv64::init,
    "s390x": s390x::init,
    "wasm": wasm::init,
}

function main() {
    log::set_flags(0)
    log::set_prefix("compile: ")
    buildcfg::check()
    let (arch_init, ok) = arch_inits[buildcfg::goarch]
    if not ok {
        fmt::fprintf(os::stderr, "compile: unknown architecture %q\n", buildcfg::goarch)
        os::exit(2)
    }
    gc::main(arch_init)
    base::exit(0)
}
