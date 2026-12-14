// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/moddeps/moddeps_test.go
module moddeps_test

import bytes
import encoding.json
import fmt
import internal.testenv
import io
import io.fs
import os
import path.filepath
import slices
import sort
import strings
import sync
import testing
import "golang.org/x/mod/module" as module_val

// test_all_dependencies ensures dependencies of all
// modules in GOROOT are in a consistent state.
// In short mode, it does a limited quick check and stops there.
// In long mode, it also makes a copy of the entire GOROOT tree
// and requires network access to perform more thorough checks.
// Keep this distinction in mind when adding new checks.
// See issues 36852, 41409, and 43687.
// (Also see golang.org/issue/27348.)
export function test_all_dependencies(mutable t: &testing::T) {
    let go_bin = testenv::go_tool_path(t)
    for m in find_goroot_modules(t) {
        t.run(m.path + "(quick)", function(mutable t: &testing::T) {
            t.common.logf("module %s in directory %s", m.path, m.dir)
            if m.has_vendor {
                let mutable cmd = testenv::command(t, go_bin, "list", "-mod=vendor", "-deps", "./...")
                cmd.dir = m.dir
                cmd.env = cmd.environ().appending_all(["GO111MODULE=on", "GOWORK=off"])
                cmd.stderr = &strings::Builder {}
                let (_, err) = cmd.output()
                if err != nil {
                    t.common.errorf("%#q: %v\n%s", cmd, err, cmd.stderr)
                    t.common.logf("(Run 'go mod vendor' in %s to ensure that dependencies have been vendored.)", m.dir)
                }
                return
            }
            let mutable cmd = testenv::command(t, go_bin, "list", "-mod=readonly", "-m", "all")
            cmd.dir = m.dir
            cmd.env = cmd.environ().appending_all(["GO111MODULE=on", "GOWORK=off"])
            cmd.stderr = &strings::Builder {}
            let (out, err) = cmd.output()
            if err != nil {
                t.common.fatalf("%#q: %v\n%s", cmd, err, cmd.stderr)
            }
            if strings::trim_space(out as string) != m.path {
                t.common.errorf("%#q reported active modules other than %s:\n%s", cmd, m.path, out)
                t.common.logf("(Run 'go mod tidy' in %s to ensure that no extraneous dependencies were added, or 'go mod vendor' to copy in imported packages.)", m.dir)
            }
        })
    }
    if testing::short() {
        return
    }
    testenv::must_have_external_network(t)
    {
        let have_diff = function() -> boolean {
            let (mutable diff, mutable err) = testenv::command(t, "diff", "--recursive", "--unified", ".", ".").combined_output()
            if err != nil or diff.length() != 0 {
                return false
            }
            (diff, err) = testenv::command(t, "diff", "--recursive", "--unified", ".", "..").combined_output()
            if err == nil or diff.length() == 0 {
                return false
            }
            return true
        }()
        if not have_diff {
            t.common.skip("skipping because a diff command with support for --recursive and --unified flags is unavailable")
        }
    }
    let mutable modcache_env: [string] = nil
    {
        let (out, err) = testenv::command(t, go_bin, "env", "GOMODCACHE").output()
        if err != nil {
            t.common.fatalf("%s env GOMODCACHE: %v", go_bin, err)
        }
        let mutable modcache_ok = false
        {
            let gomodcache = bytes::trim_space(out) as string
            if gomodcache != "" {
                {
                    let (_, err) = os::stat(gomodcache)
                    if err == nil {
                        modcache_ok = true
                    }
                }
            }
        }
        if not modcache_ok {
            modcache_env = ["GOMODCACHE=" + t.common.temp_dir(), "GOFLAGS=" + os::getenv("GOFLAGS") + " -modcacherw"]
        }
    }
    let bundle_dir = t.common.temp_dir()
    let r = Runner { dir: filepath::join(testenv::goroot(t), "src/cmd"), env: os::environ().extend(modcache_env) }
    r.run(t, go_bin, "build", "-mod=readonly", "-o", bundle_dir, "golang.org/x/tools/cmd/bundle")
    let mutable goroot_copy_dir: string = ""
    for m in find_goroot_modules(t) {
        if goroot_copy_dir == "" {
            goroot_copy_dir = make_goroot_copy(t)
        }
        t.run(m.path + "(thorough)", function(mutable t: &testing::T) {
            t.common.logf("module %s in directory %s", m.path, m.dir)
            defer function() {
                if t.common.failed() {
                    goroot_copy_dir = ""
                }
            }()
            let (rel, mutable err) = filepath::rel(testenv::goroot(t), m.dir)
            if err != nil {
                t.common.fatalf("filepath.Rel(%q, %q): %v", testenv::goroot(t), m.dir, err)
            }
            let r = Runner { dir: filepath::join(goroot_copy_dir, rel), env: os::environ().extend(modcache_env).appending_all(["GOROOT=" + goroot_copy_dir, "PATH=" + filepath::join(goroot_copy_dir, "bin") + (filepath::LIST_SEPARATOR as string) + bundle_dir + (filepath::LIST_SEPARATOR as string) + os::getenv("PATH"), "GOWORK=off"]) }
            let go_bin_copy = filepath::join(goroot_copy_dir, "bin", "go")
            r.run(t, go_bin_copy, "mod", "tidy")
            r.run(t, go_bin_copy, "mod", "verify")
            r.run(t, go_bin_copy, "mod", "vendor")
            let pkgs = package_pattern(m.path)
            r.run(t, go_bin_copy, "generate", "-run=^//go:generate bundle ", pkgs)
            let mutable advice = "$ cd " + m.dir + "\n" + "$ go mod tidy                               # to remove extraneous dependencies\n" + "$ go mod vendor                             # to vendor dependencies\n" + "$ go generate -run=bundle " + pkgs + "               # to regenerate bundled packages\n"
            if m.path == "std" {
                r.run(t, go_bin_copy, "generate", "syscall", "internal/syscall/...")
                advice += "$ go generate syscall internal/syscall/...  # to regenerate syscall packages\n"
            }
            let mutable diff: [byte] = nil
            (diff, err) = testenv::command(t, "diff", "--recursive", "--unified", r.dir, m.dir).combined_output()
            if err != nil or diff.length() != 0 {
                t.common.errorf("Module %s in %s is not tidy (-want +got):\n\n%s\nTo fix it, run:\n\n%s\n(If module %[1]s is definitely tidy, this could mean\nthere's a problem in the go or bundle command.)", m.path, m.dir, diff, advice)
            }
        })
    }
}

