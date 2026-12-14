// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This program can be used as go_ios_$GOARCH_exec by the Go tool. It executes
// binaries on the iOS Simulator using the XCode toolchain.

// Translated from go1.27.5 misc/ios/go_ios_exec.go
module main

import fmt
import go.build
import log
import os
import os.exec
import path.filepath
import runtime
import strings
import syscall

const DEBUG = false

let mutable tmpdir: string = ""

let mutable dev_id: string = ""

let mutable app_id: string = ""

let mutable team_id: string = ""

let mutable bundle_id: string = ""

let mutable device_id: string = ""

// lock is a file lock to serialize iOS runs. It is global to avoid the
// garbage collector finalizing it, closing the file and releasing the
// lock prematurely.
let mutable lock: &os::File = nil

function main() {
    log::set_flags(0)
    log::set_prefix("go_ios_exec: ")
    if DEBUG {
        log::println(strings::join(os::args, " "))
    }
    if os::args.length() < 2 {
        log::fatal("usage: go_ios_exec a.out")
    }
    bundle_id = "golang.gotest"
    let (exit_code, err) = run_main()
    if err != nil {
        log::fatalf("%v\n", err)
    }
    os::exit(exit_code)
}

function run_main() -> (integer, Error) {
    let mutable err: Error = nil
    (tmpdir, err) = os::mkdir_temp("", "go_ios_exec_")
    if err != nil {
        return (1, err)
    }
    if not DEBUG {
        defer os::remove_all(tmpdir)
    }
    let appdir = filepath::join(tmpdir, "gotest.app")
    os::remove_all(appdir)
    {
        let err = assemble_app(appdir, os::args[1])
        if err != nil {
            return (1, err)
        }
    }
    let lock_name = filepath::join(os::temp_dir(), "go_ios_exec-" + device_id + ".lock")
    (lock, err) = os::open_file(lock_name, os::O_CREATE | os::O_RDONLY, 0o666)
    if err != nil {
        return (1, err)
    }
    {
        let err = syscall::flock(lock.fd() as integer, syscall::LOCK_EX)
        if err != nil {
            return (1, err)
        }
    }
    err = run_on_simulator(appdir)
    if err != nil {
        return (1, err)
    }
    return (0, nil)
}

function run_on_simulator(appdir: string) -> Error {
    {
        let err = install_simulator(appdir)
        if err != nil {
            return err
        }
    }
    return run_simulator(appdir, bundle_id, os::args[2..])
}

function assemble_app(appdir: string, bin: string) -> Error {
    {
        let err = os::mkdir_all(appdir, 0o755)
        if err != nil {
            return err
        }
    }
    {
        let err = cp(filepath::join(appdir, "gotest"), bin)
        if err != nil {
            return err
        }
    }
    let (pkgpath, err) = copy_local_data(appdir)
    if err != nil {
        return err
    }
    let entitlements_path = filepath::join(tmpdir, "Entitlements.plist")
    {
        let err = os::write_file(entitlements_path, entitlements_plist() as [byte], 0o744)
        if err != nil {
            return err
        }
    }
    {
        let err = os::write_file(filepath::join(appdir, "Info.plist"), info_plist(pkgpath) as [byte], 0o744)
        if err != nil {
            return err
        }
    }
    {
        let err = os::write_file(filepath::join(appdir, "ResourceRules.plist"), RESOURCE_RULES as [byte], 0o744)
        if err != nil {
            return err
        }
    }
    return nil
}

function install_simulator(appdir: string) -> Error {
    let mutable cmd = exec::command("xcrun", "simctl", "install", "booted", appdir)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            os::stderr.write(out)
            return fmt::errorf("xcrun simctl install booted %q: %v", appdir, err)
        }
    }
    return nil
}

function run_simulator(appdir: string, bundle_id: string, args: [string]) -> Error {
    let mutable xcrun_args = ["simctl", "spawn", "booted", appdir + "/gotest"]
    xcrun_args = xcrun_args.extend(args)
    let mutable cmd = exec::command("xcrun", xcrun_args...)
    (cmd.stdout, cmd.stderr) = (os::stdout, os::stderr)
    let err = cmd.run()
    if err != nil {
        return fmt::errorf("xcrun simctl launch booted %q: %v", bundle_id, err)
    }
    return nil
}

