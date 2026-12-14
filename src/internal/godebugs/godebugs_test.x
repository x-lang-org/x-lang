// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/godebugs/godebugs_test.go
module godebugs_test

import internal.godebugs
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import runtime
import strings
import testing

export function test_all(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let (data, err) = os::read_file("../../../doc/godebug.md")
    if err != nil {
        if os::is_not_exist(err) and (testenv::builder() == "" or runtime::GOOS != "linux") {
            t.common.skip(err)
        }
        t.common.fatal(err)
    }
    let doc = data as string
    let incs = inc_non_defaults(t)
    let mutable last = ""
    for info in godebugs::all {
        if info.name <= last {
            t.common.errorf("All not sorted: %s then %s", last, info.name)
        }
        last = info.name
        if info.package == "" {
            t.common.errorf("Name=%s missing Package", info.name)
        }
        if info.changed != 0 and info.old == "" {
            t.common.errorf("Name=%s has Changed, missing Old", info.name)
        }
        if info.old != "" and info.changed == 0 {
            t.common.errorf("Name=%s has Old, missing Changed", info.name)
        }
        if not strings::contains(doc, "`" + info.name + "`") and not strings::contains(doc, "`" + info.name + "=") {
            t.common.errorf("Name=%s not documented in doc/godebug.md", info.name)
        }
        if not info.opaque and not incs[info.name] {
            t.common.errorf("Name=%s missing IncNonDefault calls; see 'go doc internal/godebug'", info.name)
        }
    }
}

let mutable inc_non_default_re = regexp::must_compile("([\\pL\\p{Nd}_]+)\\.IncNonDefault\\(\\)")

function inc_non_defaults(mutable t: &testing::T) -> {string: boolean} {
    let (out, err) = exec::command("go", "list", "-f={{.Dir}}", "std", "cmd").combined_output()
    if err != nil {
        t.common.fatalf("go list: %v\n%s", err, out)
    }
    let mutable seen = ({string: boolean})::new()
    for dir in strings::split(out as string, "\n") {
        if dir == "" {
            continue
        }
        let (files, err) = os::read_dir(dir)
        if err != nil {
            t.common.fatal(err)
        }
        for file in files {
            let name = file.name()
            if not strings::has_suffix(name, ".go") or strings::has_suffix(name, "_test.go") {
                continue
            }
            let (data, err) = os::read_file(filepath::join(dir, name))
            if err != nil {
                t.common.fatal(err)
            }
            for m in inc_non_default_re.find_all_submatch(data, -1) {
                seen[m[1] as string] = true
            }
        }
    }
    return seen
}

export function test_removed(mutable t: &testing::T) {
    for info in godebugs::removed {
        if godebugs::lookup(info.name) != nil {
            t.common.fatalf("GODEBUG: %v exists in both Removed and All", info.name)
        }
        if info.old == nil {
            t.common.fatalf("GODEBUG: %v is missing Old predicate", info.name)
        }
    }
}
