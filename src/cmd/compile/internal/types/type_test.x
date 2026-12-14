// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/type_test.go
module types

import bytes
import fmt
import strings
import testing
import cmd.internal.src

// TestTypeName is a minimal types.Object for NewNamed in tests.
struct TestTypeName {
    sym_field: &Sym,
}

export function (o: &TestTypeName).sym() -> &Sym {
    return o.sym_field
}

export function (o: &TestTypeName).pos() -> src::XPos {
    return src::no_x_pos
}

export function (o: &TestTypeName).type() -> &Type {
    return nil
}

// If the printer mistakenly switches to fmtTypeID while formatting an
// unexported interface method name, the method's signature is then
// printed in fmtTypeID as well, so package-local names use Pkg.Prefix
// (import path) instead of Pkg.Name. Regression test for that mistake.
export function test_format_interface_unexported_method_uses_go_mode_for_signature(mutable t: &testing::T) {
    let old_local = local_pkg
    let old_ptr = ptr_size
    let old_reg = reg_size
    let old_max = max_width
    t.common.cleanup(function() {
        local_pkg = old_local
        (ptr_size, reg_size, max_width) = (old_ptr, old_reg, old_max)
    })
    local_pkg = new_pkg("main", "main")
    ptr_size = 8
    reg_size = 8
    max_width = 1 << 50
    let mutable lib = new_pkg("example.com/lib", "lib")
    let mutable named_t = new_named(&TestTypeName { sym_field: lib.lookup("T") })
    named_t.set_underlying(new_struct(nil))
    let sig = new_signature(nil, nil, [new_field(src::no_x_pos, nil, named_t)])
    let iface = new_interface([new_field(src::no_x_pos, local_pkg.lookup("unexported"), sig)])
    calc_size(iface)
    let mutable buf = bytes::Buffer {}
    fmt::fprintf(&buf, "%v", iface)
    let got = buf.string()
    // Go syntax should qualify T with the package name, not the linker prefix / path.
    const WANT = "lib.T"
    if not strings::contains(got, WANT) {
        t.common.fatalf("formatted type missing %q:\n%s", WANT, got)
    }
    if strings::contains(got, "example.com/lib.T") {
        t.common.fatalf("formatted type should not use import path to qualify T (found example.com/lib.T):\n%s", got)
    }
}

export function test_ssa_compare(mutable t: &testing::T) {
    let a: [&Type] = [type_invalid, type_mem, type_flags, type_void, type_int128]
    for x in a {
        for y in a {
            let c = x.compare(y)
            if (x == y and c != CM_PEQ) or (x != y and c == CM_PEQ) {
                t.common.errorf("%s compare %s == %d\n", x.extra, y.extra, c)
            }
        }
    }
}
