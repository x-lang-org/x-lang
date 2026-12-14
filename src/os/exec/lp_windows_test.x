// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Use an external test to avoid os/exec -> internal/testenv -> os/exec
// circular dependency.

// Translated from go1.27.5 src/os/exec/lp_windows_test.go
module exec_test

import errors
import fmt
import internal.testenv
import io
import io.fs
import os
import os.exec
import path.filepath
import slices
import strings
import testing

function init() {
    register_helper_command("printpath", cmd_print_path)
}

function cmd_print_path(_: [string]...) {
    fmt::println(testenv::executable(nil))
}

// make_path returns a PATH variable referring to the
// given directories relative to a root directory.
// The empty string results in an empty entry.
// Paths beginning with . are kept as relative entries.
function make_path(root: string, dirs: [string]) -> string {
    let mutable paths = ([string])::with_capacity(dirs.length())
    for d in dirs {
        when {
            d == "" => {
                paths = paths.appending("")
            }
            d == "." or (d.length() >= 2 and d[0] == '.' and os::is_path_separator(d[1])) => {
                paths = paths.appending(filepath::clean(d))
            }
            _ => {
                paths = paths.appending(filepath::join(root, d))
            }
        }
    }
    return strings::join(paths, os::PATH_LIST_SEPARATOR as string)
}

// install_progs creates executable files (or symlinks to executable files) at
// multiple destination paths. It uses root as prefix for all destination files.
function install_progs(mutable t: &testing::T, root: string, files: [string]) {
    for f in files {
        let dst_path = filepath::join(root, f)
        let dir = filepath::dir(dst_path)
        {
            let err = os::mkdir_all(dir, 0o755)
            if err != nil {
                t.common.fatal(err)
            }
        }
        if os::is_path_separator(f[f.length() - 1]) {
            continue
        }
        if strings::equal_fold(filepath::ext(f), ".bat") {
            install_bat(t, dst_path)
        } else {
            install_exe(t, dst_path)
        }
    }
}

// install_exe installs a copy of the test executable
// at the given location, creating directories as needed.
// (We use a copy instead of just a symlink to ensure that os.Executable
// always reports an unambiguous path, regardless of how it is implemented.)
function install_exe(mutable t: &testing::T, dst_path: string) {
    let (mutable src, mutable err) = os::open(testenv::executable(t))
    if err != nil {
        t.common.fatal(err)
    }
    defer src.close()
    let mutable dst: &os::File = nil
    (dst, err) = os::open_file(dst_path, os::O_CREATE | os::O_EXCL | os::O_WRONLY, 0o777)
    if err != nil {
        t.common.fatal(err)
    }
    defer function() {
        {
            let err = dst.close()
            if err != nil {
                t.common.fatal(err)
            }
        }
    }()
    (_, err) = io::copy(dst, src)
    if err != nil {
        t.common.fatal(err)
    }
}

// install_bat creates a batch file at dst that prints its own
// path when run.
function install_bat(mutable t: &testing::T, dst_path: string) {
    let (mutable dst, err) = os::open_file(dst_path, os::O_CREATE | os::O_EXCL | os::O_WRONLY, 0o777)
    if err != nil {
        t.common.fatal(err)
    }
    defer function() {
        {
            let err = dst.close()
            if err != nil {
                t.common.fatal(err)
            }
        }
    }()
    {
        let (_, err) = fmt::fprintf(dst, "@echo %s\r\n", dst_path)
        if err != nil {
            t.common.fatal(err)
        }
    }
}

struct LookPathTest {
    name: string,
    export pathext: string,
    files: [string],
    export path: [string],
    search_for: string,
    want: string,
    want_err: Error,
    skip_cmd_exe_check: boolean,
}

