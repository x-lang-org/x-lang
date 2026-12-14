// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/filepath/path_windows_test.go
module filepath_test

import flag
import fmt
import internal.godebug
import internal.testenv
import io.fs
import os
import os.exec
import path.filepath
import runtime.debug
import slices
import strings
import testing

export function test_win_split_list_tests_are_valid(mutable t: &testing::T) {
    let comspec = os::getenv("ComSpec")
    if comspec == "" {
        t.common.fatal("%ComSpec% must be set")
    }
    for (ti, tt) in winsplitlisttests {
        test_win_split_list_test_is_valid(t, ti, tt, comspec)
    }
}

function test_win_split_list_test_is_valid(mutable t: &testing::T, ti: integer, tt: SplitListTest, comspec: string) {
    const CMDFILE = "printdir.cmd"
    const PERM: fs::FileMode = 0o700
    let tmp = t.common.temp_dir()
    for (i, d) in tt.result {
        if d == "" {
            continue
        }
        {
            let cd = filepath::clean(d)
            if filepath::volume_name(cd) != "" or cd[0] == '\\' or cd == ".." or (cd.length() >= 3 and cd[0..<3] == "..\\") {
                t.common.errorf("%d,%d: %#q refers outside working directory", ti, i, d)
                return
            }
        }
        let dd = filepath::join(tmp, d)
        {
            let (_, err) = os::stat(dd)
            if err == nil {
                t.common.errorf("%d,%d: %#q already exists", ti, i, d)
                return
            }
        }
        {
            let err = os::mkdir_all(dd, PERM)
            if err != nil {
                t.common.errorf("%d,%d: MkdirAll(%#q) failed: %v", ti, i, dd, err)
                return
            }
        }
        let fn = filepath::join(dd, CMDFILE)
        let data = ("@echo " + d + "\r\n") as [byte]
        {
            let err = os::write_file(fn, data, PERM)
            if err != nil {
                t.common.errorf("%d,%d: WriteFile(%#q) failed: %v", ti, i, fn, err)
                return
            }
        }
    }
    let system_root = os::getenv("SystemRoot")
    for (i, d) in tt.result {
        if d == "" {
            continue
        }
        let exp = (d + "\r\n") as [byte]
        let mutable cmd = &exec::Cmd {
            path: comspec,
            args: ["/c", CMDFILE],
            env: ["Path=" + system_root + "/System32;" + tt.list, "SystemRoot=" + system_root],
            dir: tmp,
        }
        let (out, mutable err) = cmd.combined_output()
        when {
            err != nil => {
                t.common.errorf("%d,%d: execution error %v\n%q", ti, i, err, out)
                return
            }
            not slices::equal(out, exp) => {
                t.common.errorf("%d,%d: expected %#q, got %#q", ti, i, exp, out)
                return
            }
            _ => {
                err = os::remove(filepath::join(tmp, d, CMDFILE))
                if err != nil {
                    t.common.fatalf("Remove test command failed: %v", err)
                }
            }
        }
    }
}

export function test_windows_eval_symlinks(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmp_dir = temp_dir_canonical(t)
    if tmp_dir.length() < 3 {
        t.common.fatalf("tmpDir path %q is too short", tmp_dir)
    }
    if tmp_dir[1] != ':' {
        t.common.fatalf("tmpDir path %q must have drive letter in it", tmp_dir)
    }
    let test = EvalSymlinksTest { path: "test/linkabswin", dest: tmp_dir[..<3] }
    let testdirs = eval_symlinks_test_dirs.appending(test)
    for d in testdirs {
        let mutable err: Error = nil
        let path = simple_join(tmp_dir, d.path)
        if d.dest == "" {
            err = os::mkdir(path, 0o755)
        } else {
            err = os::symlink(d.dest, path)
        }
        if err != nil {
            t.common.fatal(err)
        }
    }
    let path = simple_join(tmp_dir, test.path)
    test_eval_symlinks_inner(t, path, test.dest)
    test_eval_symlinks_after_chdir(t, path, ".", test.dest)
    test_eval_symlinks_after_chdir(t, path, filepath::volume_name(tmp_dir) + ".", test.dest)
    test_eval_symlinks_after_chdir(t, simple_join(tmp_dir, "test"), simple_join("..", test.path), test.dest)
    test_eval_symlinks_after_chdir(t, tmp_dir, test.path, test.dest)
}

