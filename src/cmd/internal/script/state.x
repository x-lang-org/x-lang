// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/script/state.go
module script

import bytes
import context
import fmt
import internal.txtar
import io
import io.fs
import os
import os.exec as exec_pkg
import path.filepath
import regexp
import strings

// A State encapsulates the current state of a running script engine,
// including the script environment and any running background commands.
export struct State {
    engine: &Engine,
    ctx: context::Context,
    cancel: context::CancelFunc,
    file: string,
    log: bytes::Buffer,
    workdir: string,
    pwd: string,
    env: [string],
    env_map: {string: string},
    stdout_field: string,
    stderr_field: string,
    background: [BackgroundCmd],
}

struct BackgroundCmd {
    command: &Command,
    wait: WaitFunc,
}

// new_state returns a new State permanently associated with ctx, with its
// initial working directory in workdir and its initial environment set to
// initialEnv (or os.Environ(), if initialEnv is nil).
// The new State also contains pseudo-environment-variables for
// ${/} and ${:} (for the platform's path and list separators respectively),
// but does not pass those to subprocesses.
export function new_state(mutable ctx: context::Context, workdir: string, initial_env: [string]) -> (&State, Error) {
    let (abs_work, err) = filepath::abs(workdir)
    if err != nil {
        return (nil, err)
    }
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_cancel(ctx)
    let env = clean_env(initial_env, abs_work)
    let mutable env_map = ({string: string})::with_capacity(env.length())
    env_map["/"] = os::PATH_SEPARATOR as string
    env_map[":"] = os::PATH_LIST_SEPARATOR as string
    for kv in env {
        {
            let (k, v, ok) = strings::cut(kv, "=")
            if ok {
                env_map[k] = v
            }
        }
    }
    let mutable s = &State { ctx: ctx, cancel: cancel, workdir: abs_work, pwd: abs_work, env: env, env_map: env_map }
    s.setenv("PWD", abs_work)
    return (s, nil)
}

// State.close_and_wait cancels the State's Context and waits for any background commands to
// finish. If any remaining background command ended in an unexpected state,
// Close returns a non-nil error.
export function (mutable s: &State).close_and_wait(log: io::Writer) -> Error {
    s.cancel()
    let (wait_1, mutable err) = wait().run(s)
    if wait_1 != nil {
        panic("script: internal error: Wait unexpectedly returns its own WaitFunc")
    }
    {
        let flush_err = s.flush_log(log)
        if err == nil {
            err = flush_err
        }
    }
    return err
}

// State.chdir changes the State's working directory to the given path.
export function (mutable s: &State).chdir(path: string) -> Error {
    let dir = s.path(path)
    {
        let (_, err) = os::stat(dir)
        if err != nil {
            return &fs::PathError { op: "Chdir", path: dir, err: err }
        }
    }
    s.pwd = dir
    s.setenv("PWD", dir)
    return nil
}

// State.context returns the Context with which the State was created.
export function (s: &State).context() -> context::Context {
    return s.ctx
}

// State.environ returns a copy of the current script environment,
// in the form "key=value".
export function (s: &State).environ() -> [string] {
    return (nil as [string]).extend(s.env)
}

// State.expand_env replaces ${var} or $var in the string according to the values of
// the environment variables in s. References to undefined variables are
// replaced by the empty string.
export function (s: &State).expand_env(str: string, in_regexp: boolean) -> string {
    return os::expand(str, function(key: string) -> string {
        let mutable e = s.env_map[key]
        if in_regexp {
            e = regexp::quote_meta(e)
        }
        return e
    })
}

// State.extract_files extracts the files in ar to the state's current directory,
// expanding any environment variables within each name.
// The files must reside within the working directory with which the State was
// originally created.
export function (mutable s: &State).extract_files(ar: &txtar::Archive) -> Error {
    let mutable wd = s.workdir
    if wd == "" {
        panic("s.workdir is unexpectedly empty")
    }
    if not os::is_path_separator(wd[wd.length() - 1]) {
        wd += filepath::SEPARATOR as string
    }
    for f in ar.files {
        let name = s.path(s.expand_env(f.name, false))
        if not strings::has_prefix(name, wd) {
            return fmt::errorf("file %#q is outside working directory", f.name)
        }
        {
            let err = os::mkdir_all(filepath::dir(name), 0o777)
            if err != nil {
                return err
            }
        }
        {
            let err = os::write_file(name, f.data, 0o666)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// State.getwd returns the directory in which to run the next script command.
export function (s: &State).getwd() -> string {
    return s.pwd
}

// State.logf writes output to the script's log without updating its stdout or stderr
// buffers. (The output log functions as a kind of meta-stderr.)
export function (mutable s: &State).logf(format: string, args: [any]...) {
    fmt::fprintf(&s.log, format, args...)
}

// State.flush_log writes the contents of the script's log to w and clears the log.
function (mutable s: &State).flush_log(w: io::Writer) -> Error {
    let (_, err) = w.write(s.log.bytes())
    s.log.reset()
    return err
}

// State.lookup_env retrieves the value of the environment variable in s named by the key.
export function (s: &State).lookup_env(key: string) -> (string, boolean) {
    let (v, ok) = s.env_map[key]
    return (v, ok)
}

// State.path returns the absolute path in the host operating system for a
// script-based (generally slash-separated and relative) path.
export function (s: &State).path(path: string) -> string {
    if filepath::is_abs(path) {
        return filepath::clean(path)
    }
    return filepath::join(s.pwd, path)
}

// State.setenv sets the value of the environment variable in s named by the key.
export function (mutable s: &State).setenv(key: string, value: string) -> Error {
    s.env = clean_env(s.env.appending(key + "=" + value), s.pwd)
    s.env_map[key] = value
    return nil
}

// State.stdout returns the stdout output of the last command run,
// or the empty string if no command has been run.
export function (s: &State).stdout() -> string {
    return s.stdout_field
}

// State.stderr returns the stderr output of the last command run,
// or the empty string if no command has been run.
export function (s: &State).stderr() -> string {
    return s.stderr_field
}

// clean_env returns a copy of env with any duplicates removed in favor of
// later values and any required system variables defined.
// If env is nil, cleanEnv copies the environment from os.Environ().
function clean_env(env: [string], pwd: string) -> [string] {
    let mutable cmd = &exec_pkg::Cmd { env: env }
    cmd.dir = pwd
    return cmd.environ()
}
