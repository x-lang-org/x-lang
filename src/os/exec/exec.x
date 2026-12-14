// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package exec runs external commands. It wraps os.StartProcess to make it
// easier to remap stdin and stdout, connect I/O with pipes, and do other
// adjustments.
//
// Unlike the "system" library call from C and other languages, the
// os/exec package intentionally does not invoke the system shell and
// does not expand any glob patterns or handle other expansions,
// pipelines, or redirections typically done by shells. The package
// behaves more like C's "exec" family of functions. To expand glob
// patterns, either call the shell directly, taking care to escape any
// dangerous input, or use the [path/filepath] package's Glob function.
// To expand environment variables, use package os's ExpandEnv.
//
// Note that the examples in this package assume a Unix system.
// They may not run on Windows, and they do not run in the Go Playground
// used by go.dev and pkg.go.dev.
//
// # Executables in the current directory
//
// The functions [Command] and [LookPath] look for a program
// in the directories listed in the current path, following the
// conventions of the host operating system.
// Operating systems have for decades included the current
// directory in this search, sometimes implicitly and sometimes
// configured explicitly that way by default.
// Modern practice is that including the current directory
// is usually unexpected and often leads to security problems.
//
// To avoid those security problems, as of Go 1.19, this package will not resolve a program
// using an implicit or explicit path entry relative to the current directory.
// That is, if you run [LookPath]("go"), it will not successfully return
// ./go on Unix nor .\go.exe on Windows, no matter how the path is configured.
// Instead, if the usual path algorithms would result in that answer,
// these functions return an error err satisfying [errors.Is](err, [ErrDot]).
//
// For example, consider these two program snippets:
//
//	path, err := exec.LookPath("prog")
//	if err != nil {
//		log.Fatal(err)
//	}
//	use(path)
//
// and
//
//	cmd := exec.Command("prog")
//	if err := cmd.Run(); err != nil {
//		log.Fatal(err)
//	}
//
// These will not find and run ./prog or .\prog.exe,
// no matter how the current path is configured.
//
// Code that always wants to run a program from the current directory
// can be rewritten to say "./prog" instead of "prog".
//
// Code that insists on including results from relative path entries
// can instead override the error using an errors.Is check:
//
//	path, err := exec.LookPath("prog")
//	if errors.Is(err, exec.ErrDot) {
//		err = nil
//	}
//	if err != nil {
//		log.Fatal(err)
//	}
//	use(path)
//
// and
//
//	cmd := exec.Command("prog")
//	if errors.Is(cmd.Err, exec.ErrDot) {
//		cmd.Err = nil
//	}
//	if err := cmd.Run(); err != nil {
//		log.Fatal(err)
//	}
//
// Setting the environment variable GODEBUG=execerrdot=0
// disables generation of ErrDot entirely, temporarily restoring the pre-Go 1.19
// behavior for programs that are unable to apply more targeted fixes.
// A future version of Go may remove support for this variable.
//
// Before adding such overrides, make sure you understand the
// security implications of doing so.
// See https://go.dev/blog/path-security for more information.

// Translated from go1.27.5 src/os/exec/exec.go
module exec

import bytes
import context
import errors
import internal.godebug
import internal.syscall.execenv
import io
import os
import path.filepath
import runtime
import strconv
import strings
import sync.atomic
import syscall
import time

// ErrorValue is returned by `look_path` when it fails to classify a file as an
// executable.
export struct ErrorValue {
    export name: string,
    export err: Error,
}

export function (e: &ErrorValue).error() -> string {
    return "exec: " + strconv::quote(e.name) + ": " + e.err.error()
}

export function (e: &ErrorValue).unwrap() -> Error {
    return e.err
}

// err_wait_delay is returned by `Cmd.wait` if the process exits with a
// successful status code but its output pipes are not closed before the
// command's WaitDelay expires.
export let err_wait_delay = errors::new("exec: WaitDelay expired before I/O complete")

// WrappedError wraps an error without relying on fmt.Errorf.
struct WrappedError {
    prefix: string,
    err: Error,
}

export function (w: WrappedError).error() -> string {
    return w.prefix + ": " + w.err.error()
}

