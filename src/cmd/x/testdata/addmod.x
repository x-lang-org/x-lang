// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore
// +build ignore

// Addmod adds a module as a txtar archive to the testdata/mod directory.
//
// Usage:
//
//	go run addmod.go path@version...
//
// It should only be used for very small modules - we do not want to check
// very large files into testdata/mod.
//
// It is acceptable to edit the archive afterward to remove or shorten files.
// See mod/README for more information.

module main

import bytes
import cmd.x.internal.str
import flag
import fmt
import internal.txtar
import io.fs
import log
import os
import os.exec
import path.filepath
import strings

function usage() {
    fmt::fprintf(os::stderr, "usage: go run addmod.go path@version...\n")
    os::exit(2)
}

let mutable tmpdir: string

function fatalf(mutable format: string, mutable args: [any]...) {
    os::remove_all(tmpdir)
    log::fatalf(format, args...)
}

const GO_CMD = "go"

function main() {
    flag::usage = usage
    flag::parse()
    if flag::n_arg() == 0 {
        usage()
    }
    log::set_prefix("addmod: ")
    log::set_flags(0)
    let mutable err: Error = nil
    (tmpdir, err) = os::mkdir_temp("", "addmod-")
    if err != nil {
        log::fatal(err)
    }
    let mutable run = function(mutable command: string, mutable args: [string]...) -> string {
        let mutable cmd = exec::command(command, args...)
        cmd.dir = tmpdir
        let mutable stderr: bytes::Buffer = bytes::Buffer {}
        cmd.stderr = &stderr
        let (mutable out, mutable err_1) = cmd.output()
        if err_1 != nil {
            fatalf("%s %s: %v\n%s", command, strings::join(args, " "), err_1, stderr.bytes())
        }
        return (out as string)
    }
    let mutable gopath = strings::trim_space(run("go", "env", "GOPATH"))
    if gopath == "" {
        fatalf("cannot find GOPATH")
    }
    let mutable exit_code = 0
    for arg in flag::args() {
        {
            let mutable err_2 = os::write_file(filepath::join(tmpdir, "go.mod"), ("module m\n" as [byte]), 0666)
            if err_2 != nil {
                fatalf("%v", err_2)
            }
        }
        run(GO_CMD, "get", "-d", arg)
        let mutable path = arg
        {
            let mutable i = strings::index(path, "@")
            if i >= 0 {
                path = path[..<i]
            }
        }
        let mutable out_1 = run(GO_CMD, "list", "-m", "-f={{.Path}} {{.Version}} {{.Dir}}", path)
        let mutable f = strings::fields(out_1)
        if f.length() != 3 {
            log::printf("go list -m %s: unexpected output %q", arg, out_1)
            exit_code = 1
            continue
        }
        let (_tmp, mutable vers, mutable dir) = (f[0], f[1], f[2])
        path = _tmp
        let (mutable mod, mutable err_3) = os::read_file(filepath::join(gopath, "pkg/mod/cache/download", path, "@v", vers + ".mod"))
        if err_3 != nil {
            log::printf("%s: %v", arg, err_3)
            exit_code = 1
            continue
        }
        let (mutable info, _tmp_1) = os::read_file(filepath::join(gopath, "pkg/mod/cache/download", path, "@v", vers + ".info"))
        err_3 = _tmp_1
        if err_3 != nil {
            log::printf("%s: %v", arg, err_3)
            exit_code = 1
            continue
        }
        let mutable a = &txtar::Archive {}
        let mutable title = arg
        if not strings::contains(arg, "@") {
            title += "@" + vers
        }
        a.comment = (fmt::sprintf("module %s\n\n", title) as [byte])
        a.files = ([txtar::File]) { txtar::File { name: ".mod", data: mod }, txtar::File { name: ".info", data: info } }
        dir = filepath::clean(dir)
        err_3 = filepath::walk_dir(dir, function(mutable path_1: string, mutable info_1: fs::DirEntry, mutable err_4: Error) -> Error {
            if not info_1.type().is_regular() {
                return nil
            }
            let mutable name = info_1.name()
            if (name == "go.mod") or strings::has_suffix(name, ".go") {
                let (mutable data, mutable err_5) = os::read_file(path_1)
                if err_5 != nil {
                    return err_5
                }
                a.files = a.files.appending(txtar::File { name: str::trim_file_path_prefix(path_1, dir), data: data })
            }
            return nil
        })
        if err_3 != nil {
            log::printf("%s: %v", arg, err_3)
            exit_code = 1
            continue
        }
        let mutable data_1 = txtar::format(a)
        let mutable target = filepath::join("mod", ((strings::replace_all(path, "/", "_") + "_") + vers) + ".txt")
        {
            let mutable err_6 = os::write_file(target, data_1, 0666)
            if err_6 != nil {
                log::printf("%s: %v", arg, err_6)
                exit_code = 1
                continue
            }
        }
    }
    os::remove_all(tmpdir)
    os::exit(exit_code)
}
