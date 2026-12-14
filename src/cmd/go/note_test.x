// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/note_test.go
module main_test

import internal.testenv
import runtime
import testing
import cmd.internal.buildid

export function test_note_reading(mutable t: &testing::T) {
    too_slow(t, "runs build")
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("hello.go", "package main; func main() { print(\"hello, world\\n\") }")
    const BUILD_ID = "TestNoteReading-Build-ID"
    tg.run("build", "-ldflags", "-buildid=" + BUILD_ID, "-o", tg.path("hello.exe"), tg.path("hello.go"))
    let (mutable id, mutable err) = buildid::read_file(tg.path("hello.exe"))
    if err != nil {
        t.common.fatalf("reading build ID from hello binary: %v", err)
    }
    if id != BUILD_ID {
        t.common.fatalf("buildID in hello binary = %q, want %q", id, BUILD_ID)
    }
    when {
        not testenv::has_cgo() => {
            t.common.skipf("skipping - no cgo, so assuming external linking not available")
        }
        runtime::GOOS == "plan9" => {
            t.common.skipf("skipping - external linking not supported")
        }
    }
    tg.run("build", "-ldflags", "-buildid=" + BUILD_ID + " -linkmode=external", "-o", tg.path("hello2.exe"), tg.path("hello.go"))
    (id, err) = buildid::read_file(tg.path("hello2.exe"))
    if err != nil {
        t.common.fatalf("reading build ID from hello binary (linkmode=external): %v", err)
    }
    if id != BUILD_ID {
        t.common.fatalf("buildID in hello binary = %q, want %q (linkmode=external)", id, BUILD_ID)
    }
    when runtime::GOOS is {
        "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" => {
            let mutable err = tg.do_run([
                "build", "-ldflags",
                "-buildid=" + BUILD_ID + " -linkmode=external -extldflags=-fuse-ld=gold", "-o",
                tg.path("hello3.exe"), tg.path("hello.go")
            ])
            if err != nil {
                if tg.grep_count_both("(invalid linker|gold|cannot find [‘']ld[’'])") > 0 {
                    t.common.log("skipping gold test")
                    break
                }
                t.common.fatalf("building hello binary: %v", err)
            }
            (id, err) = buildid::read_file(tg.path("hello3.exe"))
            if err != nil {
                t.common.fatalf("reading build ID from hello binary (linkmode=external -extldflags=-fuse-ld=gold): %v", err)
            }
            if id != BUILD_ID {
                t.common.fatalf("buildID in hello binary = %q, want %q (linkmode=external -extldflags=-fuse-ld=gold)", id, BUILD_ID)
            }
        }
    }
}