export function (w: WrappedError).unwrap() -> Error {
    return w.err
}

// Cmd represents an external command being prepared or run.
// A Cmd cannot be reused after calling its `Cmd.start`, `Cmd.run`,
// `Cmd.output`, or `Cmd.combined_output` methods.
export struct Cmd {
    export path: string,
    export args: [string],
    export env: [string],
    export dir: string,
    export stdin: io::Reader,
    export stdout: io::Writer,
    export stderr: io::Writer,
    export extra_files: [&os::File],
    export sys_proc_attr: &syscall::SysProcAttr,
    export process: &os::Process,
    export process_state: &os::ProcessState,
    ctx: context::Context,
    export err: Error,
    export cancel: () -> Error,
    export wait_delay: time::Duration,
    child_io_files: [io::Closer],
    parent_io_pipes: [io::Closer],
    goroutine: [() -> Error],
    goroutine_err: Channel<Error>,
    ctx_result: Channel<CtxResult>,
    created_by_stack: [byte],
    look_path_err: Error,
    cached_look_extensions: struct { in: string, out: string },
    start_called: int32,
}

// A ctxResult reports the result of watching the Context associated with a
// running command (and sending corresponding signals if needed).
struct CtxResult {
    err: Error,
    timer: &time::Timer,
}

let mutable execwait = godebug::new("#execwait")

let mutable execerrdot = godebug::new("execerrdot")

// command returns the `Cmd` struct to execute the named program with
// the given arguments.
// It sets only the Path and Args in the returned structure.
// If name contains no path separators, Command uses `look_path` to
// resolve name to a complete path if possible. Otherwise it uses name
// directly as Path.
// The returned Cmd's Args field is constructed from the command name
// followed by the elements of arg, so arg should not include the
// command name itself. For example, Command("echo", "hello").
// Args[0] is always name, not the possibly resolved Path.
// On Windows, processes receive the whole command line as a single string
// and do their own parsing. Command combines and quotes Args into a command
//line string with an algorithm compatible with applications using
// CommandLineToArgvW (which is the most common way). Notable exceptions are
// msiexec.exe and cmd.exe (and thus, all batch files), which have a different
// unquoting algorithm. In these or other similar cases, you can do the
// quoting yourself and provide the full command line in SysProcAttr.CmdLine,
// leaving Args empty.
export function command(name: string, arg: [string]...) -> &Cmd {
    let mutable cmd = &Cmd { path: name, args: [name].extend(arg) }
    {
        let v = execwait.value()
        if v != "" {
            if v == "2" {
                let mutable stack = ([byte])::with_length(1024)
                loop {
                    let n = runtime::stack(stack, false)
                    if n < stack.length() {
                        stack = stack[..<n]
                        break
                    }
                    stack = ([byte])::with_length(2 * stack.length())
                }
                {
                    let i = bytes::index(stack, "\nos/exec.Command(" as [byte])
                    if i >= 0 {
                        stack = stack[i + 1..]
                    }
                }
                cmd.created_by_stack = stack
            }
            runtime::set_finalizer(cmd, function(c: &Cmd) {
                if c.process != nil and c.process_state == nil {
                    let mutable debug_hint = ""
                    if c.created_by_stack == nil {
                        debug_hint = " (set GODEBUG=execwait=2 to capture stacks for debugging)"
                    } else {
                        os::stderr.write_string("GODEBUG=execwait=2 detected a leaked exec.Cmd created by:\n")
                        os::stderr.write(c.created_by_stack)
                        os::stderr.write_string("\n")
                        debug_hint = ""
                    }
                    panic("exec: Cmd started a Process but leaked without a call to Wait" + debug_hint)
                }
            })
        }
    }
    if filepath::base(name) == name {
        let (lp, err) = look_path(name)
        if lp != "" {
            cmd.path = lp
        }
        if err != nil {
            cmd.err = err
        }
    } else if runtime::GOOS == "windows" and filepath::is_abs(name) {
        {
            let (lp, err) = look_extensions(name, "")
            if err == nil {
                (cmd.cached_look_extensions.in, cmd.cached_look_extensions.out) = (name, lp)
            } else {
                cmd.err = err
            }
        }
    }
    return cmd
}

