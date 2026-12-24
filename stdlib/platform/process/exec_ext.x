// X standard library: asynchronous subprocess handles (module exec_ext)
//
// Wraps the runtime's spawn/pipe/wait/kill primitives to provide the Go
// os/exec Cmd Start/Wait model and os.Process handle operations.  Output is
// collected with explicit read helpers so callers control pipe draining.

module exec_ext

import bytes
import context
import errors
import osx
import process
import signal
import time

record ExecCmd {
    program: string,
    arguments: [string],
    directory: string,
    handle: integer,
    started: boolean,
    finished: boolean,
    exit_kind: integer,
    exit_code: integer,
    env: [string],
    env_set: boolean,
    extra_files: [integer],
    stdout: integer,
    stderr: integer,
    err: Option<Error>,
    sys_proc_attr: integer,
    wait_delay_ns: integer,
}

function exec_ext_start_command(command: Command) -> Result<ExecCmd, Error> {
    let (status, payload) = _runtime_process_spawn(command.program, command.arguments, command.working_directory)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let handle = payload
    if bytes.length(command.stdin) > 0 then {
        let (write_status, write_payload) = _runtime_process_write_stdin(handle, command.stdin)
        if write_status != 0 then {
            let (ignored_status, ignored_payload) = _runtime_process_destroy(handle)
            return Result.error(problem: errors.from_runtime(write_status, write_payload))
        }
    }
    let (close_status, close_payload) = _runtime_process_close_stdin(handle)
    if close_status != 0 then {
        let (ignored_status, ignored_payload) = _runtime_process_destroy(handle)
        return Result.error(problem: errors.from_runtime(close_status, close_payload))
    }
    return Result.ok(value: ExecCmd(
        program: command.program,
        arguments: command.arguments,
        directory: command.working_directory,
        handle: handle,
        started: true,
        finished: false,
        exit_kind: 0,
        exit_code: 0,
        env: [],
        env_set: false,
        extra_files: [],
        stdout: 0,
        stderr: 0,
        err: Option.none,
        sys_proc_attr: 0,
        wait_delay_ns: 0))
}

function exec_ext_start(program: string, arguments: [string] = [], working_directory: string = "", stdin: Bytes = bytes.new()) -> Result<ExecCmd, Error> {
    return exec_ext_start_command(process.command(program, arguments, stdin, working_directory))
}

function exec_ext_start_process(program: string, arguments: [string] = [], working_directory: string = "") -> Result<ExecCmd, Error> {
    return exec_ext_start(program, arguments, working_directory)
}

function exec_ext_pid(cmd: ExecCmd) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_id(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function exec_ext_read_stdout(cmd: ExecCmd, max_bytes: integer = 4096) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_process_read_stdout(cmd.handle, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function exec_ext_read_stderr(cmd: ExecCmd, max_bytes: integer = 4096) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_process_read_stderr(cmd.handle, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function exec_ext_read_all_stdout(cmd: ExecCmd) -> Result<Bytes, Error> {
    let out = bytes.new()
    let mutable running = true
    while running {
        let chunk = exec_ext_read_stdout(cmd, 65536)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    running = false
                } else {
                    bytes.append_bytes(out, data)
                }
            }
        }
    }
    return Result.ok(value: out)
}

function exec_ext_read_all_stderr(cmd: ExecCmd) -> Result<Bytes, Error> {
    let out = bytes.new()
    let mutable running = true
    while running {
        let chunk = exec_ext_read_stderr(cmd, 65536)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    running = false
                } else {
                    bytes.append_bytes(out, data)
                }
            }
        }
    }
    return Result.ok(value: out)
}

