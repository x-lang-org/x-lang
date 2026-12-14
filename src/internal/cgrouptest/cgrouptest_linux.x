// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cgrouptest provides best-effort helpers for running tests inside a
// cgroup.

// Translated from go1.27.5 src/internal/cgrouptest/cgrouptest_linux.go
module cgrouptest

import fmt
import internal.runtime.cgroup
import os
import path.filepath
import slices
import strconv
import strings
import syscall
import testing

export struct CgroupV2 {
    orig: string,
    path_field: string,
}

export function (c: &CgroupV2).path() -> string {
    return c.path_field
}

// Path to cpu.max.
export function (c: &CgroupV2).cpu_max_path() -> string {
    return filepath::join(c.path_field, "cpu.max")
}

// Set cpu.max. Pass -1 for quota to disable the limit.
export function (mutable c: &CgroupV2).set_cpu_max(quota: int64, period: int64) -> Error {
    let mutable q = "max"
    if quota >= 0 {
        q = strconv::format_int(quota, 10)
    }
    let buf = fmt::sprintf("%s %d", q, period)
    return os::write_file(c.cpu_max_path(), buf as [byte], 0)
}

// in_cgroup_v2 creates a new v2 cgroup, migrates the current process into it,
// and then calls fn. When fn returns, the current process is migrated back to
// the original cgroup and the new cgroup is destroyed.
// If a new cgroup cannot be created, the test is skipped.
// This must not be used in parallel tests, as it affects the entire process.
export function in_cgroup_v2(mutable t: &testing::T, fn: (&CgroupV2) -> unit) {
    let orig = find_current(t)
    let parent = find_owned_parent(t, orig)
    let (b, mutable err) = os::read_file(filepath::join(parent, "cgroup.subtree_control"))
    if err != nil {
        t.common.skipf("unable to read cgroup.subtree_control: %v", err)
    }
    if not slices::contains(strings::fields(b as string), "cpu") {
        t.common.skipf("Parent cgroup %s does not allow children to control cpu, only %q", parent, b as string)
    }
    let mutable path: string = ""
    (path, err) = os::mkdir_temp(parent, "go-cgrouptest")
    if err != nil {
        t.common.skipf("unable to create cgroup directory: %v", err)
    }
    defer function() {
        {
            let err = os::remove(path)
            if err != nil {
                t.common.errorf("Error removing cgroup directory: %v", err)
            }
        }
    }()
    migrate_to(t, path)
    defer migrate_to(t, orig)
    let c = &CgroupV2 { orig: orig, path_field: path }
    fn(c)
}

// Returns the filesystem path to the current cgroup the process is in.
function find_current(mutable t: &testing::T) -> string {
    let scratch: [byte; 65536] = ([byte; 65536])::zero()
    let buf = ([byte])::with_length(cgroup::PATH_SIZE)
    let (n, ver, err) = cgroup::find_cpu(buf, scratch[..])
    if err != nil {
        t.common.skipf("cgroup: unable to find current cgroup mount: %v", err)
    }
    if ver != cgroup::V2 {
        t.common.skipf("cgroup: running on cgroup v%d want v2", ver)
    }
    return buf[..<n] as string
}

// Returns a parent directory in which we can create our own cgroup subdirectory.
function find_owned_parent(mutable t: &testing::T, orig: string) -> string {
    let mutable stat = syscall::Stat_t {}
    let mutable err = syscall::stat(orig, &stat)
    if err != nil {
        t.common.fatalf("error stating orig cgroup: %v", err)
    }
    let uid = os::getuid()
    let mutable prev: string = ""
    let mutable cur = filepath::dir(orig)
    while cur != "/" {
        let mutable cur_stat = syscall::Stat_t {}
        err = syscall::stat(cur, &cur_stat)
        if err != nil {
            t.common.fatalf("error stating cgroup path: %v", err)
        }
        if cur_stat.uid as integer != uid or cur_stat.dev != stat.dev {
            break
        }
        prev = cur
        cur = filepath::dir(cur)
    }
    if prev == "" {
        t.common.skipf("No parent cgroup owned by UID %d", uid)
    }
    return prev
}

// Migrate the current process to the cgroup directory dst.
function migrate_to(mutable t: &testing::T, dst: string) {
    let pid = strconv::format_int(os::getpid() as int64, 10) as [byte]
    {
        let err = os::write_file(filepath::join(dst, "cgroup.procs"), pid, 0)
        if err != nil {
            t.common.skipf("Unable to migrate into %s: %v", dst, err)
        }
    }
}