// command_context is like `command` but includes a context.
// The provided context is used to interrupt the process
// (by calling cmd.Cancel or [os.Process.Kill])
// if the context becomes done before the command completes on its own.
// CommandContext sets the command's Cancel function to invoke the Kill method
// on its Process, and leaves its WaitDelay unset. The caller may change the
// cancellation behavior by modifying those fields before starting the command.
export function command_context(ctx: context::Context, name: string, arg: [string]...) -> &Cmd {
    if ctx == nil {
        panic("nil Context")
    }
    let mutable cmd = command(name, arg...)
    cmd.ctx = ctx
    cmd.cancel = function() -> Error {
        return cmd.process.kill()
    }
    return cmd
}

// Cmd.string returns a human-readable description of c.
// It is intended only for debugging.
// In particular, it is not suitable for use as input to a shell.
// The output of String may vary across Go releases.
export function (mutable c: &Cmd).string() -> string {
    if c.err != nil or c.look_path_err != nil {
        return strings::join(c.args, " ")
    }
    let mutable b = &strings::Builder {}
    b.write_string(c.path)
    for a in c.argv()[1..] {
        b.write_byte(' ')
        b.write_string(a)
    }
    return b.string()
}

// interface_equal protects against panics from doing equality tests on
// two interfaces with non-comparable underlying types.
function interface_equal(a: any, b: any) -> boolean {
    defer function() {
        recover()
    }()
    return a == b
}

function (c: &Cmd).argv() -> [string] {
    if c.args.length() > 0 {
        return c.args
    }
    return [c.path]
}

function (mutable c: &Cmd).child_stdin() -> (&os::File, Error) {
    if c.stdin == nil {
        let (f, err) = os::open(os::DEV_NULL)
        if err != nil {
            return (nil, err)
        }
        c.child_io_files = c.child_io_files.appending(f)
        return (f, nil)
    }
    {
        let (f, ok) = try_as<&os::File>(c.stdin)
        if ok {
            return (f, nil)
        }
    }
    let (pr, mutable pw, err) = os::pipe()
    if err != nil {
        return (nil, err)
    }
    c.child_io_files = c.child_io_files.appending(pr)
    c.parent_io_pipes = c.parent_io_pipes.appending(pw)
    c.goroutine = c.goroutine.appending(function() -> Error {
        let (_, mutable err) = io::copy(pw, c.stdin)
        if skip_stdin_copy_error(err) {
            err = nil
        }
        {
            let err1 = pw.close()
            if err == nil {
                err = err1
            }
        }
        return err
    })
    return (pr, nil)
}

function (mutable c: &Cmd).child_stdout() -> (&os::File, Error) {
    return c.writer_descriptor(c.stdout)
}

function (mutable c: &Cmd).child_stderr(child_stdout: &os::File) -> (&os::File, Error) {
    if c.stderr != nil and interface_equal(c.stderr, c.stdout) {
        return (child_stdout, nil)
    }
    return c.writer_descriptor(c.stderr)
}

// Cmd.writer_descriptor returns an os.File to which the child process
// can write to send data to w.
// If w is nil, writerDescriptor returns a File that writes to os.DevNull.
function (mutable c: &Cmd).writer_descriptor(w: io::Writer) -> (&os::File, Error) {
    if w == nil {
        let (f, err) = os::open_file(os::DEV_NULL, os::O_WRONLY, 0)
        if err != nil {
            return (nil, err)
        }
        c.child_io_files = c.child_io_files.appending(f)
        return (f, nil)
    }
    {
        let (f, ok) = try_as<&os::File>(w)
        if ok {
            return (f, nil)
        }
    }
    let (mutable pr, pw, err) = os::pipe()
    if err != nil {
        return (nil, err)
    }
    c.child_io_files = c.child_io_files.appending(pw)
    c.parent_io_pipes = c.parent_io_pipes.appending(pr)
    c.goroutine = c.goroutine.appending(function() -> Error {
        let (_, err) = io::copy(w, pr)
        pr.close()
        return err
    })
    return (pw, nil)
}

function close_descriptors(closers: [io::Closer]) {
    for fd in closers {
        fd.close()
    }
}

