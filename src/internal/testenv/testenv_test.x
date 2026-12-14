// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/testenv/testenv_test.go
module testenv_test

import internal.platform
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

export function test_go_tool_location(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mutable exe_suffix: string = ""
    if runtime::GOOS == "windows" {
        exe_suffix = ".exe"
    }
    let rel_want = "../../../bin/go" + exe_suffix
    let (abs_want, mutable err) = filepath::abs(rel_want)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable want_info: os::FileInfo = nil
    (want_info, err) = os::stat(abs_want)
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("found go tool at %q (%q)", rel_want, abs_want)
    let mutable go_tool: string = ""
    (go_tool, err) = testenv::go_tool()
    if err != nil {
        t.common.fatalf("testenv.GoTool(): %v", err)
    }
    t.common.logf("testenv.GoTool() = %q", go_tool)
    let mutable got_info: os::FileInfo = nil
    (got_info, err) = os::stat(go_tool)
    if err != nil {
        t.common.fatal(err)
    }
    if not os::same_file(want_info, got_info) {
        t.common.fatalf("%q is not the same file as %q", abs_want, go_tool)
    }
}

export function test_has_go_build(mutable t: &testing::T) {
    if not testenv::has_go_build() {
        when runtime::GOOS is {
            "js" | "wasip1" => {
                t.common.logf("HasGoBuild is false on %s", runtime::GOOS)
                return
            }
        }
        let b = testenv::builder()
        if b == "" {
            t.common.skipf("skipping: 'go build' unavailable")
        }
        when runtime::GOOS is {
            "ios" => {
                if is_corellium_builder(b) {
                } else {
                    t.common.logf("HasGoBuild is false on %s", b)
                    return
                }
            }
            "android" => {
                if is_emulated_builder(b) and platform::must_link_external(runtime::GOOS, runtime::GOARCH, false) {
                    t.common.logf("HasGoBuild is false on %s", b)
                    return
                }
            }
        }
        if strings::contains(b, "-noopt") or strings::contains(b, "-spectre") {
            t.common.logf("HasGoBuild is false on %s", b)
            return
        }
        t.common.fatalf("HasGoBuild unexpectedly false on %s", b)
    }
    t.common.logf("HasGoBuild is true; checking consistency with other functions")
    let mutable has_exec = false
    let mutable has_exec_go = false
    t.run("MustHaveExec", function(t: &testing::T) {
        testenv::must_have_exec(t)
        has_exec = true
    })
    t.run("MustHaveExecPath", function(t: &testing::T) {
        testenv::must_have_exec_path(t, "go")
        has_exec_go = true
    })
    if not has_exec {
        t.common.errorf("MustHaveExec(t) skipped unexpectedly")
    }
    if not has_exec_go {
        t.common.errorf("MustHaveExecPath(t, \"go\") skipped unexpectedly")
    }
    let dir = t.common.temp_dir()
    let main_go = filepath::join(dir, "main.go")
    {
        let err = os::write_file(main_go, "package main\nfunc main() {}\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, "go", "build", "-o", os::DEV_NULL, main_go)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%v: %v\n%s", cmd, err, out)
    }
}

export function test_must_have_exec(mutable t: &testing::T) {
    let mutable has_exec = false
    t.run("MustHaveExec", function(mutable t: &testing::T) {
        testenv::must_have_exec(t)
        t.common.logf("MustHaveExec did not skip")
        has_exec = true
    })
    when runtime::GOOS is {
        "js" | "wasip1" => {
            if has_exec {
                t.common.errorf("expected MustHaveExec to skip on %v", runtime::GOOS)
            }
        }
        "ios" => {
            {
                let b = testenv::builder()
                if is_corellium_builder(b) and not has_exec {
                    t.common.errorf("expected MustHaveExec not to skip on %v", b)
                }
            }
        }
        _ => {
            {
                let b = testenv::builder()
                if b != "" and not has_exec {
                    t.common.errorf("expected MustHaveExec not to skip on %v", b)
                }
            }
        }
    }
}

export function test_clean_cmd_env_pwd(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.common.skipf("PWD is not used on %s", runtime::GOOS)
        }
    }
    let dir = t.common.temp_dir()
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "help")
    cmd.dir = dir
    cmd = testenv::clean_cmd_env(cmd)
    for env in cmd.env {
        if strings::has_prefix(env, "PWD=") {
            let pwd = strings::trim_prefix(env, "PWD=")
            if pwd != dir {
                t.common.errorf("unexpected PWD: want %s, got %s", dir, pwd)
            }
            return
        }
    }
    t.common.error("PWD not set in cmd.Env")
}

function is_corellium_builder(builder_name: string) -> boolean {
    return strings::has_suffix(builder_name, "-corellium") or strings::contains(builder_name, "_corellium")
}

function is_emulated_builder(builder_name: string) -> boolean {
    return strings::has_suffix(builder_name, "-emu") or strings::contains(builder_name, "_emu")
}
