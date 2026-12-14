// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/script.go
module vcweb

import bufio
import bytes
import cmd.internal.script
import context
import errors
import fmt
import internal.txtar
import io
import log
import net.http
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings
import time
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"
import "golang.org/x/mod/zip"

// new_script_engine returns a script engine augmented with commands for
// reproducing version-control repositories by replaying commits.
function new_script_engine() -> &script::Engine {
    let mutable conds = script::default_conds()
    let add = function(name: string, cond: script::Cond) {
        {
            let (_, ok) = conds[name]
            if ok {
                panic(fmt::sprintf("condition %q is already registered", name))
            }
        }
        conds[name] = cond
    }
    add("git-sha256", script::once_condition("the local 'git' version is recent enough to support sha256 object/commit hashes", git_supports_sha256))
    let interrupt = function(mutable cmd: &exec::Cmd) -> Error {
        return cmd.process.signal(os::interrupt)
    }
    let grace_period = 30 * time::SECOND
    let mutable cmds = script::default_cmds()
    cmds["at"] = script_at()
    cmds["fossil"] = script::program("fossil", interrupt, grace_period)
    cmds["git"] = script::program("git", interrupt, grace_period)
    cmds["hg"] = script::program("hg", interrupt, grace_period)
    cmds["handle"] = script_handle()
    cmds["modzip"] = script_modzip()
    cmds["skip"] = script_skip()
    cmds["status"] = script_status()
    cmds["svnadmin"] = script::program("svnadmin", interrupt, grace_period)
    cmds["svn"] = script::program("svn", interrupt, grace_period)
    cmds["unquote"] = script_unquote()
    return &script::Engine { cmds: cmds, conds: conds }
}

// Server.load_script interprets the given script content using the vcweb script engine.
// loadScript always returns either a non-nil handler or a non-nil error.
// The script content must be a txtar archive with a comment containing a script
// with exactly one "handle" command and zero or more VCS commands to prepare
// the repository to be served.
function (mutable s: &Server).load_script(ctx: context::Context, mutable logger: &log::Logger, script_path: string, script_content: [byte], work_dir: string) -> (http::Handler, Error) {
    let ar = txtar::parse(script_content)
    {
        let err = os::mkdir_all(work_dir, 0o755)
        if err != nil {
            return (nil, err)
        }
    }
    let (mutable st, mutable err) = s.new_state(ctx, work_dir)
    if err != nil {
        return (nil, err)
    }
    {
        let err = st.extract_files(ar)
        if err != nil {
            return (nil, err)
        }
    }
    let script_name = filepath::base(script_path)
    let mutable script_log = &strings::Builder {}
    err = s.engine.execute(st, script_name, bufio::new_reader(bytes::new_reader(ar.comment)), script_log)
    let close_err = st.close_and_wait(script_log)
    logger.printf("%s:", script_name)
    io::write_string(logger.writer(), script_log.string())
    io::write_string(logger.writer(), "\n")
    if err != nil {
        return (nil, err)
    }
    if close_err != nil {
        return (nil, err)
    }
    let mutable sc: &ScriptCtx = nil
    (sc, err) = get_script_ctx(st)
    if err != nil {
        return (nil, err)
    }
    if sc.handler == nil {
        return (nil, errors::new("script completed without setting handler"))
    }
    return (sc.handler, nil)
}

// Server.new_state returns a new script.State for executing scripts in workDir.
function (s: &Server).new_state(mutable ctx: context::Context, work_dir: string) -> (&script::State, Error) {
    ctx = &ScriptCtx { context: ctx, server: s }
    let (st, err) = script::new_state(ctx, work_dir, s.env)
    if err != nil {
        return (nil, err)
    }
    return (st, nil)
}

// script_environ returns a new environment that attempts to provide predictable
// behavior for the supported version-control tools.
function script_environ(home_dir: string) -> [string] {
    let mutable env = [
        "USER=gopher", home_env_name() + "=" + home_dir, "GIT_CONFIG_NOSYSTEM=1",
        "HGRCPATH=" + filepath::join(home_dir, ".hgrc"), "HGENCODING=utf-8"
    ]
    for k in [
        path_env_name(), temp_env_name(), "SYSTEMROOT", "WINDIR", "ComSpec", "DYLD_LIBRARY_PATH",
        "LD_LIBRARY_PATH", "LIBRARY_PATH", "PYTHONPATH"
    ] {
        {
            let (v, ok) = os::lookup_env(k)
            if ok {
                env = env.appending(k + "=" + v)
            }
        }
    }
    if os::getenv("GO_BUILDER_NAME") != "" or os::getenv("GIT_TRACE_CURL") == "1" {
        env = env.appending_all(["GIT_TRACE_CURL=1", "GIT_TRACE_CURL_NO_DATA=1", "GIT_REDACT_COOKIES=o,SSO,GSSO_Uberproxy"])
    }
    return env
}