let look_path_tests: [LookPathTest] = [LookPathTest { name: "first match", files: ["p1\\a.exe", "p2\\a.exe", "p2\\a"], search_for: "a", want: "p1\\a.exe" }, LookPathTest {
    name: "dirs with extensions",
    files: ["p1.dir\\a", "p2.dir\\a.exe"],
    search_for: "a",
    want: "p2.dir\\a.exe",
}, LookPathTest { name: "first with extension", files: ["p1\\a.exe", "p2\\a.exe"], search_for: "a.exe", want: "p1\\a.exe" }, LookPathTest { name: "specific name", files: ["p1\\a.exe", "p2\\b.exe"], search_for: "b", want: "p2\\b.exe" }, LookPathTest { name: "no extension", files: ["p1\\b", "p2\\a"], search_for: "a", want_err: exec::err_not_found }, LookPathTest {
    name: "directory, no extension",
    files: ["p1\\a.exe", "p2\\a.exe"],
    search_for: "p2\\a",
    want: "p2\\a.exe",
}, LookPathTest { name: "no match", files: ["p1\\a.exe", "p2\\a.exe"], search_for: "b", want_err: exec::err_not_found }, LookPathTest {
    name: "no match with dir",
    files: ["p1\\b.exe", "p2\\a.exe"],
    search_for: "p2\\b",
    want_err: exec::err_not_found,
}, LookPathTest {
    name: "extensionless file in CWD ignored",
    files: ["a", "p1\\a.exe", "p2\\a.exe"],
    search_for: "a",
    want: "p1\\a.exe",
}, LookPathTest {
    name: "extensionless file in PATH ignored",
    files: ["p1\\a", "p2\\a.exe"],
    search_for: "a",
    want: "p2\\a.exe",
}, LookPathTest { name: "specific extension", files: ["p1\\a.exe", "p2\\a.bat"], search_for: "a.bat", want: "p2\\a.bat" }, LookPathTest {
    name: "mismatched extension",
    files: ["p1\\a.exe", "p2\\a.exe"],
    search_for: "a.com",
    want_err: exec::err_not_found,
}, LookPathTest { name: "doubled extension", files: ["p1\\a.exe.exe"], search_for: "a.exe", want: "p1\\a.exe.exe" }, LookPathTest {
    name: "extension not in PATHEXT",
    pathext: ".COM;.BAT",
    files: ["p1\\a.exe", "p2\\a.exe"],
    search_for: "a.exe",
    want: "p1\\a.exe",
}, LookPathTest {
    name: "first allowed by PATHEXT",
    pathext: ".COM;.EXE",
    files: ["p1\\a.bat", "p2\\a.exe"],
    search_for: "a",
    want: "p2\\a.exe",
}, LookPathTest {
    name: "first directory containing a PATHEXT match",
    pathext: ".COM;.EXE;.BAT",
    files: ["p1\\a.bat", "p2\\a.exe"],
    search_for: "a",
    want: "p1\\a.bat",
}, LookPathTest {
    name: "first PATHEXT entry",
    pathext: ".COM;.EXE;.BAT",
    files: ["p1\\a.bat", "p1\\a.exe", "p2\\a.bat", "p2\\a.exe"],
    search_for: "a",
    want: "p1\\a.exe",
}, LookPathTest {
    name: "ignore dir with PATHEXT extension",
    files: ["a.exe\\"],
    search_for: "a",
    want_err: exec::err_not_found,
}, LookPathTest {
    name: "ignore empty PATH entry",
    files: ["a.bat", "p\\a.bat"],
    path: ["p"],
    search_for: "a",
    want: "p\\a.bat",
    skip_cmd_exe_check: true,
}, LookPathTest {
    name: "return ErrDot if found by a different absolute path",
    files: ["p1\\a.bat", "p2\\a.bat"],
    path: [".\\p1", "p2"],
    search_for: "a",
    want: "p1\\a.bat",
    want_err: exec::err_dot,
}, LookPathTest {
    name: "suppress ErrDot if also found in absolute path",
    files: ["p1\\a.bat", "p2\\a.bat"],
    path: [".\\p1", "p1", "p2"],
    search_for: "a",
    want: "p1\\a.bat",
}]