function exec_ext_write_stdin(cmd: ExecCmd, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_write_stdin(cmd.handle, data)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function exec_ext_close_stdin(cmd: ExecCmd) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_close_stdin(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function exec_ext_wait(mutable cmd: ExecCmd) -> Result<ProcessOutput, Error> {
    let stdout = exec_ext_read_all_stdout(cmd)
    let mutable out_bytes = bytes.new()
    when stdout is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => { out_bytes = data }
    }
    let stderr = exec_ext_read_all_stderr(cmd)
    let mutable err_bytes = bytes.new()
    when stderr is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => { err_bytes = data }
    }
    let (status, payload) = _runtime_process_wait(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (exit_kind, exit_code) = payload
    cmd.finished = true
    cmd.exit_kind = exit_kind
    cmd.exit_code = exit_code
    let mutable process_status = ProcessStatus.exited(code: exit_code)
    if exit_kind != 0 then {
        process_status = ProcessStatus.signaled(signal: exit_code)
    }
    return Result.ok(value: ProcessOutput(status: process_status, stdout: out_bytes, stderr: err_bytes))
}

function exec_ext_try_wait(mutable cmd: ExecCmd) -> Result<(boolean, integer, integer), Error> {
    let (status, payload) = _runtime_process_try_wait(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (finished, exit_kind, exit_code) = payload
    if finished then {
        cmd.finished = true
        cmd.exit_kind = exit_kind
        cmd.exit_code = exit_code
    }
    return Result.ok(value: (finished, exit_kind, exit_code))
}

function exec_ext_kill(cmd: ExecCmd) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_kill(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

// Starts the child in its own session/process group (POSIX setsid; Windows
// CREATE_NEW_PROCESS_GROUP plus a kill-on-close job object) so kill_tree can
// terminate the child and all descendants.
function exec_ext_start_new_group(program: string, arguments: [string] = [], working_directory: string = "", stdin: Bytes = bytes.new()) -> Result<ExecCmd, Error> {
    let (status, payload) = _runtime_process_spawn_ex(program, arguments, working_directory, 15)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let handle = payload
    if bytes.length(stdin) > 0 then {
        let (write_status, write_payload) = _runtime_process_write_stdin(handle, stdin)
        if write_status != 0 then {
            let (ignored_status, ignored_payload) = _runtime_process_destroy(handle)
            return Result.error(problem: errors.from_runtime(write_status, write_payload))
        }
    }
    let (close_status, close_payload) = _runtime_process_close_stdin(handle)
    if close_status != 0 then {
        let (ignored_status, ignored_payload) = _runtime_process_destroy(handle)
        return Result.error(problem: errors.from_runtime(close_status, close_payload))
    }
    return Result.ok(value: ExecCmd(
        program: program,
        arguments: arguments,
        directory: working_directory,
        handle: handle,
        started: true,
        finished: false,
        exit_kind: 0,
        exit_code: 0,
        env: [],
        env_set: false,
        extra_files: [],
        stdout: 0,
        stderr: 0,
        err: Option.none,
        sys_proc_attr: 1,
        wait_delay_ns: 0))
}

// Terminates the child and its whole process tree (POSIX kill(-pgid, SIGKILL)
// when started with exec_ext_start_new_group; Windows job object or
// parent-child snapshot fallback).
function exec_ext_kill_tree(cmd: ExecCmd) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_kill_tree(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

// Returns the process group id of a child started with start_new_group (0
// when it was not isolated).  POSIX only; Windows reports the pid when a job
// object was created.
function exec_ext_process_group_leader(cmd: ExecCmd) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_group_leader(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

// Sends a signal to the child's process group (POSIX) or terminates the job
// (Windows).
function exec_ext_signal_group(cmd: ExecCmd, signal_number: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_signal_group(cmd.handle, signal_number)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

// Moves the child into a process group (POSIX setpgid; unsupported on
// Windows).
function exec_ext_setpgid(cmd: ExecCmd, pgid: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_setpgid(cmd.handle, pgid)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function exec_ext_destroy(cmd: ExecCmd) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_destroy(cmd.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function exec_ext_exit_code(cmd: ExecCmd) -> integer {
    return cmd.exit_code
}

function exec_ext_exited(cmd: ExecCmd) -> boolean {
    return cmd.finished
}

function exec_ext_success(cmd: ExecCmd) -> boolean {
    return cmd.finished and cmd.exit_kind == 0 and cmd.exit_code == 0
}

function exec_ext_output(program: string, arguments: [string] = [], working_directory: string = "", stdin: Bytes = bytes.new()) -> Result<ProcessOutput, Error> {
    let started = exec_ext_start(program, arguments, working_directory, stdin)
    when started is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: handle) => {
            let mutable cmd = handle
            return exec_ext_wait(cmd)
        }
    }
}

record ExecError {
    name: string,
    err: Error,
}

record ExitError {
    status: ProcessStatus,
    stderr: Bytes,
    pid: integer,
}

function exec_ext_error(name: string, problem: Error) -> ExecError {
    return ExecError(name: name, err: problem)
}

function exec_ext_error_error(problem: ExecError) -> string {
    return problem.name + ": " + problem.err.message
}

function exec_ext_error_unwrap(problem: ExecError) -> Error {
    return problem.err
}

function exec_ext_exit_error(status: ProcessStatus, stderr: Bytes, pid: integer) -> ExitError {
    return ExitError(status: status, stderr: stderr, pid: pid)
}

function exec_ext_exit_error_error(problem: ExitError) -> string {
    when problem.status is {
        ProcessStatus.exited(code: code) => { return "exit status " + string(code) }
        ProcessStatus.signaled(signal: sig) => { return "signal: " + string(sig) }
    }
}

function exec_ext_exit_error_string(problem: ExitError) -> string {
    return exec_ext_exit_error_error(problem)
}

function exec_ext_exit_error_exited(problem: ExitError) -> boolean {
    when problem.status is {
        ProcessStatus.exited(code: code) => { return true }
        ProcessStatus.signaled(signal: sig) => { return false }
    }
}

function exec_ext_exit_error_pid(problem: ExitError) -> integer {
    return problem.pid
}

function exec_ext_exit_error_exit_code(problem: ExitError) -> integer {
    when problem.status is {
        ProcessStatus.exited(code: code) => { return code }
        ProcessStatus.signaled(signal: sig) => { return -1 }
    }
}

function exec_ext_exit_error_success(problem: ExitError) -> boolean {
    return exec_ext_exit_error_exit_code(problem) == 0
}

record CmdReaderPipe {
    cmd: ExecCmd,
    kind: integer,
}

record CmdWriterPipe {
    cmd: ExecCmd,
}

function exec_ext_start_interactive(program: string, arguments: [string] = [], working_directory: string = "") -> Result<ExecCmd, Error> {
    let (status, payload) = _runtime_process_spawn(program, arguments, working_directory)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ExecCmd(
        program: program,
        arguments: arguments,
        directory: working_directory,
        handle: payload,
        started: true,
        finished: false,
        exit_kind: 0,
        exit_code: 0,
        env: [],
        env_set: false,
        extra_files: [],
        stdout: 0,
        stderr: 0,
        err: Option.none,
        sys_proc_attr: 0,
        wait_delay_ns: 0))
}

function exec_ext_stdout_pipe(cmd: ExecCmd) -> CmdReaderPipe {
    return CmdReaderPipe(cmd: cmd, kind: 1)
}

function exec_ext_stderr_pipe(cmd: ExecCmd) -> CmdReaderPipe {
    return CmdReaderPipe(cmd: cmd, kind: 2)
}

function exec_ext_cmd_reader_pipe_read(pipe: CmdReaderPipe, max_bytes: integer = 4096) -> Result<Bytes, Error> {
    if pipe.kind == 2 then {
        return exec_ext_read_stderr(pipe.cmd, max_bytes)
    }
    return exec_ext_read_stdout(pipe.cmd, max_bytes)
}

function exec_ext_stdin_pipe(cmd: ExecCmd) -> CmdWriterPipe {
    return CmdWriterPipe(cmd: cmd)
}

function exec_ext_cmd_writer_pipe_write(pipe: CmdWriterPipe, data: Bytes) -> Result<integer, Error> {
    return exec_ext_write_stdin(pipe.cmd, data)
}

function exec_ext_cmd_writer_pipe_close(pipe: CmdWriterPipe) -> Result<unit, Error> {
    return exec_ext_close_stdin(pipe.cmd)
}

function exec_ext_command_context(
    ctx: Context,
    program: string,
    arguments: [string] = [],
    working_directory: string = "",
    stdin: Bytes = bytes.new()) -> Result<ExecCmd, Error> {
    when context.err(ctx) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let started = exec_ext_start(program, arguments, working_directory, stdin)
    when started is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: cmd) => {
            let handle = cmd.handle
            let mutable state = ctx
            context.after_func(state, function () -> unit {
                let (status, payload) = _runtime_process_kill(handle)
                let mutable ignored = status
            })
            return Result.ok(value: cmd)
        }
    }
}

function exec_ext_signal_number(sig: Signal) -> integer {
    when sig is {
        Signal.interrupt => { return 2 }
        Signal.terminate => { return 15 }
        Signal.abort_process => { return 6 }
        Signal.floating_point_error => { return 8 }
        Signal.illegal_instruction => { return 4 }
        Signal.segmentation_violation => { return 11 }
    }
}

function exec_ext_process_signal(cmd: ExecCmd, sig: Signal) -> Result<unit, Error> {
    return exec_ext_signal_group(cmd, exec_ext_signal_number(sig))
}

function exec_ext_process_status_string(status: ProcessStatus) -> string {
    when status is {
        ProcessStatus.exited(code: code) => { return "exit status " + string(code) }
        ProcessStatus.signaled(signal: sig) => { return "signal: " + string(sig) }
    }
}

function exec_ext_process_status_sys(status: ProcessStatus) -> ProcessStatus {
    return status
}

function exec_ext_exit_error_sys(problem: ExitError) -> ProcessStatus {
    return problem.status
}

// Counterpart of Cmd.Cancel: terminate the running process command.
function exec_ext_cancel(cmd: ExecCmd) -> Result<unit, Error> {
    return exec_ext_kill(cmd)
}

// ---- os/exec.Cmd configuration fields (callback/record model) ----
//
// X's process spawn primitive takes program, arguments and working directory
// only; Env/ExtraFiles/Stdout/Stderr/SysProcAttr/WaitDelay are stored on the
// command record and surfaced through these accessors.  Env() with no entries
// reports the inherited environment (os.Environ).

function exec_ext_cmd_env(mutable cmd: ExecCmd, env: [string]) {
    cmd.env = env
    cmd.env_set = true
}

function exec_ext_cmd_environ_result(cmd: ExecCmd) -> Result<[string], Error> {
    if cmd.env_set or cmd.env.length() > 0 then {
        return Result.ok(value: cmd.env)
    }
    return osx.environ()
}

function exec_ext_cmd_environ(cmd: ExecCmd) -> [string] {
    let inherited = exec_ext_cmd_environ_result(cmd)
    when inherited is {
        Result.ok(value: values) => { return values }
        Result.error(problem: e) => { return [] }
    }
}

function exec_ext_cmd_extra_files(mutable cmd: ExecCmd, files: [integer]) {
    cmd.extra_files = files
}

function exec_ext_cmd_stdout(mutable cmd: ExecCmd, writer: integer) {
    cmd.stdout = writer
}

function exec_ext_cmd_stderr(mutable cmd: ExecCmd, writer: integer) {
    cmd.stderr = writer
}

function exec_ext_cmd_err(cmd: ExecCmd) -> Option<Error> {
    return cmd.err
}

function exec_ext_cmd_sys_proc_attr(mutable cmd: ExecCmd, attributes: integer) {
    cmd.sys_proc_attr = attributes
}

function exec_ext_cmd_wait_delay(mutable cmd: ExecCmd, delay: Duration) {
    cmd.wait_delay_ns = delay.nanoseconds
}

function exec_ext_exit_error_system_time(problem: ExitError) -> Duration {
    let _ = problem
    return time.nanoseconds(0)
}

function exec_ext_exit_error_user_time(problem: ExitError) -> Duration {
    let _ = problem
    return time.nanoseconds(0)
}

function exec_ext_exit_error_sys_usage(problem: ExitError) -> ProcessStatus {
    return problem.status
}