// Cmd.run starts the specified command and waits for it to complete.
// The returned error is nil if the command runs, has no problems
// copying stdin, stdout, and stderr, and exits with a zero exit
// status.
// If the command starts but does not complete successfully, the error is of
// type `&ExitError`. Other error types may be returned for other situations.
// If the calling task has locked the operating system thread
// with `runtime::lock_os_thread` and modified any inheritable OS-level
// thread state (for example, Linux or Plan 9 name spaces), the new
// process will inherit the caller's thread state.
export function (mutable c: &Cmd).run() -> Error {
    {
        let err = c.start()
        if err != nil {
            return err
        }
    }
    return c.wait()
}

// Cmd.start starts the specified command but does not wait for it to complete.
// If Start returns successfully, the c.Process field will be set.
// After a successful call to Start the `Cmd.wait` method must be called in
// order to release associated system resources.
export function (mutable c: &Cmd).start() -> Error {
    if atomic::swap_int32(&c.start_called, 1) != 0 {
        return errors::new("exec: already started")
    }
    let mutable started = false
    defer function() {
        close_descriptors(c.child_io_files)
        c.child_io_files = nil
        if not started {
            close_descriptors(c.parent_io_pipes)
            c.parent_io_pipes = nil
            c.goroutine = nil
        }
    }()
    if c.path == "" and c.err == nil and c.look_path_err == nil {
        c.err = errors::new("exec: no command")
    }
    if c.err != nil or c.look_path_err != nil {
        if c.look_path_err != nil {
            return c.look_path_err
        }
        return c.err
    }
    let mutable lp = c.path
    if runtime::GOOS == "windows" {
        if c.path == c.cached_look_extensions.in {
            lp = c.cached_look_extensions.out
        } else {
            let mutable err: Error = nil
            (lp, err) = look_extensions(c.path, c.dir)
            if err != nil {
                return err
            }
        }
    }
    if c.cancel != nil and c.ctx == nil {
        return errors::new("exec: command with a non-nil Cancel was not created with CommandContext")
    }
    if c.ctx != nil {
        wait race {
            c.ctx.done().receive() => {
                return c.ctx.err()
            }
            _ => {
            }
        }
    }
    let mutable child_files = ([&os::File])::with_capacity(3 + c.extra_files.length())
    let (stdin, mutable err) = c.child_stdin()
    if err != nil {
        return err
    }
    child_files = child_files.appending(stdin)
    let mutable stdout: &os::File = nil
    (stdout, err) = c.child_stdout()
    if err != nil {
        return err
    }
    child_files = child_files.appending(stdout)
    let mutable stderr: &os::File = nil
    (stderr, err) = c.child_stderr(stdout)
    if err != nil {
        return err
    }
    child_files = child_files.appending(stderr)
    child_files = child_files.extend(c.extra_files)
    let mutable env: [string] = nil
    (env, err) = c.environ_inner()
    if err != nil {
        return err
    }
    (c.process, err) = os::start_process(lp, c.argv(), &os::ProcAttr { dir: c.dir, files: child_files, env: env, sys: c.sys_proc_attr })
    if err != nil {
        return err
    }
    started = true
    if c.goroutine.length() > 0 {
        let goroutine_err = Channel<Error>::new(1)
        c.goroutine_err = goroutine_err
        struct GoroutineStatus {
            running: integer,
            first_err: Error,
        }
        let statusc = Channel<GoroutineStatus>::new(1)
        statusc.send(GoroutineStatus { running: c.goroutine.length() })
        for fn in c.goroutine {
            concurrently { function(fn: () -> Error) {
                let err = fn()
                let mutable status = statusc.receive()
                if status.first_err == nil {
                    status.first_err = err
                }
                status.running -= 1
                if status.running == 0 {
                    goroutine_err.send(status.first_err)
                } else {
                    statusc.send(status)
                }
            }(fn) }
        }
        c.goroutine = nil
    }
    if (c.cancel != nil or c.wait_delay != 0) and c.ctx != nil and c.ctx.done() != nil {
        let resultc = Channel<CtxResult>::new()
        c.ctx_result = resultc
        concurrently { c.watch_ctx(resultc) }
    }
    return nil
}

