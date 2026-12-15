// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package codehost defines the interface implemented by a code hosting source,
// along with support code for use by implementations.

// X 0.0.1 — src/cmd/go/internal/modfetch/codehost/codehost.x
module codehost

import bytes
import context
import crypto.sha256
import fmt
import io
import io.fs
import os
import os.exec
import path.filepath
import strings
import sync
import time
import cmd.go.internal.cfg
import cmd.go.internal.lockedfile
import cmd.go.internal.str
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

export const MAX_GO_MOD = 16 << 20

export const MAX_LICENSE = 16 << 20

export const MAX_ZIP_FILE = 500 << 20

// A Repo represents a code hosting source.
// Typical implementations include local version control repositories,
// remote version control servers, and code hosting sites.
// A Repo must be safe for simultaneous use by multiple tasks,
// and callers must not modify returned values, which may be cached and shared.
export interface Repo {
    function check_reuse(ctx: context::Context, old: &Origin, subdir: string) -> Error
    function tags(ctx: context::Context, prefix: string) -> (&Tags, Error)
    function stat(ctx: context::Context, rev: string) -> (&RevInfo, Error)
    function latest(ctx: context::Context) -> (&RevInfo, Error)
    function read_file(ctx: context::Context, rev: string, file: string, max_size: int64) -> ([byte], Error)
    function read_zip(ctx: context::Context, rev: string, subdir: string, max_size: int64) -> (io::ReadCloser, Error)
    function recent_tag(ctx: context::Context, rev: string, prefix: string, allowed: (string) -> boolean) -> (string, Error)
    function descends_from(ctx: context::Context, rev: string, tag: string) -> (boolean, Error)
}

// An Origin describes the provenance of a given repo method result.
// It can be passed to CheckReuse (usually in a different go command invocation)
// to see whether the result remains up-to-date.
export struct Origin {
    export vcs: string `json:",omitempty"`,
    export url: string `json:",omitempty"`,
    export subdir: string `json:",omitempty"`,
    export hash: string `json:",omitempty"`,
    export tag_prefix: string `json:",omitempty"`,
    export tag_sum: string `json:",omitempty"`,
    export ref: string `json:",omitempty"`,
    export repo_sum: string `json:",omitempty"`,
}

// A Tags describes the available tags in a code repository.
export struct Tags {
    export origin: &Origin,
    export list: [Tag],
}

// A Tag describes a single tag in a code repository.
export struct Tag {
    export name: string,
    export hash: string,
}

// is_origin_tag reports whether tag should be preserved
// in the Tags method's Origin calculation.
// We can safely ignore tags that are not look like pseudo-versions,
// because ../coderepo.go's (*codeRepo).Versions ignores them too.
// We can also ignore non-semver tags, but we have to include semver
// tags with extra suffixes, because the pseudo-version base finder uses them.
function is_origin_tag(tag: string) -> boolean {
    let c = semver::canonical(tag)
    return c != "" and strings::has_prefix(tag, c) and not module_val::is_pseudo_version(tag)
}

// A RevInfo describes a single revision in a source code repository.
export struct RevInfo {
    export origin: &Origin,
    export name: string,
    export short: string,
    export version: string,
    export time: time::Time,
    export tags: [string],
}

// UnknownRevisionError is an error equivalent to fs.ErrNotExist, but for a
// revision rather than a file.
export struct UnknownRevisionError {
    export rev: string,
}

export function (e: &UnknownRevisionError).error() -> string {
    return "unknown revision " + e.rev
}

export function (UnknownRevisionError).is(err: Error) -> boolean {
    return err == fs::err_not_exist
}

// err_no_commits is an error equivalent to fs.ErrNotExist indicating that a given
// repository or module contains no commits.
export let err_no_commits: Error = NoCommitsError {}

struct NoCommitsError {}

export function (NoCommitsError).error() -> string {
    return "no commits"
}

export function (NoCommitsError).is(err: Error) -> boolean {
    return err == fs::err_not_exist
}

// all_hex reports whether the revision rev is entirely lower-case hexadecimal digits.
export function all_hex(rev: string) -> boolean {
    {
        let mutable i = 0
        while i < rev.length() {
            let c = rev[i]
            if ('0' <= c and c <= '9') or ('a' <= c and c <= 'f') {
                i += 1
                continue
            }
            return false
            i += 1
        }
    }
    return true
}

// shorten_sha1 shortens a SHA1 hash (40 hex digits) to the canonical length
// used in pseudo-versions (12 hex digits).
export function shorten_sha1(rev: string) -> string {
    if all_hex(rev) and rev.length() == 40 {
        return rev[..<12]
    }
    return rev
}

