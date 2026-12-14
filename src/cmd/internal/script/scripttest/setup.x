// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package scripttest adapts the script engine for use in tests.

// Translated from go1.27.5 src/cmd/internal/script/scripttest/setup.go
module scripttest

import errors
import internal.testenv
import io
import io.fs
import os
import path.filepath
import runtime
import strings
import sync
import testing

// setup_test_go_root sets up a temporary GOROOT for use with script test
// execution. It copies the existing goroot bin and pkg dirs using
// symlinks (if possible) or raw copying. Return value is the path to
// the newly created testgoroot dir.
export function setup_test_go_root(mutable t: &testing::T, tmpdir: string, goroot: string) -> string {
    let must_mkdir = function(path: string) {
        {
            let err = os::mkdir_all(path, 0o777)
            if err != nil {
                t.common.fatalf("SetupTestGoRoot mkdir %s failed: %v", path, err)
            }
        }
    }
    let replicate_dir = function(srcdir: string, dstdir: string) {
        let (files, err) = os::read_dir(srcdir)
        if err != nil {
            t.common.fatalf("inspecting %s: %v", srcdir, err)
        }
        for file in files {
            let fn = file.name()
            link_or_copy(t, filepath::join(srcdir, fn), filepath::join(dstdir, fn))
        }
    }
    find_tool_once.do(function() {
        find_tool_sub(t)
    })
    if toolsub == "" {
        t.common.fatal("failed to find toolsub")
    }
    let tomake = ["bin", "src", "pkg", filepath::join("pkg", "include"), toolsub]
    let mutable made = []
    let tgr = filepath::join(tmpdir, "testgoroot")
    must_mkdir(tgr)
    for targ in tomake {
        let path = filepath::join(tgr, targ)
        must_mkdir(path)
        made = made.appending(path)
    }
    replicate_dir(filepath::join(goroot, "bin"), made[0])
    replicate_dir(filepath::join(goroot, "src"), made[1])
    replicate_dir(filepath::join(goroot, "pkg", "include"), made[3])
    replicate_dir(filepath::join(goroot, toolsub), made[4])
    return tgr
}

// replace_go_tool_in_test_go_root replaces the go tool binary toolname with
// an alternate executable newtoolpath within a test GOROOT directory
// previously created by SetupTestGoRoot.
export function replace_go_tool_in_test_go_root(mutable t: &testing::T, testgoroot: string, toolname: string, newtoolpath: string) {
    find_tool_once.do(function() {
        find_tool_sub(t)
    })
    if toolsub == "" {
        t.common.fatal("failed to find toolsub")
    }
    let mutable exename = toolname
    if runtime::GOOS == "windows" {
        exename += ".exe"
    }
    let toolpath = filepath::join(testgoroot, toolsub, exename)
    {
        let err = os::remove(toolpath)
        if err != nil and not errors::is(err, fs::err_not_exist) {
            t.common.fatalf("removing %s: %v", toolpath, err)
        }
    }
    link_or_copy(t, newtoolpath, toolpath)
}

// toolsub is the tool subdirectory underneath GOROOT.
let mutable toolsub: string = ""

// find_tool_once runs findToolSub only once.
let mutable find_tool_once = sync::Once {}

// find_tool_sub sets toolsub to the value used by the current go command.
function find_tool_sub(mutable t: &testing::T) {
    let mutable gocmd = testenv::command(t, testenv::go_tool_path(t), "env", "GOHOSTARCH")
    gocmd = testenv::clean_cmd_env(gocmd)
    let (go_host_arch_bytes, err) = gocmd.combined_output()
    if err != nil {
        t.common.fatalf("%s failed: %v\n%s", gocmd, err, go_host_arch_bytes)
    }
    let go_host_arch = strings::trim_space(go_host_arch_bytes as string)
    toolsub = filepath::join("pkg", "tool", runtime::GOOS + "_" + go_host_arch)
}

// link_or_copy creates a link to src at dst, or if the symlink fails
// (platform doesn't support) then copies src to dst.
function link_or_copy(mutable t: &testing::T, src: string, dst: string) {
    let mutable err = os::symlink(src, dst)
    if err == nil {
        return
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = os::stat(src)
    if err != nil {
        t.common.fatalf("copying %s to %s: %v", src, dst, err)
    }
    if fi.is_dir() {
        {
            let err = os::copy_fs(dst, os::dir_fs(src))
            if err != nil {
                t.common.fatalf("copying %s to %s: %v", src, dst, err)
            }
        }
        return
    }
    let mutable srcf: &os::File = nil
    (srcf, err) = os::open(src)
    if err != nil {
        t.common.fatalf("copying %s to %s: %v", src, dst, err)
    }
    defer srcf.close()
    let perm = os::O_WRONLY | os::O_CREATE | os::O_EXCL
    let mutable dstf: &os::File = nil
    (dstf, err) = os::open_file(dst, perm, 0o777)
    if err != nil {
        t.common.fatalf("copying %s to %s: %v", src, dst, err)
    }
    (_, err) = io::copy(dstf, srcf)
    {
        let close_err = dstf.close()
        if err == nil {
            err = close_err
        }
    }
    if err != nil {
        t.common.fatalf("copying %s to %s: %v", src, dst, err)
    }
}
