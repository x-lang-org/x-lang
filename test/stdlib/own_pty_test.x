// Cross-platform pseudo-terminal test.
//
// On Windows it exercises the real ConPTY path: open a pseudoconsole, spawn
// cmd.exe attached to it, write commands over the input pipe, read terminal
// output (including output produced by variable expansion, so the check does
// not just match echoed input), resize the window while the client is alive,
// observe the child's exit status, and close the session.  On POSIX it opens
// /dev/ptmx, spawns /bin/sh on the slave and reads the command output.

import bytes
import errors
import os
import process
import pty
import testing

function read_until(master: integer, marker: string, max_reads: integer) -> boolean {
    let needle = bytes.from_string(marker)
    let mutable seen = bytes.new()
    let mutable found = false
    let mutable attempts = 0
    while not found and attempts < max_reads {
        let step = pty.read(master, 4096)
        when step is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    testing.fail("pty.read returned empty data before marker " + marker)
                }
                bytes.append_bytes(seen, data)
                if bytes.contains(seen, needle) then {
                    found = true
                }
            }
            Result.error(problem: e) => {
                testing.fail("pty.read failed: " + e.message)
            }
        }
        attempts += 1
    }
    return found
}

function expect_ok(result: Result<unit, Error>, what: string) {
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(what + ": " + e.message) }
    }
}

function windows_cmd_path() -> string {
    return "C:\\Windows\\System32\\cmd.exe"
}

function test_windows_pty() {
    let opened = pty.open()
    let mutable pair = PtyPair(master: -1, slave: -1, name: "")
    when opened is {
        Result.ok(value: p) => { pair = p }
        Result.error(problem: e) => { testing.fail("windows pty.open: " + e.message) }
    }
    testing.equal(pair.name, "conpty", "windows pty name")
    testing.is_true(pair.master == pair.slave, "windows pty master/slave alias")
    testing.is_true(pair.master > 0, "windows pty handle")
    testing.is_true(pty.isatty(pair.master), "windows pty handle is a tty")
    testing.is_false(pty.isatty(999999), "invalid handle is not a tty")

    expect_ok(pty.resize(pair.master, 30, 100), "pty.resize initial")
    testing.is_true(errors.is_kind(pty.resize(pair.master, -1, 80), ErrorKind.invalid_input), "negative row resize rejected")
    testing.is_true(errors.is_kind(pty.resize(pair.master, 30, 40000), ErrorKind.invalid_input), "oversized col resize rejected")
    testing.is_true(errors.is_kind(pty.resize(999999, 24, 80), ErrorKind.invalid_state), "invalid handle resize rejected")

    // Error path: a missing executable must be reported without attaching.
    let bad_pair_res = pty.open()
    let mutable bad_pair = PtyPair(master: -1, slave: -1, name: "")
    when bad_pair_res is {
        Result.ok(value: p) => { bad_pair = p }
        Result.error(problem: e) => { testing.fail("second pty.open: " + e.message) }
    }
    let missing = pty.spawn("C:\\Windows\\System32\\x-no-such-pty-program.exe", [], "", bad_pair.master)
    testing.is_true(errors.is_kind(missing, ErrorKind.not_found), "missing program reports not_found")
    expect_ok(pty.close(bad_pair.master), "close unused pty")

    let spawned = pty.spawn(windows_cmd_path(), ["/D", "/Q"], "", pair.master)
    let mutable proc = PtyProcess(handle: -1)
    when spawned is {
        Result.ok(value: p) => { proc = p }
        Result.error(problem: e) => { testing.fail("windows pty.spawn: " + e.message) }
    }
    let pid_result = pty.process_pid(proc)
    when pid_result is {
        Result.ok(value: pid) => { testing.is_true(pid > 0, "windows pty child pid") }
        Result.error(problem: e) => { testing.fail("windows pty pid: " + e.message) }
    }
    let second = pty.spawn(windows_cmd_path(), ["/D", "/C", "exit", "0"], "", pair.master)
    testing.is_true(errors.is_kind(second, ErrorKind.invalid_state), "second spawn on same conpty rejected")

    let marker1 = "CONPTY_OWN_MARK_42"
    let command1 = "set P1=OWN_\r\nset P2=MARK_42\r\necho CONPTY_%P1%%P2%\r\n"
    let c1 = pty.write(pair.master, bytes.from_string(command1))
    when c1 is {
        Result.ok(value: count) => { testing.equal(count, command1.length(), "pty.write returns full count") }
        Result.error(problem: e) => { testing.fail("pty.write: " + e.message) }
    }
    testing.is_true(read_until(pair.master, marker1, 64), "windows pty read command output")

    expect_ok(pty.resize(pair.master, 40, 120), "pty.resize while running")
    let marker2 = "CONPTY_RESIZE_OK_99"
    let command2 = "set Q1=RESIZE_\r\nset Q2=OK_99\r\necho CONPTY_%Q1%%Q2%\r\n"
    expect_ok(pty.write_all(pair.master, bytes.from_string(command2)), "pty.write_all after resize")
    testing.is_true(read_until(pair.master, marker2, 64), "windows pty still responsive after resize")

    expect_ok(pty.write_all(pair.master, bytes.from_string("exit /b 7\r\n")), "pty.write exit command")
    let waited = pty.process_wait(proc)
    when waited is {
        Result.ok(value: status) => {
            when status is {
                ProcessStatus.exited(code: code) => { testing.equal(code, 7, "windows pty child exit code") }
                ProcessStatus.signaled(signal: _) => { testing.fail("windows pty child should exit normally") }
            }
        }
        Result.error(problem: e) => { testing.fail("pty.process.wait: " + e.message) }
    }
    expect_ok(pty.process_destroy(proc), "pty.process.destroy")
    expect_ok(pty.close(pair.master), "pty.close")
    testing.is_false(pty.isatty(pair.master), "closed pty is not a tty")
    testing.is_true(errors.is_kind(pty.close(pair.master), ErrorKind.invalid_state), "double close rejected")
    testing.is_true(errors.is_kind(pty.resize(pair.master, 24, 80), ErrorKind.invalid_state), "resize after close rejected")
    testing.is_true(errors.is_kind(pty.write_all(pair.master, bytes.from_string("x")), ErrorKind.invalid_state), "write after close rejected")
    testing.is_true(errors.is_kind(pty.read(pair.master, 16), ErrorKind.invalid_state), "read after close rejected")
}

