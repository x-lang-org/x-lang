// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bug implements the “go bug” command.

// Translated from go1.27.5 src/cmd/go/internal/bug/bug.go
module bug

import bytes
import context
import fmt
import io
import net.url as urlpkg
import os
import os.exec
import path.filepath
import regexp
import runtime
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.envcmd
import cmd.go.internal.modload
import cmd.go.internal.web
import cmd.go.internal.work

export let mutable cmd_bug = &base::Command {
    run: run_bug,
    usage_line: "go bug",
    short: "start a bug report",
    long: "\nBug opens the default browser and starts a new bug report.\nThe report includes useful system information.\n\t",
}

function init() {
    cmd_bug.flag.bool_var(&cfg::build_v, "v", false, "")
    base::add_chdir_flag(&cmd_bug.flag)
}

function run_bug(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let module_loader = modload::new_loader()
    if args.length() > 0 {
        base::fatalf("go: bug takes no arguments")
    }
    work::build_init(module_loader)
    let mutable buf = strings::Builder {}
    buf.write_string(BUG_HEADER)
    print_go_version(&buf)
    buf.write_string("### Does this issue reproduce with the latest release?\n\n\n")
    print_env_details(module_loader, &buf)
    buf.write_string(BUG_FOOTER)
    let body = buf.string()
    let url = "https://github.com/golang/go/issues/new?body=" + urlpkg::query_escape(body)
    if not web::open_browser(url) {
        fmt::print("Please file a new issue at golang.org/issue/new using this template:\n\n")
        fmt::print(body)
    }
}

const BUG_HEADER = "<!-- Please answer these questions before submitting your issue. Thanks! -->\n\n"

const BUG_FOOTER = "### What did you do?\n\n<!--\nIf possible, provide a recipe for reproducing the error.\nA complete runnable program is good.\nA link on go.dev/play is best.\n-->\n\n\n\n### What did you see happen?\n\n\n\n### What did you expect to see?\n\n"

function print_go_version(w: io::Writer) {
    fmt::fprintf(w, "### What version of Go are you using (`go version`)?\n\n")
    fmt::fprintf(w, "<pre>\n")
    fmt::fprintf(w, "$ go version\n")
    fmt::fprintf(w, "go version %s %s/%s\n", runtime::version(), runtime::GOOS, runtime::GOARCH)
    fmt::fprintf(w, "</pre>\n")
    fmt::fprintf(w, "\n")
}

function print_env_details(ld: &modload::Loader, w: io::Writer) {
    fmt::fprintf(w, "### What operating system and processor architecture are you using (`go env`)?\n\n")
    fmt::fprintf(w, "<details><summary><code>go env</code> Output</summary><br><pre>\n")
    fmt::fprintf(w, "$ go env\n")
    print_go_env(ld, w)
    print_go_details(w)
    print_os_details(w)
    print_c_details(w)
    fmt::fprintf(w, "</pre></details>\n\n")
}

function print_go_env(ld: &modload::Loader, w: io::Writer) {
    let mutable env = envcmd::mk_env()
    env = env.extend(envcmd::extra_env_vars(ld))
    env = env.extend(envcmd::extra_env_vars_costly(ld))
    envcmd::print_env(w, env, false)
}

function print_go_details(w: io::Writer) {
    let gocmd = filepath::join(runtime::goroot(), "bin/go")
    print_cmd_out(w, "GOROOT/bin/go version: ", gocmd, "version")
    print_cmd_out(w, "GOROOT/bin/go tool compile -V: ", gocmd, "tool", "compile", "-V")
}

function print_os_details(w: io::Writer) {
    when runtime::GOOS is {
        "darwin" | "ios" => {
            print_cmd_out(w, "uname -v: ", "uname", "-v")
            print_cmd_out(w, "", "sw_vers")
        }
        "linux" => {
            print_cmd_out(w, "uname -sr: ", "uname", "-sr")
            print_cmd_out(w, "", "lsb_release", "-a")
            print_glibc_version(w)
        }
        "openbsd" | "netbsd" | "freebsd" | "dragonfly" => {
            print_cmd_out(w, "uname -v: ", "uname", "-v")
        }
        "illumos" | "solaris" => {
            print_cmd_out(w, "uname -srv: ", "/usr/bin/uname", "-srv")
            let (out, err) = os::read_file("/etc/release")
            if err == nil {
                fmt::fprintf(w, "/etc/release: %s\n", out)
            } else {
                if cfg::build_v {
                    fmt::printf("failed to read /etc/release: %v\n", err)
                }
            }
        }
    }
}

function print_c_details(w: io::Writer) {
    print_cmd_out(w, "lldb --version: ", "lldb", "--version")
    let mutable cmd = exec::command("gdb", "--version")
    let (out, err) = cmd.output()
    if err == nil {
        fmt::fprintf(w, "gdb --version: %s\n", first_line(out))
    } else {
        if cfg::build_v {
            fmt::printf("failed to run gdb --version: %v\n", err)
        }
    }
}

// print_cmd_out prints the output of running the given command.
// It ignores failures; 'go bug' is best effort.
function print_cmd_out(w: io::Writer, prefix: string, path: string, args: [string]...) {
    let mutable cmd = exec::command(path, args...)
    let (out, err) = cmd.output()
    if err != nil {
        if cfg::build_v {
            fmt::printf("%s %s: %v\n", path, strings::join(args, " "), err)
        }
        return
    }
    fmt::fprintf(w, "%s%s\n", prefix, bytes::trim_space(out))
}

// first_line returns the first line of a given byte slice.
function first_line(mutable buf: [byte]) -> [byte] {
    let idx = bytes::index_byte(buf, '\n')
    if idx > 0 {
        buf = buf[..<idx]
    }
    return bytes::trim_space(buf)
}

// print_glibc_version prints information about the glibc version.
// It ignores failures.
function print_glibc_version(w: io::Writer) {
    let (tempdir, mutable err) = os::mkdir_temp("", "")
    if err != nil {
        return
    }
    let src = "int main() {}" as [byte]
    let srcfile = filepath::join(tempdir, "go-bug.c")
    let outfile = filepath::join(tempdir, "go-bug")
    err = os::write_file(srcfile, src, 0o644)
    if err != nil {
        return
    }
    defer os::remove(srcfile)
    let mutable cmd = exec::command("gcc", "-o", outfile, srcfile)
    {
        (_, err) = cmd.combined_output()
        if err != nil {
            return
        }
    }
    defer os::remove(outfile)
    cmd = exec::command("ldd", outfile)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        return
    }
    let mutable re = regexp::must_compile("libc\\.so[^ ]* => ([^ ]+)")
    let m = re.find_string_submatch(out as string)
    if m == nil {
        return
    }
    cmd = exec::command(m[1])
    (out, err) = cmd.output()
    if err != nil {
        return
    }
    fmt::fprintf(w, "%s: %s\n", m[1], first_line(out))
    {
        let idx = bytes::index_byte(out, '\n')
        if bytes::contains(out, "musl" as [byte]) and idx > -1 {
            fmt::fprintf(w, "%s\n", first_line(out[idx + 1..]))
        }
    }
}
