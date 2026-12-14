// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/gosym/symtab_test.go
module gosym

import fmt
import testing

function assert_string(mutable t: &testing::T, dsc: string, out: string, tgt: string) {
    if out != tgt {
        t.common.fatalf("Expected: %q Actual: %q for %s", tgt, out, dsc)
    }
}

export function test_generic_methods(t: &testing::T) {
    let mutable s1 = Sym { name: "main.T[go.shape.int].M[go.shape.bool]" }
    let mutable s2 = Sym { name: "main.(*T[go.shape.int]).M[go.shape.bool]" }
    let mutable s3 = Sym { name: "main.T.M[go.shape.bool]" }
    let mutable s4 = Sym { name: "main.(*T).M[go.shape.bool]" }
    assert_string(t, fmt::sprintf("package of %q", s1.name), s1.package_name(), "main")
    assert_string(t, fmt::sprintf("package of %q", s2.name), s2.package_name(), "main")
    assert_string(t, fmt::sprintf("package of %q", s3.name), s3.package_name(), "main")
    assert_string(t, fmt::sprintf("package of %q", s4.name), s4.package_name(), "main")
    assert_string(t, fmt::sprintf("receiver of %q", s1.name), s1.receiver_name(), "T[go.shape.int]")
    assert_string(t, fmt::sprintf("receiver of %q", s2.name), s2.receiver_name(), "(*T[go.shape.int])")
    assert_string(t, fmt::sprintf("receiver of %q", s3.name), s3.receiver_name(), "T")
    assert_string(t, fmt::sprintf("receiver of %q", s4.name), s4.receiver_name(), "(*T)")
    assert_string(t, fmt::sprintf("base of %q", s1.name), s1.base_name(), "M[go.shape.bool]")
    assert_string(t, fmt::sprintf("base of %q", s2.name), s2.base_name(), "M[go.shape.bool]")
    assert_string(t, fmt::sprintf("base of %q", s3.name), s3.base_name(), "M[go.shape.bool]")
    assert_string(t, fmt::sprintf("base of %q", s4.name), s4.base_name(), "M[go.shape.bool]")
}

export function test_standard_lib_package(t: &testing::T) {
    let mutable s1 = Sym { name: "io.(*LimitedReader).Read" }
    let mutable s2 = Sym { name: "io.NewSectionReader" }
    assert_string(t, fmt::sprintf("package of %q", s1.name), s1.package_name(), "io")
    assert_string(t, fmt::sprintf("package of %q", s2.name), s2.package_name(), "io")
    assert_string(t, fmt::sprintf("receiver of %q", s1.name), s1.receiver_name(), "(*LimitedReader)")
    assert_string(t, fmt::sprintf("receiver of %q", s2.name), s2.receiver_name(), "")
}

export function test_standard_lib_path_package(t: &testing::T) {
    let mutable s1 = Sym { name: "debug/gosym.(*LineTable).PCToLine" }
    let mutable s2 = Sym { name: "debug/gosym.NewTable" }
    assert_string(t, fmt::sprintf("package of %q", s1.name), s1.package_name(), "debug/gosym")
    assert_string(t, fmt::sprintf("package of %q", s2.name), s2.package_name(), "debug/gosym")
    assert_string(t, fmt::sprintf("receiver of %q", s1.name), s1.receiver_name(), "(*LineTable)")
    assert_string(t, fmt::sprintf("receiver of %q", s2.name), s2.receiver_name(), "")
}

export function test_generic_names(t: &testing::T) {
    let mutable s1 = Sym { name: "main.set[int]" }
    let mutable s2 = Sym { name: "main.(*value[int]).get" }
    let mutable s3 = Sym { name: "a/b.absDifference[c/d.orderedAbs[float64]]" }
    let mutable s4 = Sym { name: "main.testfunction[.shape.int]" }
    assert_string(t, fmt::sprintf("package of %q", s1.name), s1.package_name(), "main")
    assert_string(t, fmt::sprintf("package of %q", s2.name), s2.package_name(), "main")
    assert_string(t, fmt::sprintf("package of %q", s3.name), s3.package_name(), "a/b")
    assert_string(t, fmt::sprintf("package of %q", s4.name), s4.package_name(), "main")
    assert_string(t, fmt::sprintf("receiver of %q", s1.name), s1.receiver_name(), "")
    assert_string(t, fmt::sprintf("receiver of %q", s2.name), s2.receiver_name(), "(*value[int])")
    assert_string(t, fmt::sprintf("receiver of %q", s3.name), s3.receiver_name(), "")
    assert_string(t, fmt::sprintf("receiver of %q", s4.name), s4.receiver_name(), "")
    assert_string(t, fmt::sprintf("base of %q", s1.name), s1.base_name(), "set[int]")
    assert_string(t, fmt::sprintf("base of %q", s2.name), s2.base_name(), "get")
    assert_string(t, fmt::sprintf("base of %q", s3.name), s3.base_name(), "absDifference[c/d.orderedAbs[float64]]")
    assert_string(t, fmt::sprintf("base of %q", s4.name), s4.base_name(), "testfunction[.shape.int]")
}

export function test_remote_package(t: &testing::T) {
    let mutable s1 = Sym { name: "github.com/docker/doc.ker/pkg/mflag.(*FlagSet).PrintDefaults" }
    let mutable s2 = Sym { name: "github.com/docker/doc.ker/pkg/mflag.PrintDefaults" }
    assert_string(t, fmt::sprintf("package of %q", s1.name), s1.package_name(), "github.com/docker/doc.ker/pkg/mflag")
    assert_string(t, fmt::sprintf("package of %q", s2.name), s2.package_name(), "github.com/docker/doc.ker/pkg/mflag")
    assert_string(t, fmt::sprintf("receiver of %q", s1.name), s1.receiver_name(), "(*FlagSet)")
    assert_string(t, fmt::sprintf("receiver of %q", s2.name), s2.receiver_name(), "")
}

export function test_issue29551(t: &testing::T) {
    let tests: [struct { sym: Sym, pkg_name: string }] = [
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER120, name: "type:.eq.[9]debug/elf.intName" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER120, name: "type:.hash.debug/elf.ProgHeader" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER120, name: "type:.eq.runtime._panic" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER120, name: "type:.hash.struct { runtime.gList; runtime.n int32 }" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER120, name: "go:(*struct { sync.Mutex; math/big.table [64]math/big" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER120, name: "go.uber.org/zap/buffer.(*Buffer).AppendString" }, pkg_name: "go.uber.org/zap/buffer" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER118, name: "type..eq.[9]debug/elf.intName" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER118, name: "type..hash.debug/elf.ProgHeader" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER118, name: "type..eq.runtime._panic" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER118, name: "type..hash.struct { runtime.gList; runtime.n int32 }" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER118, name: "go.(*struct { sync.Mutex; math/big.table [64]math/big" }, pkg_name: "" },
        struct { sym: Sym, pkg_name: string } { sym: Sym { go_version: VER118, name: "go.uber.org/zap/buffer.(*Buffer).AppendString" }, pkg_name: "" }
    ]
    for tc in tests {
        assert_string(t, fmt::sprintf("package of %q", tc.sym.name), tc.sym.package_name(), tc.pkg_name)
    }
}
