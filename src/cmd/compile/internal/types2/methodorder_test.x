// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/methodorder_test.go
module types2_test

import internal.testenv
import os
import path.filepath
import strings
import testing
import cmd.compile.internal.types2 as .

// test_imported_method_order checks that methods of types imported from
//export data appear in source order, as required by objectpath
// (go.dev/issue/81188).
export function test_imported_method_order(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    const SRC = "package methodorder\n\n// T mixes generic and non-generic methods.\ntype T struct{}\n\nfunc (T) A()               {}\nfunc (T) B[X any]()        {}\nfunc (T) C()               {}\nfunc (T) D[X, Y any](X, Y) {}\nfunc (T) E()               {}\n\n// U's underlying type refers to V, whose method body calls a generic\n// method of U, so encoding U's underlying type encodes U.G before the\n// rest of U.\ntype U struct{ v *V }\n\ntype V struct{}\n\nfunc (v *V) M(u *U) int { return u.G[int]() }\n\nfunc (*U) A()            {}\nfunc (*U) B()            {}\nfunc (*U) G[X any]() int { return 0 }\nfunc (*U) Z()            {}\n"
    let dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module methodorder\n\ngo 1.27\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(dir, "methodorder.go"), SRC as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p", "methodorder", "-importcfg", os::DEV_NULL, "-o", "methodorder.o", "methodorder.go")
    cmd.dir = dir
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("go tool compile failed: %v\n%s", err, out)
        }
    }
    let (mutable pkg, err) = (assert_as<ImporterFrom>(default_importer())).import_from("./methodorder", dir, 0)
    if err != nil {
        t.common.fatal(err)
    }
    for test in [struct { typ: string, want: string } { typ: "T", want: "A B C D E" }, struct { typ: string, want: string } { typ: "U", want: "A B G Z" }] {
        let mutable named = assert_as<&Named>(pkg.scope().lookup(test.typ).type())
        let mutable names: [string] = nil
        for i in 0..<named.num_methods() {
            names = names.appending(named.method(i).object.name())
        }
        {
            let got = strings::join(names, " ")
            if got != test.want {
                t.common.errorf("methods of %s = %s; want %s", test.typ, got, test.want)
            }
        }
    }
}