// Cmd.watch_ctx watches c.ctx until it is able to send a result to resultc.
// If c.ctx is done before a result can be sent, watchCtx calls c.Cancel,
// and/or kills cmd.Process it after c.WaitDelay has elapsed.
// watchCtx manipulates c.goroutineErr, so its result must be received before
// c.awaitGoroutines is called.
function (mutable c: &Cmd).watch_ctx(resultc: Channel<CtxResult>) {
    wait race {
        resultc.send(CtxResult {}) => {
            return
        }
        c.ctx.done().receive() => {
        }
    }
    let mutable err: Error = nil
    if c.cancel != nil {
        {
            let interrupt_err = c.cancel()
            if interrupt_err == nil {
                err = c.ctx.err()
            } else if errors::is(interrupt_err, os::err_process_done) {
            } else {
                err = WrappedError { prefix: "exec: canceling Cmd", err: interrupt_err }
            }
        }
    }
    if c.wait_delay == 0 {
        resultc.send(CtxResult { err: err })
        return
    }
    let timer = time::new_timer(c.wait_delay)
    wait race {
        resultc.send(CtxResult { err: err, timer: timer }) => {
            return
        }
        timer.c.receive() => {
        }
    }
    let mutable killed = false
    {
        let kill_err = c.process.kill()
        if kill_err == nil {
            killed = true
        } else if not errors::is(kill_err, os::err_process_done) {
            err = WrappedError { prefix: "exec: killing Cmd", err: kill_err }
        }
    }
    if c.goroutine_err != nil {
        wait race {
            let goroutine_err = c.goroutine_err.receive() => {
                if err == nil and not killed {
                    err = goroutine_err
                }
            }
            _ => {
                close_descriptors(c.parent_io_pipes)
                _ = c.goroutine_err.receive()
                if err == nil {
                    err = err_wait_delay
                }
            }
        }
        c.goroutine_err = nil
    }
    resultc.send(CtxResult { err: err })
}

// An ExitError reports an unsuccessful exit by a command.
export struct ExitError {
    export process_state: &os::ProcessState,
    export stderr: [byte],
}

export function (self_recv: ExitError).exit_code() -> integer {
    return self_recv.process_state.exit_code()
}

export function (self_recv: ExitError).exited() -> boolean {
    return self_recv.process_state.exited()
}

export function (self_recv: ExitError).pid() -> integer {
    return self_recv.process_state.pid()
}

export function (self_recv: ExitError).string() -> string {
    return self_recv.process_state.string()
}

export function (self_recv: ExitError).success() -> boolean {
    return self_recv.process_state.success()
}

export function (self_recv: ExitError).sys() -> any {
    return self_recv.process_state.sys()
}

export function (self_recv: ExitError).sys_usage() -> any {
    return self_recv.process_state.sys_usage()
}

export function (self_recv: ExitError).system_time() -> time::Duration {
    return self_recv.process_state.system_time()
}

export function (self_recv: ExitError).user_time() -> time::Duration {
    return self_recv.process_state.user_time()
}

export function (mutable e: &ExitError).error() -> string {
    return e.process_state.string()
}

// Cmd.wait waits for the command to exit and waits for any copying to
// stdin or copying from stdout or stderr to complete.
// The command must have been started by `Cmd.start`.
// The returned error is nil if the command runs, has no problems
// copying stdin, stdout, and stderr, and exits with a zero exit
// status.
// If the command fails to run or doesn't complete successfully, the
// error is of type `&ExitError`. Other error types may be
// returned for I/O problems.
// If any of c.Stdin, c.Stdout or c.Stderr are not an `&os::File`, Wait also waits
// for the respective I/O loop copying to or from the process to complete.
// Wait must not be called concurrently from multiple tasks.
// A custom Cmd.Cancel function should not call Wait.
// Wait releases any resources associated with the `Cmd`.
export function (mutable c: &Cmd).wait() -> Error {
    if c.process == nil {
        return errors::new("exec: not started")
    }
    if c.process_state != nil {
        return errors::new("exec: Wait was already called")
    }
    let (mutable state, mutable err) = c.process.wait()
    if err == nil and not state.success() {
        err = &ExitError { process_state: state }
    }
    c.process_state = state
    let mutable timer: &time::Timer = nil
    if c.ctx_result != nil {
        let watch = c.ctx_result.receive()
        timer = watch.timer
        if err == nil and watch.err != nil {
            err = watch.err
        }
    }
    {
        let goroutine_err = c.await_goroutines(timer)
        if err == nil {
            err = goroutine_err
        }
    }
    close_descriptors(c.parent_io_pipes)
    c.parent_io_pipes = nil
    return err
}