export function test_look_path_windows(mutable t: &testing::T) {
    may_skip_helper_command("printpath")
    let (cmd_exe, err) = exec::look_path("cmd")
    if err != nil {
        t.common.fatal(err)
    }
    for tt in look_path_tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            if tt.want == "" and tt.want_err == nil {
                t.common.fatalf("test must specify either want or wantErr")
            }
            let root = t.common.temp_dir()
            install_progs(t, root, tt.files)
            if tt.pathext != "" {
                t.setenv("PATHEXT", tt.pathext)
                t.common.logf("set PATHEXT=%s", tt.pathext)
            }
            let mutable path_var: string = ""
            if tt.path == nil {
                let mutable paths = ([string])::with_capacity(tt.files.length())
                for f in tt.files {
                    let dir = filepath::join(root, filepath::dir(f))
                    if not slices::contains(paths, dir) {
                        paths = paths.appending(dir)
                    }
                }
                path_var = strings::join(paths, os::PATH_LIST_SEPARATOR as string)
            } else {
                path_var = make_path(root, tt.path)
            }
            t.setenv("PATH", path_var)
            t.common.logf("set PATH=%s", path_var)
            t.chdir(root)
            if not testing::short() and not (tt.skip_cmd_exe_check or errors::is(tt.want_err, exec::err_dot)) {
                let mutable cmd = testenv::command(t, cmd_exe, "/c", tt.search_for, "printpath")
                let (out, err) = cmd.output()
                if err == nil {
                    let got_abs = strings::trim_space(out as string)
                    let mutable want_abs = ""
                    if tt.want != "" {
                        want_abs = filepath::join(root, tt.want)
                    }
                    if got_abs != want_abs {
                        t.common.fatalf("%v\n\tresolved to %s\n\twant %s", cmd, got_abs, want_abs)
                    }
                } else if tt.want_err == nil {
                    {
                        let (ee, ok) = try_as<&exec::ExitError>(err)
                        if ok and ee.stderr.length() > 0 {
                            t.common.fatalf("%v: %v\n%s", cmd, err, ee.stderr)
                        }
                    }
                    t.common.fatalf("%v: %v", cmd, err)
                }
            }
            let (mutable got, mutable err) = exec::look_path(tt.search_for)
            if filepath::is_abs(got) {
                (got, err) = filepath::rel(root, got)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            if got != tt.want {
                t.common.errorf("LookPath(%#q) = %#q; want %#q", tt.search_for, got, tt.want)
            }
            if not errors::is(err, tt.want_err) {
                t.common.errorf("LookPath(%#q): %v; want %v", tt.search_for, err, tt.want_err)
            }
        })
    }
}

struct CommandTest {
    name: string,
    export path: [string],
    files: [string],
    dir: string,
    arg0: string,
    want: string,
    want_path: string,
    want_err_dot: boolean,
    want_run_err: Error,
}

let command_tests: [CommandTest] = [CommandTest {
    name: "current directory",
    files: ["a.exe"],
    path: ["."],
    arg0: "a.exe",
    want: "a.exe",
    want_err_dot: true,
}, CommandTest {
    name: "with extra PATH",
    files: ["a.exe", "p\\a.exe", "p2\\a.exe"],
    path: [".", "p2", "p"],
    arg0: "a.exe",
    want: "a.exe",
    want_err_dot: true,
}, CommandTest {
    name: "with extra PATH and no extension",
    files: ["a.exe", "p\\a.exe", "p2\\a.exe"],
    path: [".", "p2", "p"],
    arg0: "a",
    want: "a.exe",
    want_err_dot: true,
}, CommandTest { name: "with dir", files: ["p\\a.exe"], path: ["."], arg0: "p\\a.exe", want: "p\\a.exe" }, CommandTest { name: "with explicit dot", files: ["p\\a.exe"], path: ["."], arg0: ".\\p\\a.exe", want: "p\\a.exe" }, CommandTest {
    name: "with irrelevant PATH",
    files: ["p\\a.exe", "p2\\a.exe"],
    path: [".", "p2"],
    arg0: "p\\a.exe",
    want: "p\\a.exe",
}, CommandTest {
    name: "with slash and no extension",
    files: ["p\\a.exe", "p2\\a.exe"],
    path: [".", "p2"],
    arg0: "p\\a",
    want: "p\\a.exe",
}, CommandTest {
    name: "not found before Dir",
    files: ["p\\a.exe"],
    path: ["."],
    dir: "p",
    arg0: "a.exe",
    want: "p\\a.exe",
    want_run_err: exec::err_not_found,
}, CommandTest {
    name: "resolved before Dir",
    files: ["a.exe", "p\\not_important_file"],
    path: ["."],
    dir: "p",
    arg0: "a.exe",
    want: "a.exe",
    want_err_dot: true,
    want_run_err: fs::err_not_exist,
}, CommandTest {
    name: "relative to Dir",
    files: ["a.exe", "p\\a.exe"],
    path: ["."],
    dir: "p",
    arg0: "a.exe",
    want: "p\\a.exe",
    want_err_dot: true,
}, CommandTest {
    name: "relative to Dir with extra PATH",
    files: ["a.exe", "p\\a.exe", "p2\\a.exe"],
    path: [".", "p2", "p"],
    dir: "p",
    arg0: "a.exe",
    want: "p\\a.exe",
    want_err_dot: true,
}, CommandTest {
    name: "relative to Dir with extra PATH and no extension",
    files: ["a.exe", "p\\a.exe", "p2\\a.exe"],
    path: [".", "p2", "p"],
    dir: "p",
    arg0: "a",
    want: "p\\a.exe",
    want_err_dot: true,
}, CommandTest {
    name: "from PATH with no match in Dir",
    files: ["p\\a.exe", "p2\\a.exe"],
    path: [".", "p2", "p"],
    dir: "p",
    arg0: "a.exe",
    want: "p2\\a.exe",
}, CommandTest {
    name: "relative to Dir with explicit dot",
    files: ["p\\a.exe"],
    path: ["."],
    dir: "p",
    arg0: ".\\a.exe",
    want: "p\\a.exe",
}, CommandTest {
    name: "relative to Dir with dot and extra PATH",
    files: ["p\\a.exe", "p2\\a.exe"],
    path: [".", "p2"],
    dir: "p",
    arg0: ".\\a.exe",
    want: "p\\a.exe",
}, CommandTest {
    name: "relative to Dir with dot and extra PATH and no extension",
    files: ["p\\a.exe", "p2\\a.exe"],
    path: [".", "p2"],
    dir: "p",
    arg0: ".\\a",
    want: "p\\a.exe",
}, CommandTest {
    name: "relative to Dir with different extension",
    files: ["a.exe", "p\\a.bat"],
    path: ["."],
    dir: "p",
    arg0: ".\\a",
    want: "p\\a.bat",
}]

