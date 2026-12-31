// X standard library: subprocess execution without an implicit shell (module
// process)
//
// process.run starts a program with an explicit argument array (never a shell
// command line), feeds optional stdin bytes and collects stdout/stderr and
// the exit status.  A non-zero exit code is a normal ProcessStatus, not a
// library error.  process.shell is the explicit shell entry point and carries
// command-injection risk when its command string contains untrusted input.

module process

import bytes
import errors
import filesystem
import os
import path

choice ProcessStatus {
    exited(code: integer),
    signaled(signal: integer),
}

record ProcessOutput {
    status: ProcessStatus,
    stdout: Bytes,
    stderr: Bytes,
}

record Command {
    program: string,
    arguments: [string],
    working_directory: string,
    stdin: Bytes,
}

function process_run(program: string, arguments: [string], stdin: Bytes = bytes.new(), working_directory: string = "") -> Result<ProcessOutput, Error> {
    let (status, payload) = _runtime_process_run(program, arguments, stdin, working_directory)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (kind, code, stdout_data, stderr_data) = payload
    let mutable process_status = ProcessStatus.exited(code: code)
    if kind == 1 then {
        process_status = ProcessStatus.signaled(signal: code)
    }
    return Result.ok(value: ProcessOutput(
        status: process_status,
        stdout: stdout_data,
        stderr: stderr_data))
}

function process_run_with_input(program: string, arguments: [string], input: string, working_directory: string = "") -> Result<ProcessOutput, Error> {
    return process_run(program, arguments, bytes.from_string(input), working_directory)
}

function process_execute(command: Command) -> Result<ProcessOutput, Error> {
    return process_run(command.program, command.arguments, command.stdin, command.working_directory)
}

function process_command(program: string, arguments: [string] = [], stdin: Bytes = bytes.new(), working_directory: string = "") -> Command {
    return Command(
        program: program,
        arguments: arguments,
        working_directory: working_directory,
        stdin: stdin)
}

function process_command_arguments(command: Command, arguments: [string]) -> Command {
    return Command(
        program: command.program,
        arguments: arguments,
        working_directory: command.working_directory,
        stdin: command.stdin)
}

function process_command_stdin(command: Command, stdin: Bytes) -> Command {
    return Command(
        program: command.program,
        arguments: command.arguments,
        working_directory: command.working_directory,
        stdin: stdin)
}

function process_command_stdin_text(command: Command, input: string) -> Command {
    return process_command_stdin(command, bytes.from_string(input))
}

function process_command_working_directory(command: Command, working_directory: string) -> Command {
    return Command(
        program: command.program,
        arguments: command.arguments,
        working_directory: working_directory,
        stdin: command.stdin)
}

function process_exit_code(output: ProcessOutput) -> Option<integer> {
    when output.status is {
        ProcessStatus.exited(code: code) => { return Option.some(value: code) }
        ProcessStatus.signaled(signal: signal) => { return Option.none }
    }
}

function process_signal(output: ProcessOutput) -> Option<integer> {
    when output.status is {
        ProcessStatus.exited(code: code) => { return Option.none }
        ProcessStatus.signaled(signal: signal) => { return Option.some(value: signal) }
    }
}

function process_succeeded(output: ProcessOutput) -> boolean {
    when output.status is {
        ProcessStatus.exited(code: code) => { return code == 0 }
        ProcessStatus.signaled(signal: signal) => { return false }
    }
}

function process_exited_status(code: integer) -> ProcessStatus {
    return ProcessStatus.exited(code: code)
}

function process_status_name(status: ProcessStatus) -> string {
    when status is {
        ProcessStatus.exited(code: code) => { return "exited" }
        ProcessStatus.signaled(signal: signal) => { return "signaled" }
    }
}

function process_stdout_text(output: ProcessOutput) -> Result<string, Error> {
    return bytes.to_string(output.stdout)
}

function process_stderr_text(output: ProcessOutput) -> Result<string, Error> {
    return bytes.to_string(output.stderr)
}

function process_which_in(program: string, search_path: string) -> Option<string> {
    if program.length() == 0 then {
        return Option.none
    }
    let directories = path.split_list(search_path)
    let windows = os.is_windows()
    let mutable extensions: [string] = [""]
    if windows then {
        extensions = []
        let pathext = os.environment("PATHEXT")
        when pathext is {
            Option.some(value: raw) => {
                let parts = path.split_list(raw)
                let mutable index = 0
                while index < parts.length() {
                    if parts[index].length() > 0 then {
                        extensions.push(parts[index])
                    }
                    index += 1
                }
            }
            Option.none => {
                extensions.push(".COM")
                extensions.push(".EXE")
                extensions.push(".BAT")
                extensions.push(".CMD")
            }
        }
        extensions.push("")
    }
    let mutable directory_index = 0
    while directory_index < directories.length() {
        let mutable directory = directories[directory_index]
        if directory.length() == 0 then {
            directory = "."
        }
        let mutable extension_index = 0
        while extension_index < extensions.length() {
            let candidate_name = program + extensions[extension_index]
            let candidate = path.join([directory, candidate_name])
            let info = filesystem.metadata(candidate)
            when info is {
                Result.ok(value: metadata) => {
                    if metadata.is_file then {
                        return Option.some(value: candidate)
                    }
                }
                Result.error(problem: e) => { }
            }
            extension_index += 1
        }
        directory_index += 1
    }
    return Option.none
}

function process_has_path_separator(value: string) -> boolean {
    let separator = path.separator()
    let mutable index = 0
    while index < value.length() {
        if value[index] == separator[0] or value[index] == '/' then {
            return true
        }
        index += 1
    }
    return false
}

function process_which(program: string) -> Option<string> {
    if program.length() == 0 then {
        return Option.none
    }
    if process_has_path_separator(program) then {
        let info = filesystem.metadata(program)
        when info is {
            Result.ok(value: metadata) => {
                if metadata.is_file then {
                    return Option.some(value: program)
                }
            }
            Result.error(problem: e) => { }
        }
        return Option.none
    }
    let search = os.environment("PATH")
    when search is {
        Option.some(value: search_path) => {
            return process_which_in(program, search_path)
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function process_shell(command: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_shell(command)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

// ---------------------------------------------------------------- raw handle bridge
//
// Thin pure-X adapters over the existing process primitive boundary.  They
// expose the raw handle API used by the pure-X XIR interpreter without
// closing stdin at spawn time or adding any new C runtime entry point.

function process_raw_spawn(program: string, arguments: [string], working_directory: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_spawn(program, arguments, working_directory)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_spawn_ex(program: string, arguments: [string], working_directory: string, flags: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_spawn_ex(program, arguments, working_directory, flags)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_pid(handle: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_id(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_read_stdout(handle: integer, max_bytes: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_process_read_stdout(handle, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_read_stderr(handle: integer, max_bytes: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_process_read_stderr(handle, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_write_stdin(handle: integer, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_write_stdin(handle, data)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_close_stdin(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_close_stdin(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function process_raw_wait(handle: integer) -> Result<(integer, integer), Error> {
    let (status, payload) = _runtime_process_wait(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_try_wait(handle: integer) -> Result<(boolean, integer, integer), Error> {
    let (status, payload) = _runtime_process_try_wait(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_kill(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_kill(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function process_raw_kill_tree(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_kill_tree(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function process_raw_group_leader(handle: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_group_leader(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function process_raw_signal_group(handle: integer, signal_number: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_signal_group(handle, signal_number)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function process_raw_setpgid(handle: integer, pgid: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_setpgid(handle, pgid)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function process_raw_destroy(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_destroy(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}