function copy_local_dir(dst: string, src: string) -> Error {
    {
        let err = os::mkdir(dst, 0o755)
        if err != nil {
            return err
        }
    }
    let (mutable d, mutable err) = os::open(src)
    if err != nil {
        return err
    }
    defer d.close()
    let mutable fi: [os::FileInfo] = nil
    (fi, err) = d.readdir(-1)
    if err != nil {
        return err
    }
    for f in fi {
        if f.is_dir() {
            if f.name() == "testdata" {
                {
                    let err = cp(dst, filepath::join(src, f.name()))
                    if err != nil {
                        return err
                    }
                }
            }
            continue
        }
        {
            let err = cp(dst, filepath::join(src, f.name()))
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function cp(dst: string, src: string) -> Error {
    let (out, err) = exec::command("cp", "-a", src, dst).combined_output()
    if err != nil {
        os::stderr.write(out)
    }
    return err
}

function copy_local_data(dstbase: string) -> (string, Error) {
    let mutable pkgpath: string = ""
    let mutable err: Error = nil
    let mutable cwd: string = ""
    (cwd, err) = os::getwd()
    if err != nil {
        return ("", err)
    }
    let mutable final_pkgpath: string = ""
    let mutable under_go_root: boolean = false
    (final_pkgpath, under_go_root, err) = subdir()
    if err != nil {
        return ("", err)
    }
    cwd = strings::trim_suffix(cwd, final_pkgpath)
    pkgpath = ""
    for element in strings::split_seq(final_pkgpath, filepath::SEPARATOR as string) {
        if DEBUG {
            log::printf("copying %s", pkgpath)
        }
        pkgpath = filepath::join(pkgpath, element)
        let dst = filepath::join(dstbase, pkgpath)
        let src = filepath::join(cwd, pkgpath)
        {
            let err = copy_local_dir(dst, src)
            if err != nil {
                return ("", err)
            }
        }
    }
    if under_go_root {
        let mutable err = cp(filepath::join(dstbase, pkgpath), filepath::join(cwd, "lib", "time", "zoneinfo.zip"))
        if err != nil {
            return ("", err)
        }
        let runtime_path = filepath::join(dstbase, "src", "runtime")
        {
            let err = os::mkdir_all(runtime_path, 0o755)
            if err != nil {
                return ("", err)
            }
        }
        err = cp(filepath::join(runtime_path, "textflag.h"), filepath::join(cwd, "src", "runtime", "textflag.h"))
        if err != nil {
            return ("", err)
        }
    }
    return (final_pkgpath, nil)
}

// subdir determines the package based on the current working directory,
// and returns the path to the package source relative to $GOROOT (or $GOPATH).
function subdir() -> (string, boolean, Error) {
    let mutable err: Error = nil
    let mutable cwd: string = ""
    (cwd, err) = os::getwd()
    if err != nil {
        return ("", false, err)
    }
    (cwd, err) = filepath::eval_symlinks(cwd)
    if err != nil {
        log::fatal(err)
    }
    let mutable goroot: string = ""
    (goroot, err) = filepath::eval_symlinks(runtime::goroot())
    if err != nil {
        return ("", false, err)
    }
    if strings::has_prefix(cwd, goroot) {
        let (subdir, err) = filepath::rel(goroot, cwd)
        if err != nil {
            return ("", false, err)
        }
        return (subdir, true, nil)
    }
    for p in filepath::split_list(build::default.gopath) {
        let (pabs, mutable err) = filepath::eval_symlinks(p)
        if err != nil {
            return ("", false, err)
        }
        if not strings::has_prefix(cwd, pabs) {
            continue
        }
        let mutable subdir: string = ""
        (subdir, err) = filepath::rel(pabs, cwd)
        if err == nil {
            return (subdir, false, nil)
        }
    }
    return ("", false, fmt::errorf("working directory %q is not in either GOROOT(%q) or GOPATH(%q)", cwd, runtime::goroot(), build::default.gopath))
}

function info_plist(pkgpath: string) -> string {
    return "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n<key>CFBundleName</key><string>golang.gotest</string>\n<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>\n<key>CFBundleExecutable</key><string>gotest</string>\n<key>CFBundleVersion</key><string>1.0</string>\n<key>CFBundleShortVersionString</key><string>1.0</string>\n<key>CFBundleIdentifier</key><string>" + bundle_id + "</string>\n<key>CFBundleResourceSpecification</key><string>ResourceRules.plist</string>\n<key>LSRequiresIPhoneOS</key><true/>\n<key>CFBundleDisplayName</key><string>gotest</string>\n<key>GoExecWrapperWorkingDirectory</key><string>" + pkgpath + "</string>\n</dict>\n</plist>\n"
}

function entitlements_plist() -> string {
    return "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n\t<key>keychain-access-groups</key>\n\t<array><string>" + app_id + "</string></array>\n\t<key>get-task-allow</key>\n\t<true/>\n\t<key>application-identifier</key>\n\t<string>" + app_id + "</string>\n\t<key>com.apple.developer.team-identifier</key>\n\t<string>" + team_id + "</string>\n</dict>\n</plist>\n"
}

const RESOURCE_RULES = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n\t<key>rules</key>\n\t<dict>\n\t\t<key>.*</key>\n\t\t<true/>\n\t\t<key>Info.plist</key>\n\t\t<dict>\n\t\t\t<key>omit</key>\n\t\t\t<true/>\n\t\t\t<key>weight</key>\n\t\t\t<integer>10</integer>\n\t\t</dict>\n\t\t<key>ResourceRules.plist</key>\n\t\t<dict>\n\t\t\t<key>omit</key>\n\t\t\t<true/>\n\t\t\t<key>weight</key>\n\t\t\t<integer>100</integer>\n\t\t</dict>\n\t</dict>\n</dict>\n</plist>\n"
