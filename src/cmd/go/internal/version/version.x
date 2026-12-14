// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package version implements the “go version” command.

// Translated from go1.27.5 src/cmd/go/internal/version/version.go
module version

import context
import debug.buildinfo
import encoding.json
import errors
import fmt
import io.fs
import os
import path.filepath
import runtime
import strings
import cmd.go.internal.base
import cmd.go.internal.gover

export let mutable cmd_version = &base::Command { usage_line: "go version [-m] [-v] [-json] [file ...]", short: "print Go version", long: "Version prints the build information for Go binary files.\n\nGo version reports the Go version used to build each of the named files.\n\nIf no files are named on the command line, go version prints its own\nversion information.\n\nIf a directory is named, go version walks that directory, recursively,\nlooking for recognized Go binaries and reporting their versions.\nBy default, go version does not report unrecognized files found\nduring a directory scan. The -v flag causes it to report unrecognized files.\n\nThe -m flag causes go version to print each file's embedded\nmodule version information, when available. In the output, the module\ninformation consists of multiple lines following the version line, each\nindented by a leading tab character.\n\nThe -json flag is similar to -m but outputs the runtime/debug.BuildInfo in JSON format.\nIf flag -json is specified without -m, go version reports an error.\n\nSee also: go doc runtime/debug.BuildInfo.\n" }

function init() {
    base::add_chdir_flag(&cmd_version.flag)
    cmd_version.run = run_version
}

let version_m = cmd_version.flag.bool("m", false, "")

let version_v = cmd_version.flag.bool("v", false, "")

let version_json = cmd_version.flag.bool("json", false, "")

function run_version(ctx: context::Context, cmd: &base::Command, args: [string]) {
    if args.length() == 0 {
        let mutable arg_only_flag: string = ""
        if not base::in_goflags("-m") and *version_m {
            arg_only_flag = "-m"
        } else if not base::in_goflags("-v") and *version_v {
            arg_only_flag = "-v"
        } else if not base::in_goflags("-json") and *version_json {
            arg_only_flag = "-json"
        }
        if arg_only_flag != "" {
            fmt::fprintf(os::stderr, "go: 'go version' only accepts %s flag with arguments\n", arg_only_flag)
            base::set_exit_status(2)
            return
        }
        let mutable v = runtime::version()
        if gover::test_version != "" {
            v = gover::test_version + " (TESTGO_VERSION)"
        }
        fmt::printf("x version %s %s/%s\n", v, runtime::GOOS, runtime::GOARCH)
        return
    }
    if not (*version_m) and *version_json {
        fmt::fprintf(os::stderr, "go: 'go version' with -json flag requires -m flag\n")
        base::set_exit_status(2)
        return
    }
    for arg in args {
        let (info, err) = os::stat(arg)
        if err != nil {
            fmt::fprintf(os::stderr, "%v\n", err)
            base::set_exit_status(1)
            continue
        }
        if info.is_dir() {
            scan_dir(arg)
        } else {
            let ok = scan_file(arg, info, true)
            if not ok and *version_m {
                base::set_exit_status(1)
            }
        }
    }
}

// scan_dir scans a directory for binary to run scanFile on.
function scan_dir(dir: string) {
    filepath::walk_dir(dir, function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if d.type().is_regular() or d.type() & fs::MODE_SYMLINK != 0 {
            let (info, err) = d.info()
            if err != nil {
                if *version_v {
                    fmt::fprintf(os::stderr, "%s: %v\n", path, err)
                }
                return nil
            }
            scan_file(path, info, *version_v)
        }
        return nil
    })
}

// is_go_binary_candidate reports whether the file is a candidate to be a Go binary.
function is_go_binary_candidate(file: string, info: fs::FileInfo) -> boolean {
    if info.mode().is_regular() and info.mode() & 0o111 != 0 {
        return true
    }
    let name = strings::to_lower(file)
    when filepath::ext(name) is {
        ".so" | ".exe" | ".dll" => {
            return true
        }
        _ => {
            return strings::contains(name, ".so.")
        }
    }
}

// scan_file scans file to try to report the Go and module versions.
// If mustPrint is true, scanFile will report any error reading file.
// Otherwise (mustPrint is false, because scanFile is being called
// by scanDir) scanFile prints nothing for non-Go binaries.
// scanFile reports whether the file is a Go binary.
function scan_file(file: string, mutable info: fs::FileInfo, must_print: boolean) -> boolean {
    if info.mode() & fs::MODE_SYMLINK != 0 {
        let (i, err) = os::stat(file)
        if err != nil or not i.mode().is_regular() {
            if must_print {
                fmt::fprintf(os::stderr, "%s: symlink\n", file)
            }
            return false
        }
        info = i
    }
    let (mutable bi, err) = buildinfo::read_file(file)
    if err != nil {
        if must_print {
            {
                let (path_err, ok) = errors::as_type<&os::PathError>(err)
                if ok and filepath::clean(path_err.path) == filepath::clean(file) {
                    fmt::fprintf(os::stderr, "%v\n", file)
                } else {
                    if is_go_binary_candidate(file, info) {
                        fmt::fprintf(os::stderr, "%s: %v\n", file, err)
                    }
                }
            }
        }
        return false
    }
    if *version_m and *version_json {
        let (bs, err) = json::marshal_indent(bi, "", "\t")
        if err != nil {
            base::fatal(err)
        }
        fmt::printf("%s\n", bs)
        return true
    }
    fmt::printf("%s: %s\n", file, bi.go_version)
    bi.go_version = ""
    let mod = bi.string()
    if *version_m and mod.length() > 0 {
        fmt::printf("\t%s\n", strings::replace_all(mod[..<mod.length() - 1], "\n", "\n\t"))
    }
    return true
}