// home_env_name returns the environment variable used by os.UserHomeDir
// to locate the user's home directory.
function home_env_name() -> string {
    when runtime::GOOS is {
        "windows" => {
            return "USERPROFILE"
        }
        "plan9" => {
            return "home"
        }
        _ => {
            return "HOME"
        }
    }
}

// temp_env_name returns the environment variable used by os.TempDir
// to locate the default directory for temporary files.
function temp_env_name() -> string {
    when runtime::GOOS is {
        "windows" => {
            return "TMP"
        }
        "plan9" => {
            return "TMPDIR"
        }
        _ => {
            return "TMPDIR"
        }
    }
}

// path_env_name returns the environment variable used by exec.LookPath to
// identify directories to search for executables.
function path_env_name() -> string {
    when runtime::GOOS is {
        "plan9" => {
            return "path"
        }
        _ => {
            return "PATH"
        }
    }
}

// A scriptCtx is a context.Context that stores additional state for script
// commands.
struct ScriptCtx {
    export context: context::Context,
    server: &Server,
    commit_time: time::Time,
    handler_name: string,
    handler: http::Handler,
}

export function (self_recv: ScriptCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: ScriptCtx).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: ScriptCtx).err() -> Error {
    return self_recv.context.err()
}

// ScriptCtxKey is the key associating the *scriptCtx in a script's Context..
struct ScriptCtxKey {}

export function (sc: &ScriptCtx).value(key: any) -> any {
    if key == ScriptCtxKey {} {
        return sc
    }
    return sc.context.value(key)
}

function get_script_ctx(mutable st: &script::State) -> (&ScriptCtx, Error) {
    let (sc, ok) = try_as<&ScriptCtx>(st.context().value(ScriptCtxKey {}))
    if not ok {
        return (nil, errors::new("scriptCtx not found in State.Context"))
    }
    return (sc, nil)
}

function script_at() -> script::Cmd {
    return script::command(script::CmdUsage { summary: "set the current commit time for all version control systems", args: "time", detail: ["The argument must be an absolute timestamp in RFC3339 format."] }, function(mutable st: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        if args.length() != 1 {
            return (nil, script::err_usage)
        }
        let (mutable sc, mutable err) = get_script_ctx(st)
        if err != nil {
            return (nil, err)
        }
        (sc.commit_time, err) = time::parse_in_location(time::RFC3339, args[0], time::utc)
        if err == nil {
            st.setenv("GIT_COMMITTER_DATE", args[0])
            st.setenv("GIT_AUTHOR_DATE", args[0])
        }
        return (nil, err)
    })
}

function script_handle() -> script::Cmd {
    return script::command(script::CmdUsage { summary: "set the HTTP handler that will serve the script's output", args: "handler [dir]", detail: ["The handler will be passed the script's current working directory and environment as arguments.", "Valid handlers include 'dir' (for general http.Dir serving), 'fossil', 'git', and 'hg'"] }, function(mutable st: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        if args.length() == 0 or args.length() > 2 {
            return (nil, script::err_usage)
        }
        let (mutable sc, mutable err) = get_script_ctx(st)
        if err != nil {
            return (nil, err)
        }
        if sc.handler != nil {
            return (nil, fmt::errorf("server handler already set to %s", sc.handler_name))
        }
        let name = args[0]
        let (h, ok) = sc.server.vcs_handlers[name]
        if not ok {
            return (nil, fmt::errorf("unrecognized VCS %q", name))
        }
        sc.handler_name = name
        if not h.available() {
            return (nil, ServerNotInstalledError { name: name })
        }
        let mutable dir = st.getwd()
        if args.length() >= 2 {
            dir = st.path(args[1])
        }
        (sc.handler, err) = h.handler(dir, st.environ(), sc.server.logger)
        return (nil, err)
    })
}