// package_pattern returns a package pattern that matches all packages
// in the module modulePath, and ideally as few others as possible.
function package_pattern(module_path: string) -> string {
    if module_path == "std" {
        return "std"
    }
    return module_path + "/..."
}

// make_goroot_copy makes a temporary copy of the current GOROOT tree.
// The goal is to allow the calling test t to safely mutate a GOROOT
// copy without also modifying the original GOROOT.
// It copies the entire tree as is, with the exception of the GOROOT/.git
// directory, which is skipped, and the GOROOT/{bin,pkg} directories,
// which are symlinked. This is done for speed, since a GOROOT tree is
// functional without being in a Git repository, and bin and pkg are
// deemed safe to share for the purpose of the TestAllDependencies test.
function make_goroot_copy(mutable t: &testing::T) -> string {
    t.common.helper()
    let goroot_copy_dir = t.common.temp_dir()
    let err = filepath::walk(testenv::goroot(t), function(src: string, mutable info: os::FileInfo, mutable err: Error) -> Error {
        if err != nil {
            return err
        }
        if info.is_dir() and src == filepath::join(testenv::goroot(t), ".git") {
            return filepath::skip_dir
        }
        let mutable rel: string = ""
        (rel, err) = filepath::rel(testenv::goroot(t), src)
        if err != nil {
            return fmt::errorf("filepath.Rel(%q, %q): %v", testenv::goroot(t), src, err)
        }
        let dst = filepath::join(goroot_copy_dir, rel)
        if info.is_dir() and (src == filepath::join(testenv::goroot(t), "bin") or src == filepath::join(testenv::goroot(t), "pkg")) {
            {
                let err = os::symlink(src, dst)
                if err == nil {
                    return filepath::skip_dir
                }
            }
        }
        let mutable perm = info.mode() & os::MODE_PERM
        if info.mode() & os::MODE_SYMLINK != 0 {
            (info, err) = os::stat(src)
            if err != nil {
                return err
            }
            perm = info.mode() & os::MODE_PERM
        }
        if info.is_dir() {
            return os::mkdir_all(dst, perm | 0o200)
        }
        let mutable s: &os::File = nil
        (s, err) = os::open(src)
        if err != nil {
            return err
        }
        defer s.close()
        let mutable d: &os::File = nil
        (d, err) = os::open_file(dst, os::O_WRONLY | os::O_CREATE | os::O_EXCL, perm)
        if err != nil {
            return err
        }
        (_, err) = io::copy(d, s)
        if err != nil {
            d.close()
            return err
        }
        return d.close()
    })
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("copied GOROOT from %s to %s", testenv::goroot(t), goroot_copy_dir)
    return goroot_copy_dir
}

struct Runner {
    export dir: string,
    export env: [string],
}

// Runner.run runs the command and requires that it succeeds.
function (r: Runner).run(mutable t: &testing::T, args: [string]...) {
    t.common.helper()
    let mutable cmd = testenv::command(t, args[0], args[1..]...)
    cmd.dir = r.dir
    cmd.env = slices::clip(r.env)
    if r.dir != "" {
        cmd.env = cmd.env.appending("PWD=" + r.dir)
    }
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.logf("> %s\n", strings::join(args, " "))
        t.common.fatalf("command failed: %s\n%s", err, out)
    }
}