// test_eval_symlinks_canonical_names verify that EvalSymlinks
// returns "canonical" path names on windows.
export function test_eval_symlinks_canonical_names(mutable t: &testing::T) {
    let ctmp = temp_dir_canonical(t)
    let dirs = ["test", "test/dir", "testing_long_dir", "TEST2"]
    for d in dirs {
        let dir = filepath::join(ctmp, d)
        let mutable err = os::mkdir(dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable cname: string = ""
        (cname, err) = filepath::eval_symlinks(dir)
        if err != nil {
            t.common.errorf("EvalSymlinks(%q) error: %v", dir, err)
            continue
        }
        if dir != cname {
            t.common.errorf("EvalSymlinks(%q) returns %q, but should return %q", dir, cname, dir)
            continue
        }
        let mutable test = strings::to_upper(dir)
        let mutable p: string = ""
        (p, err) = filepath::eval_symlinks(test)
        if err != nil {
            t.common.errorf("EvalSymlinks(%q) error: %v", test, err)
            continue
        }
        if p != cname {
            t.common.errorf("EvalSymlinks(%q) returns %q, but should return %q", test, p, cname)
            continue
        }
        test = strings::to_lower(dir)
        (p, err) = filepath::eval_symlinks(test)
        if err != nil {
            t.common.errorf("EvalSymlinks(%q) error: %v", test, err)
            continue
        }
        if p != cname {
            t.common.errorf("EvalSymlinks(%q) returns %q, but should return %q", test, p, cname)
            continue
        }
    }
}

// check_volume8dot3_setting runs "fsutil 8dot3name query c:" command
// (where c: is vol parameter) to discover "8dot3 name creation state".
// The state is combination of 2 flags. The global flag controls if it
// is per volume or global setting:
// 0 - Enable 8dot3 name creation on all volumes on the system
// 1 - Disable 8dot3 name creation on all volumes on the system
// 2 - Set 8dot3 name creation on a per volume basis
// 3 - Disable 8dot3 name creation on all volumes except the system volume
// If global flag is set to 2, then per-volume flag needs to be examined:
// 0 - Enable 8dot3 name creation on this volume
// 1 - Disable 8dot3 name creation on this volume
// checkVolume8dot3Setting verifies that "8dot3 name creation" flags
// are set to 2 and 0, if enabled parameter is true, or 2 and 1, if enabled
// is false. Otherwise checkVolume8dot3Setting returns error.
function check_volume8dot3_setting(vol: string, enabled: boolean) -> Error {
    let (out, _) = exec::command("fsutil", "8dot3name", "query", vol).combined_output()
    let mutable expected = "The registry state of NtfsDisable8dot3NameCreation is 2, the default (Volume level setting)"
    if not strings::contains(out as string, expected) {
        let expected_window10 = "The registry state is: 2 (Per volume setting - the default)"
        if not strings::contains(out as string, expected_window10) {
            return fmt::errorf("fsutil output should contain %q, but is %q", expected, out as string)
        }
    }
    expected = "Based on the above two settings, 8dot3 name creation is %s on %s"
    if enabled {
        expected = fmt::sprintf(expected, "enabled", vol)
    } else {
        expected = fmt::sprintf(expected, "disabled", vol)
    }
    if not strings::contains(out as string, expected) {
        return fmt::errorf("unexpected fsutil output: %q", out as string)
    }
    return nil
}

function set_volume8dot3_setting(vol: string, enabled: boolean) -> Error {
    let mutable cmd = ["fsutil", "8dot3name", "set", vol]
    if enabled {
        cmd = cmd.appending("0")
    } else {
        cmd = cmd.appending("1")
    }
    let (out, _) = exec::command(cmd[0], cmd[1..]...).combined_output()
    if out as string != "\r\nSuccessfully set 8dot3name behavior.\r\n" {
        let mutable expected_window10 = "Successfully %s 8dot3name generation on %s\r\n"
        if enabled {
            expected_window10 = fmt::sprintf(expected_window10, "enabled", vol)
        } else {
            expected_window10 = fmt::sprintf(expected_window10, "disabled", vol)
        }
        if out as string != expected_window10 {
            return fmt::errorf("%v command failed: %q", cmd, out as string)
        }
    }
    return nil
}

let run_fs_modify_tests = flag::bool("run_fs_modify_tests", false, "run tests which modify filesystem parameters")

// This test assumes registry state of NtfsDisable8dot3NameCreation is 2,
// the default (Volume level setting).
export function test_eval_symlinks_canonical_names_with8dot3_disabled(mutable t: &testing::T) {
    if not (*run_fs_modify_tests) {
        t.common.skip("skipping test that modifies file system setting; enable with -run_fs_modify_tests")
    }
    let temp_vol = filepath::volume_name(os::temp_dir())
    if temp_vol.length() != 2 {
        t.common.fatalf("unexpected temp volume name %q", temp_vol)
    }
    let mutable err = check_volume8dot3_setting(temp_vol, true)
    if err != nil {
        t.common.fatal(err)
    }
    err = set_volume8dot3_setting(temp_vol, false)
    if err != nil {
        t.common.fatal(err)
    }
    defer function() {
        let mutable err = set_volume8dot3_setting(temp_vol, true)
        if err != nil {
            t.common.fatal(err)
        }
        err = check_volume8dot3_setting(temp_vol, true)
        if err != nil {
            t.common.fatal(err)
        }
    }()
    err = check_volume8dot3_setting(temp_vol, false)
    if err != nil {
        t.common.fatal(err)
    }
    test_eval_symlinks_canonical_names(t)
}

export function test_to_norm(mutable t: &testing::T) {
    let stub_base = function(mutable path: string) -> (string, Error) {
        let vol = filepath::volume_name(path)
        path = path[vol.length()..]
        if strings::contains(path, "/") {
            return ("", fmt::errorf("invalid path is given to base: %s", vol + path))
        }
        if path == "" or path == "." or path == "\\" {
            return ("", fmt::errorf("invalid path is given to base: %s", vol + path))
        }
        let i = strings::last_index_byte(path, filepath::SEPARATOR)
        if i == path.length() - 1 {
            return ("", fmt::errorf("invalid path is given to base: %s", vol + path))
        }
        if i == -1 {
            return (strings::to_upper(path), nil)
        }
        return (strings::to_upper(path[i + 1..]), nil)
    }
    let tests: [struct { arg: string, want: string }] = [
        struct { arg: string, want: string } { arg: "", want: "" },
        struct { arg: string, want: string } { arg: ".", want: "." },
        struct { arg: string, want: string } { arg: "./foo/bar", want: "FOO\\BAR" },
        struct { arg: string, want: string } { arg: "/", want: "\\" },
        struct { arg: string, want: string } { arg: "/foo/bar", want: "\\FOO\\BAR" },
        struct { arg: string, want: string } { arg: "/foo/bar/baz/qux", want: "\\FOO\\BAR\\BAZ\\QUX" },
        struct { arg: string, want: string } { arg: "foo/bar", want: "FOO\\BAR" },
        struct { arg: string, want: string } { arg: "C:/foo/bar", want: "C:\\FOO\\BAR" },
        struct { arg: string, want: string } { arg: "C:foo/bar", want: "C:FOO\\BAR" },
        struct { arg: string, want: string } { arg: "c:/foo/bar", want: "C:\\FOO\\BAR" },
        struct { arg: string, want: string } { arg: "C:/foo/bar", want: "C:\\FOO\\BAR" },
        struct { arg: string, want: string } { arg: "C:/foo/bar/", want: "C:\\FOO\\BAR" },
        struct { arg: string, want: string } { arg: "C:\\foo\\bar", want: "C:\\FOO\\BAR" },
        struct { arg: string, want: string } { arg: "C:\\foo/bar\\", want: "C:\\FOO\\BAR" },
        struct { arg: string, want: string } { arg: "C:/ふー/バー", want: "C:\\ふー\\バー" }
    ]
    for test in tests {
        let mutable path: string = ""
        if test.arg != "" {
            path = filepath::clean(test.arg)
        }
        let (got, err) = filepath::to_norm(path, stub_base)
        if err != nil {
            t.common.errorf("toNorm(%s) failed: %v\n", test.arg, err)
        } else if got != test.want {
            t.common.errorf("toNorm(%s) returns %s, but %s expected\n", test.arg, got, test.want)
        }
    }
    let test_path = "{{tmp}}\\test\\foo\\bar"
    let tests_dir: [struct { wd: string, arg: string, want: string }] = [
        struct { wd: string, arg: string, want: string } { wd: ".", arg: "{{tmp}}\\test\\foo\\bar", want: "{{tmp}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: ".", arg: "{{tmp}}\\.\\test/foo\\bar", want: "{{tmp}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: ".", arg: "{{tmp}}\\test\\..\\test\\foo\\bar", want: "{{tmp}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: ".", arg: "{{tmp}}\\TEST\\FOO\\BAR", want: "{{tmp}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "{{tmpvol}}.", want: "{{tmpvol}}." },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "{{tmpvol}}..", want: "{{tmpvol}}.." },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "{{tmpvol}}foo\\bar", want: "{{tmpvol}}foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "{{tmpvol}}.\\foo\\bar", want: "{{tmpvol}}foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "{{tmpvol}}foo\\..\\foo\\bar", want: "{{tmpvol}}foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "{{tmpvol}}FOO\\BAR", want: "{{tmpvol}}foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}", arg: "{{tmpnovol}}\\test\\foo\\bar", want: "{{tmpnovol}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}", arg: "{{tmpnovol}}\\.\\test\\foo\\bar", want: "{{tmpnovol}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}", arg: "{{tmpnovol}}\\test\\..\\test\\foo\\bar", want: "{{tmpnovol}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}", arg: "{{tmpnovol}}\\TEST\\FOO\\BAR", want: "{{tmpnovol}}\\test\\foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: ".", want: "." },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "..", want: ".." },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "foo\\bar", want: "foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: ".\\foo\\bar", want: "foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "foo\\..\\foo\\bar", want: "foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: "{{tmp}}\\test", arg: "FOO\\BAR", want: "foo\\bar" },
        struct { wd: string, arg: string, want: string } { wd: ".", arg: "\\\\localhost\\c$", want: "\\\\localhost\\c$" }
    ]
    let ctmp = temp_dir_canonical(t)
    {
        let err = os::mkdir_all(strings::replace_all(test_path, "{{tmp}}", ctmp), 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (cwd, err) = os::getwd()
    if err != nil {
        t.common.fatal(err)
    }
    t.chdir(".")
    let tmp_vol = filepath::volume_name(ctmp)
    if tmp_vol.length() != 2 {
        t.common.fatalf("unexpected temp volume name %q", tmp_vol)
    }
    let tmp_no_vol = ctmp[tmp_vol.length()..]
    let mutable replacer = strings::new_replacer("{{tmp}}", ctmp, "{{tmpvol}}", tmp_vol, "{{tmpnovol}}", tmp_no_vol)
    for test in tests_dir {
        let wd = replacer.replace(test.wd)
        let mutable arg = replacer.replace(test.arg)
        let want = replacer.replace(test.want)
        if test.wd == "." {
            let err = os::chdir(cwd)
            if err != nil {
                t.common.error(err)
                continue
            }
        } else {
            let err = os::chdir(wd)
            if err != nil {
                t.common.error(err)
                continue
            }
        }
        if arg != "" {
            arg = filepath::clean(arg)
        }
        let (got, err) = filepath::to_norm(arg, filepath::norm_base)
        if err != nil {
            t.common.errorf("toNorm(%s) failed: %v (wd=%s)\n", arg, err, wd)
        } else if got != want {
            t.common.errorf("toNorm(%s) returns %s, but %s expected (wd=%s)\n", arg, got, want, wd)
        }
    }
}

export function test_unc(t: &testing::T) {
    defer debug::set_max_stack(debug::set_max_stack(1e6))
    filepath::glob("\\\\?\\c:\\*")
}

function test_walk_mklink(mutable t: &testing::T, linktype: string) {
    let (output, _) = exec::command("cmd", "/c", "mklink", "/?").output()
    if not strings::contains(output as string, fmt::sprintf(" /%s ", linktype)) {
        t.common.skipf("skipping test; mklink does not supports /%s parameter", linktype)
    }
    test_walk_symlink_inner(t, function(target: string, link: string) -> Error {
        let (output, err) = exec::command("cmd", "/c", "mklink", "/" + linktype, link, target).combined_output()
        if err != nil {
            return fmt::errorf("\"mklink /%s %v %v\" command failed: %v\\n%v", linktype, link, target, err, output as string)
        }
        return nil
    })
}

export function test_walk_directory_junction(t: &testing::T) {
    testenv::must_have_symlink(t)
    test_walk_mklink(t, "J")
}

export function test_walk_directory_symlink(t: &testing::T) {
    testenv::must_have_symlink(t)
    test_walk_mklink(t, "D")
}

function create_mount_partition(mutable t: &testing::T, vhd: string, args: string) -> [byte] {
    testenv::must_have_exec_path(t, "powershell")
    t.common.cleanup(function() {
        let mutable cmd = testenv::command(t, "powershell", "-Command", fmt::sprintf("Dismount-VHD %q", vhd))
        let (out, err) = cmd.combined_output()
        if err != nil {
            if t.common.skipped() {
                t.common.logf("%v: %v (skipped)\n%s", cmd, err, out)
            } else {
                t.common.errorf("%v: %v\n%s", cmd, err, out)
            }
        }
    })
    let script = filepath::join(t.common.temp_dir(), "test.ps1")
    let cmd = strings::join([
        "$ErrorActionPreference = \"Stop\"",
        fmt::sprintf("$vhd = New-VHD -Path %q -SizeBytes 3MB -Fixed", vhd), "$vhd | Mount-VHD",
        fmt::sprintf("$vhd = Get-VHD %q", vhd),
        "$vhd | Get-Disk | Initialize-Disk -PartitionStyle GPT",
        "$part = $vhd | Get-Disk | New-Partition -UseMaximumSize -AssignDriveLetter:$false",
        "$vol = $part | Format-Volume -FileSystem NTFS", args
    ], "\n")
    let mutable err = os::write_file(script, cmd as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable output: [byte] = nil
    (output, err) = testenv::command(t, "powershell", "-File", script).combined_output()
    if err != nil {
        t.common.skip("skipping test because failed to create VHD: ", err, output as string)
    }
    return output
}

let mutable winsymlink = godebug::new("winsymlink")

let mutable winreadlinkvolume = godebug::new("winreadlinkvolume")

export function test_eval_symlinks_junction_to_volume_id(mutable t: &testing::T) {
    if winsymlink.value() == "0" {
        t.common.skip("skipping test because winsymlink is not enabled")
    }
    t.parallel()
    let (mutable output, _) = exec::command("cmd", "/c", "mklink", "/?").output()
    if not strings::contains(output as string, " /J ") {
        t.common.skip("skipping test because mklink command does not support junctions")
    }
    let tmpdir = temp_dir_canonical(t)
    let vhd = filepath::join(tmpdir, "Test.vhdx")
    output = create_mount_partition(t, vhd, "Write-Host $vol.Path -NoNewline")
    let vol = output as string
    let dirlink = filepath::join(tmpdir, "dirlink")
    let mutable err: Error = nil
    (output, err) = testenv::command(t, "cmd", "/c", "mklink", "/J", dirlink, vol).combined_output()
    if err != nil {
        t.common.fatalf("failed to run mklink %v %v: %v %q", dirlink, vol, err, output)
    }
    let mutable got: string = ""
    (got, err) = filepath::eval_symlinks(dirlink)
    if err != nil {
        t.common.fatal(err)
    }
    if got != dirlink {
        t.common.errorf("EvalSymlinks(%q): got %q, want %q", dirlink, got, dirlink)
    }
}

export function test_eval_symlinks_mount_point_recursion(mutable t: &testing::T) {
    if winsymlink.value() == "0" {
        t.common.skip("skipping test because winsymlink is not enabled")
    }
    t.parallel()
    let tmpdir = temp_dir_canonical(t)
    let dirlink = filepath::join(tmpdir, "dirlink")
    let mutable err = os::mkdir(dirlink, 0o755)
    if err != nil {
        t.common.fatal(err)
    }
    let vhd = filepath::join(tmpdir, "Test.vhdx")
    create_mount_partition(t, vhd, fmt::sprintf("$part | Add-PartitionAccessPath -AccessPath %q\n", dirlink))
    let mutable got: string = ""
    (got, err) = filepath::eval_symlinks(dirlink)
    if err != nil {
        t.common.fatal(err)
    }
    if got != dirlink {
        t.common.errorf("EvalSymlinks(%q): got %q, want %q", dirlink, got, dirlink)
    }
}

export function test_nt_namespace_symlink(mutable t: &testing::T) {
    let (mutable output, _) = exec::command("cmd", "/c", "mklink", "/?").output()
    if not strings::contains(output as string, " /J ") {
        t.common.skip("skipping test because mklink command does not support junctions")
    }
    let tmpdir = temp_dir_canonical(t)
    let vol = filepath::volume_name(tmpdir)
    let mutable err: Error = nil
    (output, err) = exec::command("cmd", "/c", "mountvol", vol, "/L").combined_output()
    if err != nil {
        t.common.fatalf("failed to run mountvol %v /L: %v %q", vol, err, output)
    }
    let mutable target = strings::trim(output as string, " \n\r")
    let dirlink = filepath::join(tmpdir, "dirlink")
    (output, err) = exec::command("cmd", "/c", "mklink", "/J", dirlink, target).combined_output()
    if err != nil {
        t.common.fatalf("failed to run mklink %v %v: %v %q", dirlink, target, err, output)
    }
    let mutable got: string = ""
    (got, err) = filepath::eval_symlinks(dirlink)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable want: string = ""
    if winsymlink.value() == "0" {
        if winreadlinkvolume.value() == "0" {
            want = vol + "\\"
        } else {
            want = target
        }
    } else {
        want = dirlink
    }
    if got != want {
        t.common.errorf("EvalSymlinks(%q): got %q, want %q", dirlink, got, want)
    }
    testenv::must_have_symlink(t)
    let file = filepath::join(tmpdir, "file")
    err = os::write_file(file, "" as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    target = filepath::join(target, file[filepath::volume_name(file).length()..])
    let filelink = filepath::join(tmpdir, "filelink")
    (output, err) = exec::command("cmd", "/c", "mklink", filelink, target).combined_output()
    if err != nil {
        t.common.fatalf("failed to run mklink %v %v: %v %q", filelink, target, err, output)
    }
    (got, err) = filepath::eval_symlinks(filelink)
    if err != nil {
        t.common.fatal(err)
    }
    if winreadlinkvolume.value() == "0" {
        want = file
    } else {
        want = target
    }
    if got != want {
        t.common.errorf("EvalSymlinks(%q): got %q, want %q", filelink, got, want)
    }
}

export function test_issue52476(mutable t: &testing::T) {
    let tests: [struct { lhs: string, rhs: string, want: string }] = [
        struct { lhs: string, rhs: string, want: string } { lhs: "..\\.", rhs: "C:", want: "..\\C:" },
        struct { lhs: string, rhs: string, want: string } { lhs: "..", rhs: "C:", want: "..\\C:" },
        struct { lhs: string, rhs: string, want: string } { lhs: ".", rhs: ":", want: ".\\:" },
        struct { lhs: string, rhs: string, want: string } { lhs: ".", rhs: "C:", want: ".\\C:" },
        struct { lhs: string, rhs: string, want: string } { lhs: ".", rhs: "C:/a/b/../c", want: ".\\C:\\a\\c" },
        struct { lhs: string, rhs: string, want: string } { lhs: ".", rhs: "\\C:", want: ".\\C:" },
        struct { lhs: string, rhs: string, want: string } { lhs: "C:\\", rhs: ".", want: "C:\\" },
        struct { lhs: string, rhs: string, want: string } { lhs: "C:\\", rhs: "C:\\", want: "C:\\C:" },
        struct { lhs: string, rhs: string, want: string } { lhs: "C", rhs: ":", want: "C\\:" },
        struct { lhs: string, rhs: string, want: string } { lhs: "\\.", rhs: "C:", want: "\\C:" },
        struct { lhs: string, rhs: string, want: string } { lhs: "\\", rhs: "C:", want: "\\C:" }
    ]
    for test in tests {
        let got = filepath::join(test.lhs, test.rhs)
        if got != test.want {
            t.common.errorf("Join(%q, %q): got %q, want %q", test.lhs, test.rhs, got, test.want)
        }
    }
}

export function test_abs_windows(mutable t: &testing::T) {
    for test in [
        struct { path: string, want: string } { path: "C:\\foo", want: "C:\\foo" },
        struct { path: string, want: string } { path: "\\\\host\\share\\foo", want: "\\\\host\\share\\foo" },
        struct { path: string, want: string } { path: "\\\\host", want: "\\\\host" },
        struct { path: string, want: string } { path: "\\\\.\\NUL", want: "\\\\.\\NUL" },
        struct { path: string, want: string } { path: "NUL", want: "\\\\.\\NUL" },
        struct { path: string, want: string } { path: "COM1", want: "\\\\.\\COM1" },
        struct { path: string, want: string } { path: "a/NUL", want: "\\\\.\\NUL" }
    ] {
        let (got, err) = filepath::abs(test.path)
        if err != nil or got != test.want {
            t.common.errorf("Abs(%q) = %q, %v; want %q, nil", test.path, got, err, test.want)
        }
    }
}
