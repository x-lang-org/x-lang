// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/imports/scan_test.go
module imports

import bytes
import internal.testenv
import os
import path
import path.filepath
import strings
import testing

export function test_scan(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let (imports, test_imports, err) = scan_dir(filepath::join(testenv::goroot(t), "src/cmd/go/internal/imports/testdata/test"), tags())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable found_fmt = false
    for p in imports {
        if p == "fmt" {
            found_fmt = true
        }
        if p == "encoding/binary" {
            t.common.errorf("testdata/test reported as importing encoding/binary but does not")
        }
        if p == "net/http" {
            t.common.errorf("testdata/test reported as importing net/http but does not")
        }
    }
    if not found_fmt {
        t.common.errorf("testdata/test missing import fmt (%q)", imports)
    }
    let mutable found_http = false
    for p in test_imports {
        if p == "net/http" {
            found_http = true
        }
        if p == "fmt" {
            t.common.errorf("testdata/test reported as test-importing fmt  but does not")
        }
    }
    if not found_http {
        t.common.errorf("testdata/test missing test import net/http (%q)", test_imports)
    }
}

export function test_scan_dir(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let (dirs, err) = os::read_dir("testdata")
    if err != nil {
        t.common.fatal(err)
    }
    for dir in dirs {
        if not dir.is_dir() or strings::has_prefix(dir.name(), ".") {
            continue
        }
        t.run(dir.name(), function(mutable t: &testing::T) {
            let (tags_data, mutable err) = os::read_file(filepath::join("testdata", dir.name(), "tags.txt"))
            if err != nil {
                t.common.fatalf("error reading tags: %v", err)
            }
            let mutable tags = ({string: boolean})::new()
            for t in strings::fields(tags_data as string) {
                tags[t] = true
            }
            let mutable want_data: [byte] = nil
            (want_data, err) = os::read_file(filepath::join("testdata", dir.name(), "want.txt"))
            if err != nil {
                t.common.fatalf("error reading want: %v", err)
            }
            let want = bytes::trim_space(want_data) as string
            let mutable imports: [string] = nil
            (imports, _, err) = scan_dir(path::join("testdata", dir.name()), tags)
            if err != nil {
                t.common.fatal(err)
            }
            let got = strings::join(imports, "\n")
            if got != want {
                t.common.errorf("ScanDir: got imports:\n%s\n\nwant:\n%s", got, want)
            }
        })
    }
}
