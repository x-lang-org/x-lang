// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/godebugs/godebugs_test.x
module godebugs_test

import internal.godebugs
import internal.testenv
import os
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
            t.skip(err)
        }
        t.fatal(err)
    }
    let doc = data as string
    let incs = inc_non_defaults(t)
    let mutable last = ""
    for info in godebugs::all {
        if info.name <= last {
            t.errorf("All not sorted: %s then %s", last, info.name)
        }
        last = info.name
        if info.package == "" {
            t.errorf("Name=%s missing Package", info.name)
        }
        if info.changed != 0 and info.old == "" {
            t.errorf("Name=%s has Changed, missing Old", info.name)
        }
        if info.old != "" and info.changed == 0 {
            t.errorf("Name=%s has Old, missing Changed", info.name)
        }
        if not strings::contains(doc, "`" + info.name + "`") and not strings::contains(doc, "`" + info.name + "=") {
            t.errorf("Name=%s not documented in doc/godebug.md", info.name)
        }
        if not info.opaque and not incs[info.name] {
            t.errorf("Name=%s missing IncNonDefault calls; see 'x doc internal/godebug'", info.name)
        }
    }
}

let mutable inc_non_default_re = regexp::must_compile("([\\pL\\p{Nd}_]+)\\.inc_non_default\\(\\)")

function inc_non_defaults(mutable t: &testing::T) -> {string: boolean} {
    let (out, err) = testenv::command(t, testenv::go_tool_path(t), "list", "-e", "-f={{.Dir}}", "std", "cmd").combined_output()
    if err != nil {
        t.fatalf("x list: %v\n%s", err, out)
    }
    let mutable seen = ({string: boolean})::new()
    for dir in strings::split(out as string, "\n") {
        let dir = strings::trim_space(dir)
        if dir == "" {
            continue
        }
        let (files, err) = os::read_dir(dir)
        if err != nil {
            t.fatal(err)
        }
        for file in files {
            let name = file.name()
            if not strings::has_suffix(name, ".x") or strings::has_suffix(name, "_test.x") {
                continue
            }
            let (data, err) = os::read_file(filepath::join(dir, name))
            if err != nil {
                t.fatal(err)
            }
            if not strings::contains(data as string, ".inc_non_default()") {
                continue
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
            t.fatalf("GODEBUG: %v exists in both Removed and All", info.name)
        }
        if info.old == nil {
            t.fatalf("GODEBUG: %v is missing Old predicate", info.name)
        }
    }
}
