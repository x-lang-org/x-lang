// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cover/pkgname_test.go
module main

import testing

export function test_package_name(mutable t: &testing::T) {
    let tests: [struct { file_name: string, pkg_name: string }] = [
        struct { file_name: string, pkg_name: string } { file_name: "", pkg_name: "" },
        struct { file_name: string, pkg_name: string } { file_name: "///", pkg_name: "" },
        struct { file_name: string, pkg_name: string } { file_name: "fmt", pkg_name: "" },
        struct { file_name: string, pkg_name: string } { file_name: "fmt/foo.go", pkg_name: "fmt" },
        struct { file_name: string, pkg_name: string } { file_name: "encoding/binary/foo.go", pkg_name: "binary" },
        struct { file_name: string, pkg_name: string } { file_name: "encoding/binary/////foo.go", pkg_name: "binary" }
    ]
    let mutable tf = TemplateFile {}
    for test in tests {
        tf.name = test.file_name
        let td = TemplateData { files: [&tf] }
        let got = td.package_name()
        if got != test.pkg_name {
            t.common.errorf("%s: got %s want %s", test.file_name, got, test.pkg_name)
        }
    }
}