function script_modzip() -> script::Cmd {
    return script::command(script::CmdUsage { summary: "create a Go module zip file from a directory", args: "zipfile path@version dir" }, function(mutable st: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        let mutable err: Error = nil
        if args.length() != 3 {
            return (nil, script::err_usage)
        }
        let zip_path = st.path(args[0])
        let (m_path, version, ok) = strings::cut(args[1], "@")
        if not ok {
            return (nil, script::err_usage)
        }
        let dir = st.path(args[2])
        {
            let err = os::mkdir_all(filepath::dir(zip_path), 0o755)
            if err != nil {
                return (nil, err)
            }
        }
        let mutable f: &os::File = nil
        (f, err) = os::create(zip_path)
        if err != nil {
            return (nil, err)
        }
        defer function() {
            {
                let close_err = f.close()
                if err == nil {
                    err = close_err
                }
            }
        }()
        return (nil, zip::create_from_dir(f, module_val::Version { path: m_path, version: version }, dir))
    })
}

function script_skip() -> script::Cmd {
    return script::command(script::CmdUsage { summary: "skip the current test", args: "[msg]" }, function(_: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        if args.length() > 1 {
            return (nil, script::err_usage)
        }
        if args.length() == 0 {
            return (nil, SkipError { msg: "" })
        }
        return (nil, SkipError { msg: args[0] })
    })
}

struct StatusWriter {
    export response_writer: http::ResponseWriter,
    status: integer,
}

export function (self_recv: StatusWriter).header() -> http::Header {
    return self_recv.response_writer.header()
}

export function (self_recv: StatusWriter).write(p_0: [byte]) -> (integer, Error) {
    return self_recv.response_writer.write(p_0)
}

export function (w: &StatusWriter).write_header(code: integer) {
    w.response_writer.write_header(w.status)
}

struct StatusCodeHandler {
    handler: http::Handler,
    status_code: integer,
}

export function (h: &StatusCodeHandler).serve_http(w: http::ResponseWriter, r: &http::Request) {
    h.handler.serve_http(&StatusWriter { response_writer: w, status: h.status_code }, r)
}

function script_status() -> script::Cmd {
    return script::command(script::CmdUsage { summary: "set the HTTP status code for the handler", args: "code" }, function(st: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        if args.length() != 1 {
            return (nil, script::err_usage)
        }
        let (mutable sc, mutable err) = get_script_ctx(st)
        if err != nil {
            return (nil, err)
        }
        if sc.handler == nil {
            return (nil, errors::new("status command must be called after handle"))
        }
        let mutable code: integer = 0
        (code, err) = strconv::atoi(args[0])
        if err != nil {
            return (nil, err)
        }
        sc.handler = &StatusCodeHandler { handler: sc.handler, status_code: code }
        return (nil, nil)
    })
}

export struct SkipError {
    export msg: string,
}

export function (s: SkipError).error() -> string {
    if s.msg == "" {
        return "skip"
    }
    return s.msg
}

function script_unquote() -> script::Cmd {
    return script::command(script::CmdUsage { summary: "unquote the argument as a Go string", args: "string" }, function(st: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        if args.length() != 1 {
            return (nil, script::err_usage)
        }
        let (s, err) = strconv::unquote("\"" + args[0] + "\"")
        if err != nil {
            return (nil, err)
        }
        let wait = function(_: &script::State) -> (string, string, Error) {
            return (s, "", nil)
        }
        return (wait, nil)
    })
}

// Capture the major, minor and (optionally) patch version, but ignore anything later
let mutable git_vers_line_extract = regexp::must_compile("git version\\s+(\\d+\\.\\d+(?:\\.\\d+)?)")

function git_version() -> (string, Error) {
    let (git_out, run_err) = exec::command("git", "version").combined_output()
    if run_err != nil {
        return ("v0", fmt::errorf("failed to execute git version: %w", run_err))
    }
    let matches = git_vers_line_extract.find_submatch(git_out)
    if matches.length() < 2 {
        return ("v0", fmt::errorf("git version extraction regexp did not match version line: %q", git_out))
    }
    return ("v" + (matches[1] as string), nil)
}

function has_at_least_git_version(min_vers: string) -> (boolean, Error) {
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        return (false, git_vers_err)
    }
    return (semver::compare(min_vers, git_vers) <= 0, nil)
}

function git_supports_sha256() -> (boolean, Error) {
    return has_at_least_git_version("v2.29")
}