// test_dependency_versions_consistent verifies that each module in GOROOT that
// requires a given external dependency requires the same version of that
// dependency.
// This property allows us to maintain a single release branch of each such
// dependency, minimizing the number of backports needed to pull in critical
// fixes. It also ensures that any bug detected and fixed in one GOROOT module
// (such as "std") is fixed in all other modules (such as "cmd") as well.
export function test_dependency_versions_consistent(mutable t: &testing::T) {
    // Collect the dependencies of all modules in GOROOT, indexed by module path.
    struct Requirement {
        export required: module_val::Version,
        export replacement: module_val::Version,
    }
    let mutable seen = ({string: {Requirement: [GorootModule]}})::new()
    for m in find_goroot_modules(t) {
        if not m.has_vendor {
            continue
        }
        let (vendor, err) = os::read_file(filepath::join(m.dir, "vendor", "modules.txt"))
        if err != nil {
            t.common.error(err)
            continue
        }
        for line in strings::split(strings::trim_space(vendor as string), "\n") {
            let parts = strings::fields(line)
            if parts.length() < 3 or parts[0] != "#" {
                continue
            }
            let mutable r = Requirement {}
            r.required.path = parts[1]
            r.required.version = parts[2]
            if parts.length() >= 5 and parts[3] == "=>" {
                r.replacement.path = parts[4]
                if module_val::check_path(r.replacement.path) != nil {
                    t.common.errorf("cannot check consistency for filesystem-local replacement in module %s (%s):\n%s", m.path, m.dir, line)
                }
                if parts.length() >= 6 {
                    r.replacement.version = parts[5]
                }
            }
            if seen[r.required.path] == nil {
                seen[r.required.path] = ({Requirement: [GorootModule]})::new()
            }
            seen[r.required.path][r] = seen[r.required.path][r].appending(m)
        }
    }
    for (path, versions) in seen {
        if versions.length() > 1 {
            t.common.errorf("Modules within GOROOT require different versions of %s.", path)
            for (r, mods) in versions {
                let mutable desc = &strings::Builder {}
                desc.write_string(r.required.version)
                if r.replacement.path != "" {
                    fmt::fprintf(desc, " => %s", r.replacement.path)
                    if r.replacement.version != "" {
                        fmt::fprintf(desc, " %s", r.replacement.version)
                    }
                }
                for m in mods {
                    t.common.logf("%s\trequires %v", m.path, desc)
                }
            }
        }
    }
}

struct GorootModule {
    export path: string,
    export dir: string,
    has_vendor: boolean,
}

// find_goroot_modules returns the list of modules found in the GOROOT source tree.
function find_goroot_modules(mutable t: &testing::T) -> [GorootModule] {
    t.common.helper()
    let go_bin = testenv::go_tool_path(t)
    goroot.once.do(function() {
        let mutable root = testenv::goroot(t)
        if not os::is_path_separator(root[root.length() - 1]) {
            root += filepath::SEPARATOR as string
        }
        goroot.err = filepath::walk_dir(root, function(path: string, info: fs::DirEntry, mutable err: Error) -> Error {
            if err != nil {
                return err
            }
            if info.is_dir() and path != root and (info.name() == "vendor" or info.name() == "testdata") {
                return filepath::skip_dir
            }
            if info.is_dir() and path == filepath::join(testenv::goroot(t), "pkg") {
                return filepath::skip_dir
            }
            if info.is_dir() and path != root and (strings::has_prefix(info.name(), "_") or strings::has_prefix(info.name(), ".")) {
                return filepath::skip_dir
            }
            if info.is_dir() or info.name() != "go.mod" {
                return nil
            }
            let dir = filepath::dir(path)
            let mutable cmd = testenv::command(t, go_bin, "list", "-json", "-m")
            cmd.dir = dir
            cmd.env = cmd.environ().appending_all(["GO111MODULE=on", "GOWORK=off"])
            cmd.stderr = &strings::Builder {}
            let mutable out: [byte] = nil
            (out, err) = cmd.output()
            if err != nil {
                return fmt::errorf("'go list -json -m' in %s: %w\n%s", dir, err, cmd.stderr)
            }
            let mutable m = GorootModule {}
            {
                let err = json::unmarshal(out, &m)
                if err != nil {
                    return fmt::errorf("decoding 'go list -json -m' in %s: %w", dir, err)
                }
            }
            if m.path == "" or m.dir == "" {
                return fmt::errorf("'go list -json -m' in %s failed to populate Path and/or Dir", dir)
            }
            {
                let (_, err) = os::stat(filepath::join(dir, "vendor"))
                if err == nil {
                    m.has_vendor = true
                }
            }
            goroot.modules = goroot.modules.appending(m)
            return nil
        })
        if goroot.err != nil {
            return
        }
        let known_goroot_modules: [string; 2] = ["std", "cmd"]
        let mutable seen = ({string: boolean})::new()
        for m in goroot.modules {
            seen[m.path] = true
        }
        for m in known_goroot_modules {
            if not seen[m] {
                goroot.err = fmt::errorf("findGorootModules didn't find the well-known module %q", m)
                break
            }
        }
        sort::slice(goroot.modules, function(i: integer, j: integer) -> boolean {
            return goroot.modules[i].dir < goroot.modules[j].dir
        })
    })
    if goroot.err != nil {
        t.common.fatal(goroot.err)
    }
    return goroot.modules
}

// goroot caches the list of modules found in the GOROOT source tree.
let mutable goroot = struct { once: sync::Once, modules: [GorootModule], err: Error } {}
