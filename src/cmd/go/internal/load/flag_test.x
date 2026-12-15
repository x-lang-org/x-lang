// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/load/flag_test.x
module load

import cmd.go.internal.modload
import fmt
import path.filepath
import reflect
import testing

struct PpfTestPackage {
    path: string,
    dir: string,
    cmdline: boolean,
    flags: [string],
}

struct PpfTest {
    args: [string],
    pkgs: [PpfTestPackage],
}

let ppf_tests: [PpfTest] = [PpfTest { args: ["-S"], pkgs: [PpfTestPackage { cmdline: true, flags: ["-S"] }, PpfTestPackage { cmdline: false, flags: ([string])::with_length(0) }] }, PpfTest { args: ["-S", ""], pkgs: [PpfTestPackage { cmdline: true, flags: ([string])::with_length(0) }] }, PpfTest { args: ["net=-S"], pkgs: [PpfTestPackage { path: "math", cmdline: true, flags: ([string])::with_length(0) }, PpfTestPackage { path: "net", flags: ["-S"] }] }, PpfTest { args: ["net=-S", "net="], pkgs: [PpfTestPackage { path: "net", flags: ([string])::with_length(0) }] }, PpfTest { args: ["net/...=-S"], pkgs: [PpfTestPackage { path: "net", flags: ["-S"] }, PpfTestPackage { path: "net/http", flags: ["-S"] }, PpfTestPackage { path: "math", flags: ([string])::with_length(0) }] }, PpfTest { args: ["net/...=-S", "-m"], pkgs: [
    PpfTestPackage { path: "net", cmdline: true, flags: ["-m"] },
    PpfTestPackage { path: "math", cmdline: true, flags: ["-m"] },
    PpfTestPackage { path: "net", cmdline: false, flags: ["-S"] },
    PpfTestPackage { path: "net/http", flags: ["-S"] },
    PpfTestPackage { path: "math", flags: ([string])::with_length(0) }
] }, ppf_dir_test(".", 1, "/my/test/dir", "/my/test", "/my/test/other", "/my/test/dir/sub"), ppf_dir_test("..", 1, "/my/test", "/my/test/dir", "/my/test/other", "/my/test/dir/sub"), ppf_dir_test("./sub", 1, "/my/test/dir/sub", "/my/test", "/my/test/dir", "/my/test/other", "/my/test/dir/sub/sub"), ppf_dir_test("../other", 1, "/my/test/other", "/my/test", "/my/test/dir", "/my/test/other/sub", "/my/test/dir/other", "/my/test/dir/sub"), ppf_dir_test("./...", 3, "/my/test/dir", "/my/test/dir/sub", "/my/test/dir/sub/sub", "/my/test/other", "/my/test/other/sub"), ppf_dir_test("../...", 4, "/my/test/dir", "/my/test/other", "/my/test/dir/sub", "/my/test/other/sub", "/my/other/test"), ppf_dir_test("../...sub...", 3, "/my/test/dir/sub", "/my/test/othersub", "/my/test/yellowsubmarine", "/my/other/test")]

function ppf_dir_test(pattern: string, nmatch: integer, dirs: [string]...) -> PpfTest {
    let mutable pkgs: [PpfTestPackage] = nil
    for (i, d) in dirs {
        let mutable flags = ([string])::with_length(0)
        if i < nmatch {
            flags = ["-S"]
        }
        pkgs = pkgs.appending(PpfTestPackage { path: "p", dir: d, flags: flags })
    }
    return PpfTest { args: [pattern + "=-S"], pkgs: pkgs }
}

export function test_per_package_flag(mutable t: &testing::T) {
    let native_dir = function(d: string) -> string {
        if filepath::SEPARATOR == '\\' {
            return "C:" + filepath::from_slash(d)
        }
        return d
    }
    for (i, tt) in ppf_tests {
        t.run(fmt::sprintf("#%d", i), function(mutable t: &testing::T) {
            let mutable pp_flags = &PerPackageFlag {}
            for arg in tt.args {
                t.logf("set(%s)", arg)
                {
                    let err = pp_flags.set_inner(arg, native_dir("/my/test/dir"))
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            for p in tt.pkgs {
                let dir = native_dir(p.dir)
                let flags = pp_flags.for(modload::new_loader(), &Package { package_public: PackagePublic { import_path: p.path, dir: dir }, internal: PackageInternal { cmdline_pkg: p.cmdline } })
                if not reflect::deep_equal(flags, p.flags) {
                    t.errorf("For(%v, %v, %v) = %v, want %v", p.path, dir, p.cmdline, flags, p.flags)
                }
            }
        })
    }
}
