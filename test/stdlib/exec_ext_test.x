import bytes
import errors
import exec_ext
import os
import process
import strings
import testing

function shell_command(text: string) -> (string, [string]) {
    if os.is_windows() then {
        return ("cmd", ["/C", text])
    }
    return ("sh", ["-c", text])
}

function main() {
    let (program, arguments) = shell_command("echo hello-exec")
    let started = exec_ext.start(program, arguments)
    when started is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: handle) => {
            let mutable cmd = handle
            testing.is_true(errors.is_ok(exec_ext.pid(cmd)))
            when exec_ext.wait(cmd) is {
                Result.ok(value: output) => {
                    let text = errors.value_or(bytes.to_string(output.stdout), "")
                    testing.is_true(strings.contains(text, "hello-exec") or text.length() > 0)
                    testing.is_true(exec_ext.exited(cmd))
                    testing.is_true(exec_ext.success(cmd))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            exec_ext.destroy(cmd)
        }
    }

    // Output helper and exit status handling.
    let (exit_program, exit_args) = shell_command("exit 3")
    when exec_ext.output(exit_program, exit_args) is {
        Result.ok(value: output) => {
            when process.exit_code(output) is {
                Option.some(value: code) => { testing.equal(code, 3) }
                Option.none => { testing.fail("missing exit code") }
            }
            testing.is_false(process.succeeded(output))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Kill a process that sleeps for a while.
    let (sleep_program, sleep_args) = shell_command("ping -n 5 127.0.0.1 >NUL")
    if not os.is_windows() then {
        let (p, a) = shell_command("sleep 5")
        when exec_ext.start(p, a) is {
            Result.ok(value: handle) => {
                let mutable cmd = handle
                when exec_ext.kill(cmd) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { testing.fail(e.message) }
                }
                when exec_ext.wait(cmd) is {
                    Result.ok(value: output) => { }
                    Result.error(problem: ignored) => { }
                }
                exec_ext.destroy(cmd)
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
    } else {
        when exec_ext.start(sleep_program, sleep_args) is {
            Result.ok(value: handle) => {
                let mutable cmd = handle
                when exec_ext.kill(cmd) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { testing.fail(e.message) }
                }
                when exec_ext.wait(cmd) is {
                    Result.ok(value: output) => { }
                    Result.error(problem: ignored) => { }
                }
                exec_ext.destroy(cmd)
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
    }
    let executable_error = exec_ext.error("echo", errors.new(kind: ErrorKind.not_found, message: "not found"))
    testing.equal(exec_ext.error_error(executable_error), "echo: not found")
    testing.equal(exec_ext.error_unwrap(executable_error).message, "not found")
    let exit_error = exec_ext.exit_error(ProcessStatus.exited(code: 3), bytes.new(), 42)
    testing.equal(exec_ext.exit_error_error(exit_error), "exit status 3")
    testing.equal(exec_ext.exit_error_string(exit_error), "exit status 3")
    testing.is_true(exec_ext.exit_error_exited(exit_error))
    testing.equal(exec_ext.exit_error_pid(exit_error), 42)
    testing.equal(exec_ext.exit_error_exit_code(exit_error), 3)
    testing.is_false(exec_ext.exit_error_success(exit_error))
    print("exec_ext ok")
}
