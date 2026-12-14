// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/work/build_test.go
module work

import internal.testenv
import io.fs
import os
import path.filepath
import reflect
import runtime
import strings
import testing
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load

export function test_remove_dev_null(mutable t: &testing::T) {
    let (fi, mutable err) = os::lstat(os::DEV_NULL)
    if err != nil {
        t.common.skip(err)
    }
    if fi.mode().is_regular() {
        t.common.errorf("Lstat(%s).Mode().IsRegular() = true; expected false", os::DEV_NULL)
    }
    mayberemovefile(os::DEV_NULL)
    (_, err) = os::lstat(os::DEV_NULL)
    if err != nil {
        t.common.errorf("mayberemovefile(%s) did remove it; oops", os::DEV_NULL)
    }
}

export function test_split_pkg_config_output(mutable t: &testing::T) {
    for test in [
        struct { in: [byte], want: [string] } { in: "-r:foo -L/usr/white\\ space/lib -lfoo\\ bar -lbar\\ baz" as [byte], want: ["-r:foo", "-L/usr/white space/lib", "-lfoo bar", "-lbar baz"] },
        struct { in: [byte], want: [string] } { in: "-lextra\\ fun\\ arg\\\\" as [byte], want: ["-lextra fun arg\\"] },
        struct { in: [byte], want: [string] } { in: "\textra     whitespace\r\n" as [byte], want: ["extra", "whitespace\r"] },
        struct { in: [byte], want: [string] } { in: "     \r\n      " as [byte], want: ["\r"] },
        struct { in: [byte], want: [string] } { in: "\"-r:foo\" \"-L/usr/white space/lib\" \"-lfoo bar\" \"-lbar baz\"" as [byte], want: ["-r:foo", "-L/usr/white space/lib", "-lfoo bar", "-lbar baz"] },
        struct { in: [byte], want: [string] } { in: "\"-lextra fun arg\\\\\"" as [byte], want: ["-lextra fun arg\\"] },
        struct { in: [byte], want: [string] } { in: "\"     \\r\\n\\      \"" as [byte], want: ["     \\r\\n\\      "] },
        struct { in: [byte], want: [string] } { in: "\"\"" as [byte], want: [""] },
        struct { in: [byte], want: [string] } { in: "" as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "\"\\\\\"" as [byte], want: ["\\"] },
        struct { in: [byte], want: [string] } { in: "\"\\x\"" as [byte], want: ["\\x"] },
        struct { in: [byte], want: [string] } { in: "\"\\\\x\"" as [byte], want: ["\\x"] },
        struct { in: [byte], want: [string] } { in: "'\\\\'" as [byte], want: ["\\\\"] },
        struct { in: [byte], want: [string] } { in: "'\\x'" as [byte], want: ["\\x"] },
        struct { in: [byte], want: [string] } { in: "\"\\\\x\"" as [byte], want: ["\\x"] },
        struct { in: [byte], want: [string] } { in: "\\\n" as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "-fPIC -I/test/include/foo -DQUOTED='\"/test/share/doc\"'" as [byte], want: ["-fPIC", "-I/test/include/foo", "-DQUOTED=\"/test/share/doc\""] },
        struct { in: [byte], want: [string] } { in: "-fPIC -I/test/include/foo -DQUOTED=\"/test/share/doc\"" as [byte], want: ["-fPIC", "-I/test/include/foo", "-DQUOTED=/test/share/doc"] },
        struct { in: [byte], want: [string] } { in: "-fPIC -I/test/include/foo -DQUOTED=\\\"/test/share/doc\\\"" as [byte], want: ["-fPIC", "-I/test/include/foo", "-DQUOTED=\"/test/share/doc\""] },
        struct { in: [byte], want: [string] } { in: "-fPIC -I/test/include/foo -DQUOTED='/test/share/doc'" as [byte], want: ["-fPIC", "-I/test/include/foo", "-DQUOTED=/test/share/doc"] },
        struct { in: [byte], want: [string] } { in: "-DQUOTED='/te\\st/share/d\\oc'" as [byte], want: ["-DQUOTED=/te\\st/share/d\\oc"] },
        struct { in: [byte], want: [string] } { in: "-Dhello=10 -Dworld=+32 -DDEFINED_FROM_PKG_CONFIG=hello\\ world" as [byte], want: ["-Dhello=10", "-Dworld=+32", "-DDEFINED_FROM_PKG_CONFIG=hello world"] },
        struct { in: [byte], want: [string] } { in: "\"broken\\\"\" \\\\\\a \"a\"" as [byte], want: ["broken\"", "\\a", "a"] }
    ] {
        let (got, err) = split_pkg_config_output(test.in)
        if err != nil {
            t.common.errorf("splitPkgConfigOutput on %#q failed with error %v", test.in, err)
            continue
        }
        if not reflect::deep_equal(got, test.want) {
            t.common.errorf("splitPkgConfigOutput(%#q) = %#q; want %#q", test.in, got, test.want)
        }
    }
    for test in [
        struct { in: [byte], want: [string] } { in: "\"     \\r\\n      " as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "\"-r:foo\" \"-L/usr/white space/lib \"-lfoo bar\" \"-lbar baz\"" as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "\"-lextra fun arg\\\\" as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "broken flag\\" as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "extra broken flag \\" as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "\\" as [byte], want: nil },
        struct { in: [byte], want: [string] } { in: "\"broken\\\"\" \"extra\" \\" as [byte], want: nil }
    ] {
        let (got, err) = split_pkg_config_output(test.in)
        if err == nil {
            t.common.errorf("splitPkgConfigOutput(%v) = %v; haven't failed with error as expected.", test.in, got)
        }
        if not reflect::deep_equal(got, test.want) {
            t.common.errorf("splitPkgConfigOutput(%v) = %v; want %v", test.in, got, test.want)
        }
    }
}

