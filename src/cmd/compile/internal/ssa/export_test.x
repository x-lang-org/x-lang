// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/export_test.go
module ssa

import testing
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.arm64
import cmd.internal.obj.s390x
import cmd.internal.obj.x86
import cmd.internal.src
import cmd.internal.sys
import unsafe as _

//go:linkname check_func cmd/compile/internal/ssa.CheckFunc
export let check_func = check_func_inner

//go:linkname opt cmd/compile/internal/ssa.Opt
export let opt = opt_inner

//go:linkname deadcode cmd/compile/internal/ssa.Deadcode
export let deadcode = deadcode_inner

//go:linkname copyelim cmd/compile/internal/ssa.Copyelim
export let copyelim = copyelim_inner

//go:linkname test_ctxts cmd/compile/internal/ssa.testCtxts
let test_ctxts = {
    "amd64": obj::linknew(&x86::linkamd64),
    "s390x": obj::linknew(&s390x::links390x),
    "arm64": obj::linknew(&arm64::linkarm64),
}

//go:linkname test_config cmd/compile/internal/ssa.testConfig
function test_config(tb: testing::TB) -> &Conf {
    return test_config_arch(tb, "amd64")
}

//go:linkname test_config_s390_x cmd/compile/internal/ssa.testConfigS390X
function test_config_s390_x(tb: testing::TB) -> &Conf {
    return test_config_arch(tb, "s390x")
}

//go:linkname test_config_arm64 cmd/compile/internal/ssa.testConfigARM64
function test_config_arm64(tb: testing::TB) -> &Conf {
    return test_config_arch(tb, "arm64")
}

//go:linkname test_config_arch cmd/compile/internal/ssa.testConfigArch
function test_config_arch(tb: testing::TB, arch: string) -> &Conf {
    let (ctxt, ok) = test_ctxts[arch]
    if not ok {
        tb.fatalf("unknown arch %s", arch)
    }
    if ctxt.arch.arch.ptr_size != 8 {
        tb.fatal("testTypes is 64-bit only")
    }
    let c = &Conf { config: new_config(arch, test_types, ctxt, true, false), tb: tb }
    return c
}

export struct Conf {
    config: &Config,
    tb: testing::TB,
    fe: Frontend,
}

export function (mutable c: &Conf).frontend() -> Frontend {
    if c.fe == nil {
        let mutable pkg = types::new_pkg("my/import/path", "path")
        let mutable fn = ir::new_func(src::no_x_pos, src::no_x_pos, pkg.lookup("function"), types::new_signature(nil, nil, nil))
        fn.declare_params(true)
        fn.l_sym = &obj::LSym { name: "my/import/path.function" }
        c.fe = TestFrontend { t: c.tb, ctxt: c.config.ctxt_field, f: fn }
    }
    return c.fe
}

export function (c: &Conf).temp(typ: &types::Type) -> &ir::Name {
    let mutable n = ir::new_name_at(src::no_x_pos, &types::Sym { name: "aFakeAuto" }, typ)
    n.class = ir::PAUTO
    return n
}

// TestFrontend is a test-only frontend.
// It assumes 64 bit integers and pointers.
export struct TestFrontend {
    t: testing::TB,
    ctxt: &obj::Link,
    f: &ir::Func,
}

export function (TestFrontend).string_data(s: string) -> &obj::LSym {
    return nil
}

export function (d: TestFrontend).split_slot(parent: &LocalSlot, suffix: string, offset: int64, t: &types::Type) -> LocalSlot {
    return LocalSlot { n: parent.n, type: t, off: offset }
}

export function (mutable d: TestFrontend).syslook(s: string) -> &obj::LSym {
    return d.ctxt.lookup(s)
}

export function (TestFrontend).use_write_barrier() -> boolean {
    return true
}

export function (d: TestFrontend).logf(msg: string, args: [any]...) {
    d.t.logf(msg, args...)
}

export function (d: TestFrontend).log() -> boolean {
    return true
}

export function (d: TestFrontend).fatalf(_: src::XPos, msg: string, args: [any]...) {
    d.t.fatalf(msg, args...)
}

export function (d: TestFrontend).warnl(_: src::XPos, msg: string, args: [any]...) {
    d.t.logf(msg, args...)
}

export function (d: TestFrontend).debug_checknil() -> boolean {
    return false
}

export function (d: TestFrontend).func() -> &ir::Func {
    return d.f
}

//go:linkname test_types cmd/compile/internal/ssa.testTypes
let mutable test_types: Types

function init() {
    types::ptr_size = 8
    types::reg_size = 8
    types::max_width = 1 << 50
    base::ctxt = &obj::Link { arch: &obj::LinkArch { arch: &sys::Arch { alignment: 1, can_merge_loads: true } } }
    typecheck::init_universe()
    test_types.set_typ_ptrs()
}
