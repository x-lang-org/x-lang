// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testplugin/plugin_test.go
module plugin_test

import bytes
import cmd.cgo.internal.cgotest
import context
import flag
import fmt
import internal.platform
import internal.testenv
import log
import os
import os.exec
import path.filepath
import runtime
import strings
import testing
import time

let mutable global_skip = function(t: &testing::T) {
}

let gcflags: string = os::getenv("GO_GCFLAGS")

let mutable goroot: string = ""

export function test_main(m: &testing::M) {
    flag::parse()
    log::set_flags(log::LSHORTFILE)
    os::exit(test_main_inner(m))
}

// tmp_dir is used to cleanup logged commands -- s/tmpDir/$TMPDIR/
let mutable tmp_dir: string = ""

// pretty_printf prints lines with tmpDir sanitized.
function pretty_printf(format: string, args: [any]...) {
    let mutable s = fmt::sprintf(format, args...)
    if tmp_dir != "" {
        s = strings::replace_all(s, tmp_dir, "$TMPDIR")
    }
    fmt::print(s)
}

function test_main_inner(mutable m: &testing::M) -> integer {
    if testing::short() and testenv::builder() == "" {
        global_skip = function(mutable t: &testing::T) {
            t.common.skip("short mode and $GO_BUILDER_NAME not set")
        }
        return m.run()
    }
    if not platform::build_mode_supported(runtime::COMPILER, "plugin", runtime::GOOS, runtime::GOARCH) {
        global_skip = function(mutable t: &testing::T) {
            t.common.skip("plugin build mode not supported")
        }
        return m.run()
    }
    if not testenv::has_cgo() {
        global_skip = function(mutable t: &testing::T) {
            t.common.skip("cgo not supported")
        }
        return m.run()
    }
    let (cwd, mutable err) = os::getwd()
    if err != nil {
        log::fatal(err)
    }
    goroot = filepath::join(cwd, "../../../../..")
    let mutable gopath: string = ""
    (gopath, err) = os::mkdir_temp("", "plugin_test")
    if err != nil {
        log::panic(err)
    }
    defer os::remove_all(gopath)
    tmp_dir = gopath
    fmt::printf("TMPDIR=%s\n", tmp_dir)
    let mod_root = filepath::join(gopath, "src", "testplugin")
    let alt_root = filepath::join(gopath, "alt", "src", "testplugin")
    for (src_root, dst_root) in { "testdata": mod_root, filepath::join("altpath", "testdata"): alt_root } {
        {
            let err = cgotest::overlay_dir(dst_root, src_root)
            if err != nil {
                log::panic(err)
            }
        }
        pretty_printf("mkdir -p %s\n", dst_root)
        pretty_printf("rsync -a %s/ %s\n", src_root, dst_root)
        {
            let err = os::write_file(filepath::join(dst_root, "go.mod"), "module testplugin\n" as [byte], 0o666)
            if err != nil {
                log::panic(err)
            }
        }
        pretty_printf("echo 'module testplugin' > %s/go.mod\n", dst_root)
    }
    os::setenv("GOPATH", filepath::join(gopath, "alt"))
    {
        let err = os::chdir(alt_root)
        if err != nil {
            log::panic(err)
        } else {
            pretty_printf("cd %s\n", alt_root)
        }
    }
    os::setenv("PWD", alt_root)
    go_cmd(nil, "build", "-buildmode=plugin", "-o", filepath::join(mod_root, "plugin-mismatch.so"), "./plugin-mismatch")
    os::setenv("GOPATH", gopath)
    {
        let err = os::chdir(mod_root)
        if err != nil {
            log::panic(err)
        } else {
            pretty_printf("cd %s\n", mod_root)
        }
    }
    os::setenv("PWD", mod_root)
    os::setenv("LD_LIBRARY_PATH", mod_root)
    go_cmd(nil, "build", "-buildmode=plugin", "./plugin1")
    go_cmd(nil, "build", "-buildmode=plugin", "./plugin2")
    let mutable so: [byte] = nil
    (so, err) = os::read_file("plugin2.so")
    if err != nil {
        log::panic(err)
    }
    {
        let err = os::write_file("plugin2-dup.so", so, 0o444)
        if err != nil {
            log::panic(err)
        }
    }
    pretty_printf("cp plugin2.so plugin2-dup.so\n")
    go_cmd(nil, "build", "-buildmode=plugin", "-o=sub/plugin1.so", "./sub/plugin1")
    go_cmd(nil, "build", "-buildmode=plugin", "-o=unnamed1.so", "./unnamed1/main.go")
    go_cmd(nil, "build", "-buildmode=plugin", "-o=unnamed2.so", "./unnamed2/main.go")
    go_cmd(nil, "build", "-o", "host.exe", "./host")
    return m.run()
}

