// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains tests applied to the archives before they are written.

// Translated from go1.27.5 src/cmd/distpack/test.go
module main

import bytes
import fmt
import log
import os
import path
import path.filepath
import strings

struct TestRule {
    name: string,
    goos: string,
    exclude: boolean,
}

let src_rules: [TestRule] = [
    TestRule { name: "go/VERSION" }, TestRule { name: "go/src/cmd/go/main.go" },
    TestRule { name: "go/src/bytes/bytes.go" },
    TestRule { name: "**/.DS_Store", exclude: true },
    TestRule { name: "go/.git", exclude: true },
    TestRule { name: "go/.gitattributes", exclude: true },
    TestRule { name: "go/.github", exclude: true }, TestRule { name: "go/.jj", exclude: true },
    TestRule { name: "go/VERSION.cache", exclude: true },
    TestRule { name: "go/bin/**", exclude: true },
    TestRule { name: "go/pkg/**", exclude: true },
    TestRule { name: "go/src/cmd/dist/dist", exclude: true },
    TestRule { name: "go/src/cmd/dist/dist.exe", exclude: true },
    TestRule { name: "go/src/internal/runtime/sys/zversion.go", exclude: true },
    TestRule { name: "go/src/time/tzdata/zzipdata.go", exclude: true }
]

let zip_rules: [TestRule] = [
    TestRule { name: "go/VERSION" }, TestRule { name: "go/src/cmd/go/main.go" },
    TestRule { name: "go/src/bytes/bytes.go" },
    TestRule { name: "**/.DS_Store", exclude: true },
    TestRule { name: "go/.git", exclude: true },
    TestRule { name: "go/.gitattributes", exclude: true },
    TestRule { name: "go/.github", exclude: true }, TestRule { name: "go/.jj", exclude: true },
    TestRule { name: "go/VERSION.cache", exclude: true },
    TestRule { name: "go/bin", exclude: true }, TestRule { name: "go/pkg", exclude: true },
    TestRule { name: "go/src/cmd/dist/dist", exclude: true },
    TestRule { name: "go/src/cmd/dist/dist.exe", exclude: true },
    TestRule { name: "go/bin/go", goos: "linux" },
    TestRule { name: "go/bin/go", goos: "darwin" },
    TestRule { name: "go/bin/go", goos: "windows", exclude: true },
    TestRule { name: "go/bin/go.exe", goos: "windows" },
    TestRule { name: "go/bin/gofmt", goos: "linux" },
    TestRule { name: "go/bin/gofmt", goos: "darwin" },
    TestRule { name: "go/bin/gofmt", goos: "windows", exclude: true },
    TestRule { name: "go/bin/gofmt.exe", goos: "windows" },
    TestRule { name: "go/pkg/tool/*/compile", goos: "linux" },
    TestRule { name: "go/pkg/tool/*/compile", goos: "darwin" },
    TestRule { name: "go/pkg/tool/*/compile", goos: "windows", exclude: true },
    TestRule { name: "go/pkg/tool/*/compile.exe", goos: "windows" },
    TestRule { name: "go/pkg/tool/*/pack", exclude: true },
    TestRule { name: "go/pkg/tool/*/pack.exe", exclude: true }
]

