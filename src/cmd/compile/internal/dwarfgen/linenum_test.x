// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/dwarfgen/linenum_test.go
module dwarfgen

import debug.dwarf
import internal.platform
import internal.testenv
import io
import runtime
import testing

export function test_issue75249(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
    let code = "\npackage main\n\ntype Data struct {\n        Field1 int\n        Field2 *int\n        Field3 int\n        Field4 *int\n        Field5 int\n        Field6 *int\n        Field7 int\n        Field8 *int\n}\n\n//go:noinline\nfunc InitializeData(d *Data) {\n        d.Field1++            // line 16\n        d.Field2 = d.Field4\n        d.Field3++\n        d.Field4 = d.Field6\n        d.Field5++\n        d.Field6 = d.Field8\n        d.Field7++\n        d.Field8 = d.Field2   // line 23\n}\n\nfunc main() {\n        var data Data\n        InitializeData(&data)\n}\n"
    let (_, mutable f) = gobuild(t, t.common.temp_dir(), true, [Testline { line: code }])
    defer f.close()
    let (mutable dwarf_data, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable dwarf_reader = dwarf_data.reader()
    loop {
        let (mutable entry, mutable err) = dwarf_reader.next()
        if err != nil {
            t.common.fatal(err)
        }
        if entry == nil {
            break
        }
        if entry.tag != dwarf::TAG_COMPILE_UNIT {
            continue
        }
        let name = entry.attr_field(dwarf::ATTR_NAME)
        if name == nil or name.class != dwarf::CLASS_STRING or name.val != "main" {
            continue
        }
        let mutable lr: &dwarf::LineReader = nil
        (lr, err) = dwarf_data.line_reader(entry)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable stmts = ({integer: boolean})::new()
        loop {
            let mutable le = dwarf::LineEntry {}
            let err = lr.next(&le)
            if err == io::eof {
                break
            }
            if err != nil {
                t.common.fatal(err)
            }
            if not le.is_stmt {
                continue
            }
            stmts[le.line] = true
        }
        {
            let mutable i = 16
            while i <= 23 {
                if not stmts[i] {
                    t.common.errorf("missing statement at line %d", i)
                }
                i += 1
            }
        }
    }
}