function go_cmd(mutable t: &testing::T, op: string, args: [string]...) -> string {
    if t != nil {
        t.common.helper()
    }
    let mutable flags: [string] = nil
    if op != "tool" {
        flags = ["-gcflags", gcflags]
    }
    return run(t, filepath::join(goroot, "bin", "go"), [op].extend(flags).extend(args)...)
}

// escape converts a string to something suitable for a shell command line.
function escape(mutable s: string) -> string {
    s = strings::replace_all(s, "\\", "\\\\")
    s = strings::replace_all(s, "'", "\\'")
    if s == "" or strings::contains_any(s, "\\ ;#*&$~?!|[]()<>{}`") {
        s = "'" + s + "'"
    }
    return s
}

// as_command_line renders cmd as something that could be copy-and-pasted into a command line
function as_command_line(cwd: string, cmd: &exec::Cmd) -> string {
    let mutable s = "("
    if cmd.dir != "" and cmd.dir != cwd {
        s += "cd" + escape(cmd.dir) + ";"
    }
    for e in cmd.env {
        if not strings::has_prefix(e, "PATH=") and not strings::has_prefix(e, "HOME=") and not strings::has_prefix(e, "USER=") and not strings::has_prefix(e, "SHELL=") {
            s += " "
            s += escape(e)
        }
    }
    for e in os::environ() {
        if strings::has_prefix(e, "PWD=") or strings::has_prefix(e, "GOPATH=") or strings::has_prefix(e, "LD_LIBRARY_PATH=") {
            s += " "
            s += escape(e)
        }
    }
    for a in cmd.args {
        s += " "
        s += escape(a)
    }
    s += " )"
    return s
}

function run(mutable t: &testing::T, bin: string, args: [string]...) -> string {
    let mutable cmd = exec::command(bin, args...)
    let cmd_line = as_command_line(".", cmd)
    pretty_printf("%s\n", cmd_line)
    cmd.stderr = &strings::Builder {}
    let (out, err) = cmd.output()
    if err != nil {
        if t == nil {
            log::panicf("%#q: %v\n%s", cmd, err, cmd.stderr)
        } else {
            t.common.helper()
            t.common.fatalf("%#q: %v\n%s", cmd, err, cmd.stderr)
        }
    }
    return bytes::trim_space(out) as string
}

export function test_dwarf_sections(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "run", "./checkdwarf/main.go", "plugin2.so", "plugin2.UnexportedNameReuse")
    go_cmd(t, "run", "./checkdwarf/main.go", "./host.exe", "main.main")
}

export function test_build_id(mutable t: &testing::T) {
    global_skip(t)
    let b = go_cmd(t, "tool", "buildid", "plugin1.so")
    if b.length() == 0 {
        t.common.errorf("build id not found")
    }
}

export function test_run_host(t: &testing::T) {
    global_skip(t)
    run(t, "./host.exe")
}

export function test_unique_types_and_itabs(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "./iface_a")
    go_cmd(t, "build", "-buildmode=plugin", "./iface_b")
    go_cmd(t, "build", "-o", "iface.exe", "./iface")
    run(t, "./iface.exe")
}

export function test_issue18676(mutable t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "plugin.so", "./issue18676/plugin.go")
    go_cmd(t, "build", "-o", "issue18676.exe", "./issue18676/main.go")
    let (ctx, cancel) = context::with_timeout(context::background(), 10 * time::SECOND)
    defer cancel()
    let mutable cmd = exec::command_context(ctx, "./issue18676.exe")
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%#q: %v\n%s", cmd, err, out)
    }
}

export function test_issue19534(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-gcflags=-p=issue.19534", "-ldflags=-pluginpath=issue.19534", "-o", "plugin.so", "./issue19534/plugin.go")
    go_cmd(t, "build", "-o", "issue19534.exe", "./issue19534/main.go")
    run(t, "./issue19534.exe")
}

export function test_issue18584(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "plugin.so", "./issue18584/plugin.go")
    go_cmd(t, "build", "-o", "issue18584.exe", "./issue18584/main.go")
    run(t, "./issue18584.exe")
}

export function test_issue19418(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-ldflags=-X main.Val=linkstr", "-o", "plugin.so", "./issue19418/plugin.go")
    go_cmd(t, "build", "-o", "issue19418.exe", "./issue19418/main.go")
    run(t, "./issue19418.exe")
}

export function test_issue19529(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "plugin.so", "./issue19529/plugin.go")
}

export function test_issue22175(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue22175_plugin1.so", "./issue22175/plugin1.go")
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue22175_plugin2.so", "./issue22175/plugin2.go")
    go_cmd(t, "build", "-o", "issue22175.exe", "./issue22175/main.go")
    run(t, "./issue22175.exe")
}