export function test_command(mutable t: &testing::T) {
    may_skip_helper_command("printpath")
    for tt in command_tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            if tt.path == nil {
                t.common.fatalf("test must specify PATH")
            }
            let root = t.common.temp_dir()
            install_progs(t, root, tt.files)
            let path_var = make_path(root, tt.path)
            t.setenv("PATH", path_var)
            t.common.logf("set PATH=%s", path_var)
            t.chdir(root)
            let mutable cmd = exec::command(tt.arg0, "printpath")
            cmd.dir = filepath::join(root, tt.dir)
            if tt.want_err_dot {
                if errors::is(cmd.err, exec::err_dot) {
                    cmd.err = nil
                } else {
                    t.common.fatalf("cmd.Err = %v; want ErrDot", cmd.err)
                }
            }
            let (out, mutable err) = cmd.output()
            if err != nil {
                {
                    let (ee, ok) = try_as<&exec::ExitError>(err)
                    if ok and ee.stderr.length() > 0 {
                        t.common.logf("%v: %v\n%s", cmd, err, ee.stderr)
                    } else {
                        t.common.logf("%v: %v", cmd, err)
                    }
                }
                if not errors::is(err, tt.want_run_err) {
                    t.common.errorf("want %v", tt.want_run_err)
                }
                return
            }
            let mutable got = strings::trim_space(out as string)
            if filepath::is_abs(got) {
                (got, err) = filepath::rel(root, got)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            if got != tt.want {
                t.common.errorf("\nran  %#q\nwant %#q", got, tt.want)
            }
            let got_path = cmd.path
            let mutable want_path = tt.want_path
            if want_path == "" {
                if strings::contains(tt.arg0, "\\") {
                    want_path = tt.arg0
                } else if tt.want_err_dot {
                    want_path = strings::trim_prefix(tt.want, tt.dir + "\\")
                } else {
                    want_path = filepath::join(root, tt.want)
                }
            }
            if got_path != want_path {
                t.common.errorf("\ncmd.Path = %#q\nwant       %#q", got_path, want_path)
            }
        })
    }
}

export function test_abs_command_with_doubled_extension(mutable t: &testing::T) {
    t.parallel()
    let com_path = filepath::join(t.common.temp_dir(), "example.com")
    let bat_path = com_path + ".bat"
    install_bat(t, bat_path)
    let mutable cmd = exec::command(com_path)
    let (out, mutable err) = cmd.combined_output()
    t.common.logf("%v: %v\n%s", cmd, err, out)
    if not errors::is(err, fs::err_not_exist) {
        t.common.errorf("Command(%#q).Run: %v\nwant fs.ErrNotExist", com_path, err)
    }
    let mutable resolved: string = ""
    (resolved, err) = exec::look_path(com_path)
    if err != nil or resolved != bat_path {
        t.common.fatalf("LookPath(%#q) = %v, %v; want %#q, <nil>", com_path, resolved, err, bat_path)
    }
}