let mod_rules: [TestRule] = [
    TestRule { name: "golang.org/toolchain@*/VERSION" },
    TestRule { name: "golang.org/toolchain@*/src/cmd/go/main.go" },
    TestRule { name: "golang.org/toolchain@*/src/bytes/bytes.go" },
    TestRule { name: "golang.org/toolchain@*/lib/wasm/go_js_wasm_exec" },
    TestRule { name: "golang.org/toolchain@*/lib/wasm/go_wasip1_wasm_exec" },
    TestRule { name: "golang.org/toolchain@*/lib/wasm/wasm_exec.js" },
    TestRule { name: "golang.org/toolchain@*/lib/wasm/wasm_exec_node.js" },
    TestRule { name: "**/.DS_Store", exclude: true },
    TestRule { name: "golang.org/toolchain@*/.git", exclude: true },
    TestRule { name: "golang.org/toolchain@*/.gitattributes", exclude: true },
    TestRule { name: "golang.org/toolchain@*/.github", exclude: true },
    TestRule { name: "golang.org/toolchain@*/.jj", exclude: true },
    TestRule { name: "golang.org/toolchain@*/VERSION.cache", exclude: true },
    TestRule { name: "golang.org/toolchain@*/bin", exclude: true },
    TestRule { name: "golang.org/toolchain@*/pkg", exclude: true },
    TestRule { name: "golang.org/toolchain@*/src/cmd/dist/dist", exclude: true },
    TestRule { name: "golang.org/toolchain@*/src/cmd/dist/dist.exe", exclude: true },
    TestRule { name: "golang.org/toolchain@*/bin/go", goos: "linux" },
    TestRule { name: "golang.org/toolchain@*/bin/go", goos: "darwin" },
    TestRule { name: "golang.org/toolchain@*/bin/go", goos: "windows", exclude: true },
    TestRule { name: "golang.org/toolchain@*/bin/go.exe", goos: "windows" },
    TestRule { name: "golang.org/toolchain@*/bin/gofmt", goos: "linux" },
    TestRule { name: "golang.org/toolchain@*/bin/gofmt", goos: "darwin" },
    TestRule { name: "golang.org/toolchain@*/bin/gofmt", goos: "windows", exclude: true },
    TestRule { name: "golang.org/toolchain@*/bin/gofmt.exe", goos: "windows" },
    TestRule { name: "golang.org/toolchain@*/pkg/tool/*/compile", goos: "linux" },
    TestRule { name: "golang.org/toolchain@*/pkg/tool/*/compile", goos: "darwin" },
    TestRule { name: "golang.org/toolchain@*/pkg/tool/*/compile", goos: "windows", exclude: true },
    TestRule { name: "golang.org/toolchain@*/pkg/tool/*/compile.exe", goos: "windows" },
    TestRule { name: "golang.org/toolchain@*/pkg/tool/*/pack", exclude: true },
    TestRule { name: "golang.org/toolchain@*/pkg/tool/*/pack.exe", exclude: true },
    TestRule { name: "**/go.mod", exclude: true }, TestRule { name: "**/_go.mod" }
]

function test_src(a: &Archive) {
    test("source", a, src_rules)
    for f in a.files {
        if strings::has_prefix(path::base(f.name), "z") {
            let (data, err) = os::read_file(filepath::join(goroot, strings::trim_prefix(f.name, "go/")))
            if err != nil {
                log::fatalf("checking source archive: %v", err)
            }
            if strings::contains(data as string, "generated by go tool dist; DO NOT EDIT") {
                log::fatalf("unexpected source archive file: %s (generated by dist)", f.name)
            }
        }
    }
}

function test_zip(a: &Archive) {
    test("binary", a, zip_rules)
}

function test_mod(a: &Archive) {
    test("module", a, mod_rules)
}

function test(kind: string, a: &Archive, rules: [TestRule]) {
    let mutable ok = true
    let mutable have = ([boolean])::with_length(rules.length())
    for f in a.files {
        for (i, r) in rules {
            if r.goos != "" and r.goos != goos {
                continue
            }
            let (match, err) = amatch(r.name, f.name)
            if err != nil {
                log::fatal(err)
            }
            if match {
                if r.exclude {
                    ok = false
                    if not have[i] {
                        log::printf("unexpected %s archive file: %s", kind, f.name)
                        have[i] = true
                    }
                } else {
                    have[i] = true
                }
            }
        }
    }
    let mutable missing = false
    for (i, r) in rules {
        if r.goos != "" and r.goos != goos {
            continue
        }
        if not r.exclude and not have[i] {
            missing = true
            log::printf("missing %s archive file: %s", kind, r.name)
        }
    }
    if missing {
        ok = false
        let mutable buf = bytes::Buffer {}
        for f in a.files {
            fmt::fprintf(&buf, "\n\t%s", f.name)
        }
        log::printf("archive contents: %d files%s", a.files.length(), buf.bytes())
    }
    if not ok {
        log::fatalf("bad archive file")
    }
}
