// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/platform/zosarch_test.x
module platform_test

import bytes
import flag
import fmt
import internal.diff
import internal.testenv
import os
import path.filepath
import sort
import strings
import testing

let flag_fix = flag::bool_val("fix", false, "if true, fix out-of-date generated files")

// test_generated verifies that zosarch.x is up to date,
// or regenerates it if the -fix flag is set.
// cmd/dist is a Go-main package with Go-assembly linknames and a Go module
// file check, so parse the platform maps directly from its X source.
export function test_generated(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    let build_src = filepath::join(testenv::goroot(t), "src", "cmd", "dist", "build.x")
    let (src, err) = os::read_file(build_src)
    if err != nil {
        t.fatal(err)
    }
    let want = generate_want(src as string)
    let (got, _re_0_1) = os::read_file("zosarch.x")
    err = _re_0_1
    if err == nil and bytes::equal(got, want) {
        return
    }
    if not (*flag_fix) {
        if err != nil {
            t.log(err)
        } else {
            t.logf("diff:\n%s", diff::diff("zosarch.x", got, "want", want))
        }
        t.fatalf("zosarch.x is missing or out of date; to regenerate, run\nx test -run test_generated -fix internal/platform")
    }
    {
        let err = os::write_file("zosarch.x", want, 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
}

struct ListEntry {
    goos: string,
    goarch: string,
    cgo_supported: boolean,
    first_class: boolean,
    broken: boolean,
}

function parse_bool_map(src: string, marker: string) -> {string: boolean} {
    let idx = strings::index(src, marker)
    if idx < 0 {
        panic("missing map " + marker)
    }
    let mutable start = idx + marker.length()
    let rel_end = strings::index(src[start..], "}")
    if rel_end < 0 {
        panic("unterminated map " + marker)
    }
    let end = start + rel_end
    let mutable m: {string: boolean} = ({string: boolean})::new()
    let mutable i = start
    while i < end {
        let rel_q1 = strings::index(src[i..<end], "\"")
        if rel_q1 < 0 {
            break
        }
        i += rel_q1 + 1
        let rel_q2 = strings::index(src[i..<end], "\"")
        if rel_q2 < 0 {
            panic("unterminated key in " + marker)
        }
        let key = src[i..<i + rel_q2]
        i += rel_q2 + 1
        let rel_colon = strings::index(src[i..<end], ":")
        if rel_colon < 0 {
            panic("missing colon in " + marker)
        }
        i += rel_colon + 1
        while i < end and (src[i] == ' ' or src[i] == '\t' or src[i] == '\n' or src[i] == '\r') {
            i += 1
        }
        let mutable value = false
        if i < end and strings::has_prefix(src[i..<end], "true") {
            value = true
            i += 4
        } else if i < end and strings::has_prefix(src[i..<end], "false") {
            i += 5
        } else {
            panic("invalid bool value in " + marker)
        }
        m[key] = value
    }
    return m
}

function generate_want(src: string) -> [byte] {
    let cgo = parse_bool_map(src, "let cgo_enabled: {string: boolean} = {")
    let first = parse_bool_map(src, "let first_class: {string: boolean} = {")
    let broken = parse_bool_map(src, "let broken: {string: boolean} = {")
    let mutable plats: [string] = nil
    for p in cgo.keys() {
        plats = plats.appending(p)
    }
    sort::strings(plats)
    let mutable entries: [ListEntry] = nil
    for p in plats {
        let parts = strings::split(p, "/")
        if parts.length() != 2 {
            panic("invalid platform " + p)
        }
        entries = entries.appending(ListEntry {
            goos: parts[0],
            goarch: parts[1],
            cgo_supported: cgo[p],
            first_class: first[p],
            broken: broken[p],
        })
    }
    let mutable buf = bytes::Buffer {}
    buf.write_string(GENERATED_HEADER)
    for (i, e) in entries {
        if i % 2 == 0 {
            buf.write_string("    ")
        } else {
            buf.write_string(" ")
        }
        buf.write_string(fmt::sprintf("OSArch { goos: \"%s\", goarch: \"%s\" }", e.goos, e.goarch))
        if i + 1 < entries.length() {
            buf.write_string(",")
        }
        if i % 2 == 1 or i + 1 == entries.length() {
            buf.write_string("\n")
        }
    }
    buf.write_string("]\n\nlet dist_info: {OSArch: OsArchInfo} = {\n")
    for e in entries {
        buf.write_string(fmt::sprintf("    OSArch { goos: \"%s\", goarch: \"%s\" }: OsArchInfo {", e.goos, e.goarch))
        let mutable sep = " "
        if e.cgo_supported {
            buf.write_string(sep + "cgo_supported: true")
            sep = ", "
        }
        if e.first_class {
            buf.write_string(sep + "first_class: true")
            sep = ", "
        }
        if e.broken {
            buf.write_string(sep + "broken: true")
            sep = ", "
        }
        if sep == ", " {
            buf.write_string(" ")
        }
        buf.write_string("},\n")
    }
    buf.write_string("}\n")
    return buf.bytes()
}

const GENERATED_HEADER = "// Code generated by go test internal/platform -fix. DO NOT EDIT.\n// To change the information in this file, edit the cgoEnabled and/or firstClass\n// maps in cmd/dist/build.go, then run 'go generate internal/platform'.\n\n// X 0.0.2 — src/internal/platform/zosarch.x\nmodule platform\n\n// list is the list of all valid GOOS/GOARCH combinations,\n// including known-broken ports.\nexport let list: [OSArch] = [\n"