function test_windows_pty_kill() {
    let opened = pty.open()
    let mutable pair = PtyPair(master: -1, slave: -1, name: "")
    when opened is {
        Result.ok(value: p) => { pair = p }
        Result.error(problem: e) => { testing.fail("kill pty.open: " + e.message) }
    }
    let spawned = pty.spawn(windows_cmd_path(), ["/D", "/Q"], "", pair.master)
    let mutable proc = PtyProcess(handle: -1)
    when spawned is {
        Result.ok(value: p) => { proc = p }
        Result.error(problem: e) => { testing.fail("kill pty.spawn: " + e.message) }
    }
    expect_ok(pty.write_all(pair.master, bytes.from_string("echo PTY_KILL_READY\r\n")), "kill write")
    testing.is_true(read_until(pair.master, "PTY_KILL_READY", 64), "kill child started")
    expect_ok(pty.process_kill(proc), "pty.process.kill")
    let waited = pty.process_wait(proc)
    testing.is_true(errors.is_ok(waited), "wait after pty kill")
    expect_ok(pty.process_destroy(proc), "destroy after pty kill")
    expect_ok(pty.close(pair.master), "close after pty kill")
}

function test_windows_pty_eof() {
    let opened = pty.open()
    let mutable pair = PtyPair(master: -1, slave: -1, name: "")
    when opened is {
        Result.ok(value: p) => { pair = p }
        Result.error(problem: e) => { testing.fail("eof pty.open: " + e.message) }
    }
    let spawned = pty.spawn(windows_cmd_path(), ["/D", "/C", "echo CONPTY_EOF_MARKER_31"], "", pair.master)
    let mutable proc = PtyProcess(handle: -1)
    when spawned is {
        Result.ok(value: p) => { proc = p }
        Result.error(problem: e) => { testing.fail("eof pty.spawn: " + e.message) }
    }
    let needle = bytes.from_string("CONPTY_EOF_MARKER_31")
    let mutable seen = bytes.new()
    let mutable eof = false
    let mutable reads = 0
    while not eof and reads < 64 {
        when pty.read(pair.master, 4096) is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    eof = true
                } else {
                    bytes.append_bytes(seen, data)
                }
            }
            Result.error(problem: e) => { testing.fail("eof pty.read: " + e.message) }
        }
        reads += 1
    }
    testing.is_true(eof, "pty.read reports EOF after client exit")
    testing.is_true(bytes.contains(seen, needle), "pty output drained before EOF")
    let waited = pty.process_wait(proc)
    when waited is {
        Result.ok(value: status) => {
            when status is {
                ProcessStatus.exited(code: code) => { testing.equal(code, 0, "eof child exit code") }
                ProcessStatus.signaled(signal: _) => { testing.fail("eof child should exit normally") }
            }
        }
        Result.error(problem: e) => { testing.fail("eof pty wait: " + e.message) }
    }
    expect_ok(pty.process_destroy(proc), "eof process destroy")
    expect_ok(pty.close(pair.master), "eof pty close")
}

function test_posix_pty() {
    let opened = pty.open()
    let mutable pair = PtyPair(master: -1, slave: -1, name: "")
    when opened is {
        Result.ok(value: p) => { pair = p }
        Result.error(problem: e) => { testing.fail("posix pty.open: " + e.message) }
    }
    testing.is_true(pair.name.length() > 0, "posix pty name")
    testing.is_true(pty.isatty(pair.master), "posix pty master is a tty")
    expect_ok(pty.resize(pair.master, 30, 100), "posix pty resize")

    let spawned = pty.spawn("/bin/sh", ["-c", "printf 'POSIX_PTY_MARKER_17\\n'"], "", pair.slave)
    let mutable proc = PtyProcess(handle: -1)
    when spawned is {
        Result.ok(value: p) => { proc = p }
        Result.error(problem: e) => { testing.fail("posix pty.spawn: " + e.message) }
    }
    expect_ok(pty.close(pair.slave), "posix close slave after spawn")
    let ok = read_until(pair.master, "POSIX_PTY_MARKER_17", 32)
    testing.is_true(ok, "posix pty read marker")
    let waited = pty.process_wait(proc)
    testing.is_true(errors.is_ok(waited), "posix pty wait")
    expect_ok(pty.process_destroy(proc), "posix pty destroy")
    expect_ok(pty.close(pair.master), "posix pty close")
}

function main() {
    if os.is_windows() then {
        test_windows_pty()
        test_windows_pty_kill()
        test_windows_pty_eof()
    } else {
        test_posix_pty()
    }
    print("own_pty_test ok")
}