export function test_issue22295(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue.22295.so", "./issue22295.pkg")
    go_cmd(t, "build", "-o", "issue22295.exe", "./issue22295.pkg/main.go")
    run(t, "./issue22295.exe")
}

export function test_issue24351(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue24351.so", "./issue24351/plugin.go")
    go_cmd(t, "build", "-o", "issue24351.exe", "./issue24351/main.go")
    run(t, "./issue24351.exe")
}

export function test_issue25756(mutable t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "life.so", "./issue25756/plugin")
    go_cmd(t, "build", "-o", "issue25756.exe", "./issue25756/main.go")
    {
        let mutable n = 20
        while n > 0 {
            t.run(fmt::sprint(n), function(mutable t: &testing::T) {
                t.parallel()
                run(t, "./issue25756.exe")
            })
            n -= 1
        }
    }
}

// Test with main using -buildmode=pie with plugin for issue #43228
export function test_issue25756pie(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "life.so", "./issue25756/plugin")
    go_cmd(t, "build", "-buildmode=pie", "-o", "issue25756pie.exe", "./issue25756/main.go")
    run(t, "./issue25756pie.exe")
}

export function test_method(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "plugin.so", "./method/plugin.go")
    go_cmd(t, "build", "-o", "method.exe", "./method/main.go")
    run(t, "./method.exe")
}

export function test_method2(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "method2.so", "./method2/plugin.go")
    go_cmd(t, "build", "-o", "method2.exe", "./method2/main.go")
    run(t, "./method2.exe")
}

export function test_method3(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "method3.so", "./method3/plugin.go")
    go_cmd(t, "build", "-o", "method3.exe", "./method3/main.go")
    run(t, "./method3.exe")
}

export function test_issue44956(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue44956p1.so", "./issue44956/plugin1.go")
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue44956p2.so", "./issue44956/plugin2.go")
    go_cmd(t, "build", "-o", "issue44956.exe", "./issue44956/main.go")
    run(t, "./issue44956.exe")
}

export function test_issue52937(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue52937.so", "./issue52937/main.go")
}

export function test_issue53989(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue53989.so", "./issue53989/plugin.go")
    go_cmd(t, "build", "-o", "issue53989.exe", "./issue53989/main.go")
    run(t, "./issue53989.exe")
}

export function test_fork_exec(mutable t: &testing::T) {
    global_skip(t)
    t.parallel()
    go_cmd(t, "build", "-o", "forkexec.exe", "./forkexec/main.go")
    {
        let mutable i = 0
        while i < 100 {
            let mutable cmd = testenv::command(t, "./forkexec.exe", "1")
            let err = cmd.run()
            if err != nil {
                {
                    let (ee, ok) = try_as<&exec::ExitError>(err)
                    if ok and ee.stderr.length() > 0 {
                        t.common.logf("stderr:\n%s", ee.stderr)
                    }
                }
                t.common.errorf("running command failed: %v", err)
                break
            }
            i += 1
        }
    }
}

export function test_symbol_name_mangle(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "mangle.so", "./mangle/plugin.go")
}

export function test_issue62430(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue62430.so", "./issue62430/plugin.go")
    go_cmd(t, "build", "-o", "issue62430.exe", "./issue62430/main.go")
    run(t, "./issue62430.exe")
}

export function test_text_section_split(mutable t: &testing::T) {
    global_skip(t)
    if runtime::GOOS != "darwin" or runtime::GOARCH != "arm64" {
        t.common.skipf("text section splitting is not done in %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    go_cmd(nil, "build", "-ldflags=-debugtextsize=262144", "-o", "host-split.exe", "./host")
    run(t, "./host-split.exe")
    let syms = go_cmd(nil, "tool", "nm", "host-split.exe")
    if not strings::contains(syms, "runtime.text.1") {
        t.common.errorf("runtime.text.1 not found, text section not split?")
    }
}

export function test_issue67976(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue67976.so", "./issue67976/plugin.go")
}

export function test_issue75102(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-gcflags=all=-N -l", "-buildmode=plugin", "-o", "issue75102.so", "./issue75102/plugin.go")
    go_cmd(t, "build", "-o", "issue75102.exe", "./issue75102/main.go")
    run(t, "./issue75102.exe")
}

export function test_issue81303(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue81303p1.so", "./issue81303/plugin1.go")
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue81303p2.so", "./issue81303/plugin2.go")
    go_cmd(t, "build", "-buildmode=plugin", "-o", "issue81303p3.so", "./issue81303/plugin3.go")
    go_cmd(t, "build", "-o", "issue81303.exe", "./issue81303/main.go")
    run(t, "./issue81303.exe")
}