// work_dir returns the name of the cached work directory to use for the
// given repository type and name.
export function work_dir(ctx: context::Context, typ: string, name: string) -> (string, string, Error) {
    let mutable dir: string = ""
    let mutable lockfile: string = ""
    let mutable err: Error = nil
    if cfg::gomodcache == "" {
        return ("", "", fmt::errorf("neither GOPATH nor GOMODCACHE are set"))
    }
    if strings::contains(typ, ":") {
        return ("", "", fmt::errorf("codehost.WorkDir: type cannot contain colon"))
    }
    let key = typ + ":" + name
    dir = filepath::join(cfg::gomodcache, "cache/vcs", fmt::sprintf("%x", sha256::sum256(key as [byte])))
    let (x_log, build_x) = cfg::build_x_writer(ctx)
    if build_x {
        fmt::fprintf(x_log, "mkdir -p %s # %s %s\n", filepath::dir(dir), typ, name)
    }
    {
        let err = os::mkdir_all(filepath::dir(dir), 0o777)
        if err != nil {
            return ("", "", err)
        }
    }
    lockfile = dir + ".lock"
    if build_x {
        fmt::fprintf(x_log, "# lock %s\n", lockfile)
    }
    let (unlock, _re_0_1) = lockedfile::mutex_at(lockfile).lock()
    err = _re_0_1
    if err != nil {
        return ("", "", fmt::errorf("codehost.WorkDir: can't find or create lock file: %v", err))
    }
    defer unlock()
    let (data, _re_1_1) = os::read_file(dir + ".info")
    err = _re_1_1
    let (info, err2) = os::stat(dir)
    if err == nil and err2 == nil and info.is_dir() {
        let have = strings::trim_suffix(data as string, "\n")
        if have != key {
            return ("", "", fmt::errorf("%s exists with wrong content (have %q want %q)", dir + ".info", have, key))
        }
        if build_x {
            fmt::fprintf(x_log, "# %s for %s %s\n", dir, typ, name)
        }
        return (dir, lockfile, nil)
    }
    if x_log != nil {
        fmt::fprintf(x_log, "mkdir -p %s # %s %s\n", dir, typ, name)
    }
    os::remove_all(dir)
    {
        let err = os::mkdir_all(dir, 0o777)
        if err != nil {
            return ("", "", err)
        }
    }
    {
        let err = os::write_file(dir + ".info", key as [byte], 0o666)
        if err != nil {
            os::remove_all(dir)
            return ("", "", err)
        }
    }
    return (dir, lockfile, nil)
}

export struct RunError {
    export cmd: string,
    export err: Error,
    export stderr: [byte],
    export help_text: string,
}

export function (e: &RunError).error() -> string {
    let mutable text = e.cmd + ": " + e.err.error()
    let stderr = bytes::trim_right(e.stderr, "\n")
    if stderr.length() > 0 {
        text += ":\n\t" + strings::replace_all(stderr as string, "\n", "\n\t")
    }
    if e.help_text.length() > 0 {
        text += "\n" + e.help_text
    }
    return text
}

let mutable dir_lock: sync::Map

export struct RunArgs {
    cmdline: [any],
    dir: string,
    local: boolean,
    env: [string],
    stdin: io::Reader,
}

// run runs the command line in the given directory
// (an empty dir means the current directory).
// It returns the standard output and, for a non-zero exit,
// a *RunError indicating the command, exit status, and standard error.
// Standard error is unavailable for commands that exit successfully.
export function run(ctx: context::Context, dir: string, cmdline: [any]...) -> ([byte], Error) {
    return run_inner(ctx, RunArgs { cmdline: cmdline, dir: dir })
}

// run_with_args is the same as Run but it also accepts additional arguments.
export function run_with_args(ctx: context::Context, args: RunArgs) -> ([byte], Error) {
    return run_inner(ctx, args)
}

// bash_quoter escapes characters that have special meaning in double-quoted strings in the bash shell.
// See https://www.gnu.org/software/bash/manual/html_node/Double-Quotes.html.
let mutable bash_quoter = strings::new_replacer("\"", "\\\"", "$", "\\$", "`", "\\`", "\\", "\\\\")

function run_inner(ctx: context::Context, args: RunArgs) -> ([byte], Error) {
    if args.dir != "" {
        let (mutable mu_iface, ok) = dir_lock.load(args.dir)
        if not ok {
            (mu_iface, _) = dir_lock.load_or_store(args.dir, &sync::Mutex {})
        }
        let mutable mu = assert_as<&sync::Mutex>(mu_iface)
        mu.lock()
        defer mu.unlock()
    }
    let cmd = str::string_list(args.cmdline...)
    if os::getenv("TESTGOVCSREMOTE") == "panic" and not args.local {
        panic(fmt::sprintf("use of remote vcs: %v", cmd))
    }
    {
        let (x_log, ok) = cfg::build_x_writer(ctx)
        if ok {
            let mutable text = &strings::Builder {}
            if args.dir != "" {
                text.write_string("cd ")
                text.write_string(args.dir)
                text.write_string("; ")
            }
            for (i, arg) in cmd {
                if i > 0 {
                    text.write_byte(' ')
                }
                when {
                    strings::contains_any(arg, "'") => {
                        text.write_byte('"')
                        text.write_string(bash_quoter.replace(arg))
                        text.write_byte('"')
                    }
                    strings::contains_any(arg, "$`\\*?[\"\t\n\v\f\r \u0085\u00a0") => {
                        text.write_byte('\'')
                        text.write_string(arg)
                        text.write_byte('\'')
                    }
                    _ => {
                        text.write_string(arg)
                    }
                }
            }
            fmt::fprintf(x_log, "%s\n", text)
            let start = time::now()
            defer function() {
                fmt::fprintf(x_log, "%.3fs # %s\n", time::since(start).seconds(), text)
            }()
        }
    }
    let mutable stderr = bytes::Buffer {}
    let mutable stdout = bytes::Buffer {}
    let mutable c = exec::command_context(ctx, cmd[0], cmd[1..]...)
    c.cancel = function() -> Error {
        return c.process.signal(os::interrupt)
    }
    c.dir = args.dir
    c.stdin = args.stdin
    c.stderr = &stderr
    c.stdout = &stdout
    c.env = c.environ().extend(args.env)
    let mutable err = c.run()
    if err != nil {
        err = &RunError { cmd: strings::join(cmd, " ") + " in " + args.dir, stderr: stderr.bytes(), err: err }
    }
    return (stdout.bytes(), err)
}
