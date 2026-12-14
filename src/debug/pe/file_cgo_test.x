// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/debug/pe/file_cgo_test.go
module pe

import os.exec
import runtime
import testing

function test_cgo_dwarf(mutable t: &testing::T, linktype: integer) {
    {
        let (_, err) = exec::look_path("gcc")
        if err != nil {
            t.common.skip("skipping test: gcc is missing")
        }
    }
    test_dwarf(t, linktype)
}

export function test_default_linker_dwarf(t: &testing::T) {
    test_cgo_dwarf(t, link_cgo_default)
}

export function test_internal_linker_dwarf(mutable t: &testing::T) {
    if runtime::GOARCH == "arm64" {
        t.common.skip("internal linker disabled on windows/arm64")
    }
    test_cgo_dwarf(t, link_cgo_internal)
}

export function test_external_linker_dwarf(t: &testing::T) {
    test_cgo_dwarf(t, link_cgo_external)
}