export function test_shared_lib_name(mutable t: &testing::T) {
    let prefix = "lib"
    let suffix = ".so"
    let test_data: [struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string }] = [struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: ["std"], pkgs: [], expected: "std" }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: ["std", "cmd"], pkgs: [], expected: "std,cmd" }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: [], pkgs: [pkg_import_path("gopkg.in/somelib")], expected: "gopkg.in-somelib" }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } {
        args: ["./..."],
        pkgs: [pkg_import_path("somelib")],
        expected: "somelib",
        rooted_at: "somelib",
    }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: ["../somelib", "../somelib"], pkgs: [pkg_import_path("somelib")], expected: "somelib" }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: ["../lib1", "../lib2"], pkgs: [pkg_import_path("gopkg.in/lib1"), pkg_import_path("gopkg.in/lib2")], expected: "gopkg.in-lib1,gopkg.in-lib2" }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } {
        args: ["./..."],
        pkgs: [pkg_import_path("gopkg.in/dir/lib1"), pkg_import_path("gopkg.in/lib2"), pkg_import_path("gopkg.in/lib3")],
        expected: "gopkg.in",
        rooted_at: "gopkg.in",
    }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: ["std", "../lib2"], pkgs: [], expect_err: true }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: ["all", "./"], pkgs: [], expect_err: true }, struct { args: [string], pkgs: [&load::Package], expected: string, expect_err: boolean, rooted_at: string } { args: ["cmd", "fmt"], pkgs: [], expect_err: true }]
    for data in test_data {
        function() {
            if data.rooted_at != "" {
                let (tmp_gopath, mutable err) = os::mkdir_temp("", "gopath")
                if err != nil {
                    t.common.fatal(err)
                }
                let cwd = base::cwd()
                let old_gopath = cfg::build_context.gopath
                defer function() {
                    cfg::build_context.gopath = old_gopath
                    os::chdir(cwd)
                    let err = os::remove_all(tmp_gopath)
                    if err != nil {
                        t.common.error(err)
                    }
                }()
                let root = filepath::join(tmp_gopath, "src", data.rooted_at)
                err = os::mkdir_all(root, 0o755)
                if err != nil {
                    t.common.fatal(err)
                }
                cfg::build_context.gopath = tmp_gopath
                os::chdir(root)
            }
            let (computed, err) = libname(data.args, data.pkgs)
            if err != nil {
                if not data.expect_err {
                    t.common.errorf("libname returned an error %q, expected a name", err.error())
                }
            } else if data.expect_err {
                t.common.errorf("libname returned %q, expected an error", computed)
            } else {
                let expected = prefix + data.expected + suffix
                if expected != computed {
                    t.common.errorf("libname returned %q, expected %q", computed, expected)
                }
            }
        }()
    }
}

function pkg_import_path(pkgpath: string) -> &load::Package {
    return &load::Package { package_public: load::PackagePublic { import_path: pkgpath } }
}

// When installing packages, the installed package directory should
// respect the SetGID bit and group name of the destination
// directory.
// See https://golang.org/issue/18878.
export function test_respect_setgid_dir(mutable t: &testing::T) {
    cfg::build_x = true
    let mutable cmd_buf = strings::Builder {}
    let mutable sh = new_shell("", &load::TextPrinter { writer: &cmd_buf })
    let setgiddir = t.common.temp_dir()
    let mutable err = os::chown(setgiddir, os::getuid(), os::getgid())
    if err != nil {
        if testenv::syscall_is_not_supported(err) {
            t.common.skip("skipping: chown is not supported on " + runtime::GOOS)
        }
        t.common.fatal(err)
    }
    {
        let err = os::chmod(setgiddir, 0o755 | fs::MODE_SETGID)
        if err != nil {
            if testenv::syscall_is_not_supported(err) {
                t.common.skip("skipping: chmod is not supported on " + runtime::GOOS)
            }
            t.common.fatal(err)
        }
    }
    {
        let (fi, err) = os::stat(setgiddir)
        if err != nil {
            t.common.fatal(err)
        } else if fi.mode() & fs::MODE_SETGID == 0 {
            t.common.skip("skipping: Chmod ignored ModeSetgid on " + runtime::GOOS)
        }
    }
    let mutable pkgfile: &os::File = nil
    (pkgfile, err) = os::create_temp("", "pkgfile")
    if err != nil {
        t.common.fatalf("os.CreateTemp(\"\", \"pkgfile\"): %v", err)
    }
    defer os::remove(pkgfile.name())
    defer pkgfile.close()
    let dir_gid_file = filepath::join(setgiddir, "setgid")
    {
        let err = sh.move_or_copy_file(dir_gid_file, pkgfile.name(), 0o666, true)
        if err != nil {
            t.common.fatalf("moveOrCopyFile: %v", err)
        }
    }
    let got = strings::trim_space(cmd_buf.string())
    let want = sh.fmt_cmd("", "cp %s %s", pkgfile.name(), dir_gid_file)
    if got != want {
        t.common.fatalf("moveOrCopyFile(%q, %q): want %q, got %q", dir_gid_file, pkgfile.name(), want, got)
    }
}