// Cmd.await_goroutines waits for the results of the tasks copying data to or
// from the command's I/O pipes.
// If c.WaitDelay elapses before the tasks complete, awaitGoroutines
// forcibly closes their pipes and returns ErrWaitDelay.
// If timer is non-nil, it must send to timer.C at the end of c.WaitDelay.
function (mutable c: &Cmd).await_goroutines(mutable timer: &time::Timer) -> Error {
    defer function() {
        if timer != nil {
            timer.stop()
        }
        c.goroutine_err = nil
    }()
    if c.goroutine_err == nil {
        return nil
    }
    if timer == nil {
        if c.wait_delay == 0 {
            return c.goroutine_err.receive()
        }
        wait race {
            let err = c.goroutine_err.receive() => {
                return err
            }
            _ => {
            }
        }
        timer = time::new_timer(c.wait_delay)
    }
    wait race {
        timer.c.receive() => {
            close_descriptors(c.parent_io_pipes)
            _ = c.goroutine_err.receive()
            return err_wait_delay
        }
        let err = c.goroutine_err.receive() => {
            return err
        }
    }
}

// Cmd.output runs the command and returns its standard output.
// Any returned error will usually be of type `&ExitError`.
// If c.Stderr was nil and the returned error is of type
// `&ExitError`, Output populates the Stderr field of the
// returned error.
export function (mutable c: &Cmd).output() -> ([byte], Error) {
    if c.stdout != nil {
        return (nil, errors::new("exec: Stdout already set"))
    }
    let mutable stdout = bytes::Buffer {}
    c.stdout = &stdout
    let capture_err = c.stderr == nil
    if capture_err {
        c.stderr = &PrefixSuffixSaver { n: 32 << 10 }
    }
    let err = c.run()
    if err != nil and capture_err {
        {
            let (mutable ee, ok) = try_as<&ExitError>(err)
            if ok {
                ee.stderr = (assert_as<&PrefixSuffixSaver>(c.stderr)).bytes()
            }
        }
    }
    return (stdout.bytes(), err)
}

// Cmd.combined_output runs the command and returns its combined standard
// output and standard error.
export function (mutable c: &Cmd).combined_output() -> ([byte], Error) {
    if c.stdout != nil {
        return (nil, errors::new("exec: Stdout already set"))
    }
    if c.stderr != nil {
        return (nil, errors::new("exec: Stderr already set"))
    }
    let mutable b = bytes::Buffer {}
    c.stdout = &b
    c.stderr = &b
    let err = c.run()
    return (b.bytes(), err)
}

// Cmd.stdin_pipe returns a pipe that will be connected to the command's
// standard input when the command starts.
// The pipe will be closed automatically after `Cmd.wait` sees the command exit.
// A caller need only call Close to force the pipe to close sooner.
// For example, if the command being run will not exit until standard input
// is closed, the caller must close the pipe.
export function (mutable c: &Cmd).stdin_pipe() -> (io::WriteCloser, Error) {
    if c.stdin != nil {
        return (nil, errors::new("exec: Stdin already set"))
    }
    if c.process != nil {
        return (nil, errors::new("exec: StdinPipe after process started"))
    }
    let (pr, pw, err) = os::pipe()
    if err != nil {
        return (nil, err)
    }
    c.stdin = pr
    c.child_io_files = c.child_io_files.appending(pr)
    c.parent_io_pipes = c.parent_io_pipes.appending(pw)
    return (pw, nil)
}

// Cmd.stdout_pipe returns a pipe that will be connected to the command's
// standard output when the command starts.
// `Cmd.wait` will close the pipe after seeing the command exit, so most callers
// need not close the pipe themselves. It is thus incorrect to call Wait
// before all reads from the pipe have completed.
// For the same reason, it is incorrect to call `Cmd.run` when using StdoutPipe.
// See the example for idiomatic usage.
export function (mutable c: &Cmd).stdout_pipe() -> (io::ReadCloser, Error) {
    if c.stdout != nil {
        return (nil, errors::new("exec: Stdout already set"))
    }
    if c.process != nil {
        return (nil, errors::new("exec: StdoutPipe after process started"))
    }
    let (pr, pw, err) = os::pipe()
    if err != nil {
        return (nil, err)
    }
    c.stdout = pw
    c.child_io_files = c.child_io_files.appending(pw)
    c.parent_io_pipes = c.parent_io_pipes.appending(pr)
    return (pr, nil)
}

// Cmd.stderr_pipe returns a pipe that will be connected to the command's
// standard error when the command starts.
// `Cmd.wait` will close the pipe after seeing the command exit, so most callers
// need not close the pipe themselves. It is thus incorrect to call Wait
// before all reads from the pipe have completed.
// For the same reason, it is incorrect to use `Cmd.run` when using StderrPipe.
// See the StdoutPipe example for idiomatic usage.
export function (mutable c: &Cmd).stderr_pipe() -> (io::ReadCloser, Error) {
    if c.stderr != nil {
        return (nil, errors::new("exec: Stderr already set"))
    }
    if c.process != nil {
        return (nil, errors::new("exec: StderrPipe after process started"))
    }
    let (pr, pw, err) = os::pipe()
    if err != nil {
        return (nil, err)
    }
    c.stderr = pw
    c.child_io_files = c.child_io_files.appending(pw)
    c.parent_io_pipes = c.parent_io_pipes.appending(pr)
    return (pr, nil)
}

// PrefixSuffixSaver is an io.Writer which retains the first N bytes
// and the last N bytes written to it. The Bytes() methods reconstructs
// it with a pretty error message.
struct PrefixSuffixSaver {
    export n: integer,
    prefix: [byte],
    suffix: [byte],
    suffix_off: integer,
    skipped: int64,
}

export function (mutable w: &PrefixSuffixSaver).write(mutable p: [byte]) -> (integer, Error) {
    let lenp = p.length()
    p = w.fill(&w.prefix, p)
    {
        let overage = p.length() - w.n
        if overage > 0 {
            p = p[overage..]
            w.skipped += overage as int64
        }
    }
    p = w.fill(&w.suffix, p)
    while p.length() > 0 {
        let n = w.suffix[w.suffix_off..].copy_from(p)
        p = p[n..]
        w.skipped += n as int64
        w.suffix_off += n
        if w.suffix_off == w.n {
            w.suffix_off = 0
        }
    }
    return (lenp, nil)
}

// PrefixSuffixSaver.fill appends up to p.length() bytes of p to *dst, such that *dst does not
// grow larger than w.N. It returns the un-appended suffix of p.
function (w: &PrefixSuffixSaver).fill(mutable dst: &[byte], mutable p: [byte]) -> [byte] {
    {
        let remain = w.n - (*dst).length()
        if remain > 0 {
            let add = min(p.length(), remain)
            *dst = (*dst).extend(p[..<add])
            p = p[add..]
        }
    }
    return p
}

export function (w: &PrefixSuffixSaver).bytes() -> [byte] {
    if w.suffix == nil {
        return w.prefix
    }
    if w.skipped == 0 {
        return w.prefix.extend(w.suffix)
    }
    let mutable buf = bytes::Buffer {}
    buf.grow(w.prefix.length() + w.suffix.length() + 50)
    buf.write(w.prefix)
    buf.write_string("\n... omitting ")
    buf.write_string(strconv::format_int(w.skipped, 10))
    buf.write_string(" bytes ...\n")
    buf.write(w.suffix[w.suffix_off..])
    buf.write(w.suffix[..<w.suffix_off])
    return buf.bytes()
}

// Cmd.environ_inner returns a best-effort copy of the environment in which the command
// would be run as it is currently configured. If an error occurs in computing
// the environment, it is returned alongside the best-effort copy.
function (c: &Cmd).environ_inner() -> ([string], Error) {
    let mutable err: Error = nil
    let mutable env = c.env
    if env == nil {
        (env, err) = execenv::default(c.sys_proc_attr)
        if err != nil {
            env = os::environ()
        }
        if c.dir != "" {
            when runtime::GOOS is {
                "windows" | "plan9" => {
                }
                _ => {
                    {
                        let (pwd, abs_err) = filepath::abs(c.dir)
                        if abs_err == nil {
                            env = env.appending("PWD=" + pwd)
                        } else if err == nil {
                            err = abs_err
                        }
                    }
                }
            }
        }
    }
    let mutable dedup_err: Error = nil
    (env, dedup_err) = dedup_env(env)
    if err == nil {
        err = dedup_err
    }
    return (add_critical_env(env), err)
}

// Cmd.environ returns a copy of the environment in which the command would be run
// as it is currently configured.
export function (mutable c: &Cmd).environ() -> [string] {
    let (env, _) = c.environ_inner()
    return env
}

// dedup_env returns a copy of env with any duplicates removed, in favor of
// later values.
// Items not of the normal environment "key=value" form are preserved unchanged.
// Except on Plan 9, items containing NUL characters are removed, and
// an error is returned along with the remaining values.
function dedup_env(env: [string]) -> ([string], Error) {
    return dedup_env_case(runtime::GOOS == "windows", runtime::GOOS == "plan9", env)
}

// dedup_env_case is dedupEnv with a case option for testing.
// If caseInsensitive is true, the case of keys is ignored.
// If nulOK is false, items containing NUL characters are rejected.
function dedup_env_case(case_insensitive: boolean, nul_ok: boolean, env: [string]) -> ([string], Error) {
    let mutable err: Error = nil
    let mutable out = ([string])::with_capacity(env.length())
    let mutable saw = ({string: boolean})::with_capacity(env.length())
    {
        let mutable n = env.length()
        while n > 0 {
            let kv = env[n - 1]
            if not nul_ok and strings::index_byte(kv, 0) != -1 {
                err = errors::new("exec: environment variable contains NUL")
                n -= 1
                continue
            }
            let mutable i = strings::index(kv, "=")
            if i == 0 {
                i = strings::index(kv[1..], "=") + 1
            }
            if i < 0 {
                if kv != "" {
                    out = out.appending(kv)
                }
                n -= 1
                continue
            }
            let mutable k = kv[..<i]
            if case_insensitive {
                k = strings::to_lower(k)
            }
            if saw[k] {
                n -= 1
                continue
            }
            saw[k] = true
            out = out.appending(kv)
            n -= 1
        }
    }
    {
        let mutable i = 0
        while i < out.length() / 2 {
            let j = out.length() - i - 1
            (out[i], out[j]) = (out[j], out[i])
            i += 1
        }
    }
    return (out, err)
}

// add_critical_env adds any critical environment variables that are required
// (or at least almost always required) on the operating system.
// Currently this is only used for Windows.
function add_critical_env(env: [string]) -> [string] {
    if runtime::GOOS != "windows" {
        return env
    }
    for kv in env {
        let (k, _, ok) = strings::cut(kv, "=")
        if not ok {
            continue
        }
        if strings::equal_fold(k, "SYSTEMROOT") {
            return env
        }
    }
    return env.appending("SYSTEMROOT=" + os::getenv("SYSTEMROOT"))
}

// err_dot indicates that a path lookup resolved to an executable
// in the current directory due to ‘.’ being in the path, either
// implicitly or explicitly. See the package documentation for details.
// Note that functions in this package do not return ErrDot directly.
// Code should use errors.Is(err, ErrDot), not err == ErrDot,
// to test whether a returned error err is due to this condition.
export let err_dot = errors::new("cannot run executable found relative to current directory")

// validate_look_path excludes paths that can't be valid
// executable names. See issue #74466 and CVE-2025-47906.
function validate_look_path(s: string) -> Error {
    when s is {
        "" | "." | ".." => {
            return err_not_found
        }
    }
    return nil
}
