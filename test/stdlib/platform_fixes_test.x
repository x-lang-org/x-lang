import bytes
import errors
import exec_ext
import filesystem
import fstest
import os
import process
import pty
import signal
import slog
import strings
import testing
import time
import time_ext
import timex
import user

function expect_datetime(actual: DateTime, expected: DateTime, label: string) {
    testing.equal(actual.year, expected.year, label + " year")
    testing.equal(actual.month, expected.month, label + " month")
    testing.equal(actual.day, expected.day, label + " day")
    testing.equal(actual.hour, expected.hour, label + " hour")
    testing.equal(actual.minute, expected.minute, label + " minute")
    testing.equal(actual.second, expected.second, label + " second")
    testing.equal(actual.nanosecond, expected.nanosecond, label + " nanosecond")
    testing.equal(actual.offset_seconds, expected.offset_seconds, label + " offset")
}

function unix_nanos(dt: DateTime) -> integer {
    when time.datetime_to_unix_nanoseconds(dt) is {
        Result.ok(value: nanos) => { return nanos }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return 0
}

function test_filesystem() {
    testing.is_true(errors.is_kind(
        filesystem.open("__platform_fixes_missing__", read: true, truncate: true),
        ErrorKind.invalid_input), "truncate without write must be rejected")
    testing.is_true(errors.is_kind(
        filesystem.open("__platform_fixes_missing__", append: true, truncate: true),
        ErrorKind.invalid_input), "append+truncate without write must be rejected")
}

function test_fstest() {
    let mutable fs = fstest.new_map_fs()
    fstest.put(fs, "dir/a.txt", fstest.map_file(bytes.from_string("absolute")))
    fstest.put(fs, "rootlink", fstest.map_file(bytes.from_string("/dir/a.txt"), 134217728))
    fstest.put(fs, "dir/sub/link", fstest.map_file(bytes.from_string("/dir/a.txt"), 134217728))
    fstest.put(fs, "[ab].txt", fstest.map_file(bytes.from_string("brackets")))
    when fstest.read_file(fs, "rootlink") is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "absolute") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.read_file(fs, "dir/sub/link") is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "absolute") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_false(fstest.has_meta("[ab]"), "brackets are literal in fstest patterns")
    testing.is_false(fstest.has_meta("a\\b"), "backslash is literal in fstest patterns")
    testing.is_true(fstest.has_meta("*.txt"))
    when fstest.open(fs, "dir/a.txt") is {
        Result.ok(value: handle) => {
            testing.is_true(errors.is_kind(fstest.handle_read(handle, -1), ErrorKind.invalid_input))
            testing.is_true(errors.is_kind(fstest.handle_read_at(handle, 0, -1), ErrorKind.invalid_input))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_time() {
    when time.parse_iso8601("2024-01-02T03:04:05+05:30:45") is {
        Result.ok(value: dt) => {
            testing.equal(dt.hour, 3)
            testing.equal(dt.minute, 4)
            testing.equal(dt.second, 5)
            testing.equal(dt.offset_seconds, 19845)
        }
        Result.error(problem: e) => { testing.fail("seconds offset parse: " + e.message) }
    }
    when time.parse_iso8601("2024-01-02T03:04:05-24:00") is {
        Result.ok(value: dt) => { testing.equal(dt.offset_seconds, -86400) }
        Result.error(problem: e) => { testing.fail("24:00 offset parse: " + e.message) }
    }
    testing.is_true(errors.is_kind(
        time.parse_iso8601("2024-01-02T03:04:05+05:3"),
        ErrorKind.invalid_input), "truncated offset must not read out of bounds")
    testing.is_true(errors.is_kind(
        time.parse_iso8601("2024-01-02T03:04:05+05:30:"),
        ErrorKind.invalid_input), "truncated offset seconds rejected")
    testing.is_true(errors.is_kind(
        time.parse_iso8601("2024-01-02T03:04:05+24:01"),
        ErrorKind.out_of_range), "24:01 offset rejected")
    when time.from_unix_seconds(0, 0, 19845) is {
        Result.ok(value: original) => {
            let encoded = time.to_iso8601(original)
            when time.parse_iso8601(encoded) is {
                Result.ok(value: parsed) => { expect_datetime(parsed, original, "seconds offset roundtrip") }
                Result.error(problem: e) => { testing.fail("roundtrip parse failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_time_ext() {
    let nonzero_offset_zero = DateTime(
        year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0,
        nanosecond: 0, offset_seconds: 3600)
    testing.is_false(time_ext.datetime_is_zero(nonzero_offset_zero),
        "zero datetime must have zero offset")
    when time.from_unix_seconds(-1, 500000000, 0) is {
        Result.ok(value: dt) => {
            when time_ext.datetime_truncate(dt, time.seconds(1)) is {
                Result.ok(value: truncated) => {
                    testing.equal(unix_nanos(truncated), 0, "negative half-second truncates toward zero")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.from_unix_seconds(-2, 500000000, 0) is {
        Result.ok(value: dt) => {
            when time_ext.datetime_truncate(dt, time.seconds(1)) is {
                Result.ok(value: truncated) => {
                    testing.equal(unix_nanos(truncated), -1000000000, "negative 1.5s truncates toward zero")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_timex() {
    testing.equal(time.duration_nanoseconds(timex.duration_new(1, 500000000)), 1500000000)
    testing.equal(time.duration_nanoseconds(timex.duration_new(9223372036, 854775807)), 9223372036854775807)
    testing.equal(time.duration_nanoseconds(timex.duration_from_days(106751)), 9223286400000000000)
    testing.equal(time.duration_nanoseconds(timex.duration_from_weeks(15250)), 9223200000000000000)
    testing.equal(time.duration_nanoseconds(timex.duration_from_micros(9223372036854775)), 9223372036854775000)
}

function test_process_pty_exec() {
    testing.is_true(process.has_path_separator("a/b"), "slash is always a separator")
    testing.is_false(process.has_path_separator("abc"))
    testing.is_true(errors.is_kind(pty.resize(0, -1, 80), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(pty.resize(0, 24, 65536), ErrorKind.invalid_input))
    if os.is_windows() then {
        testing.is_true(errors.is_kind(pty.resize(0, 32768, 80), ErrorKind.invalid_input))
    }
    testing.equal(exec_ext.signal_number(Signal.interrupt), 2)
    testing.equal(exec_ext.signal_number(Signal.terminate), 15)
    testing.equal(exec_ext.signal_number(Signal.abort_process), 6)
    testing.equal(exec_ext.signal_number(Signal.floating_point_error), 8)
    testing.equal(exec_ext.signal_number(Signal.illegal_instruction), 4)
    testing.equal(exec_ext.signal_number(Signal.segmentation_violation), 11)
    let fake = ExecCmd(
        program: "", arguments: [], directory: "", handle: 999999,
        started: false, finished: false, exit_kind: 0, exit_code: 0,
        env: [], env_set: false, extra_files: [], stdout: 0, stderr: 0,
        err: Option.none, sys_proc_attr: 0, wait_delay_ns: 0)
    let sig_result = exec_ext.process_signal(fake, Signal.floating_point_error)
    testing.is_true(errors.is_kind(sig_result, ErrorKind.invalid_state),
        "signal dispatch reaches runtime for all signal kinds")
    let mutable cmd = fake
    exec_ext.cmd_env(cmd, [])
    when exec_ext.cmd_environ_result(cmd) is {
        Result.ok(value: values) => { testing.equal(values.length(), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty_env = exec_ext.cmd_environ(cmd)
    testing.equal(empty_env.length(), 0)
    exec_ext.cmd_env(cmd, ["A=1"])
    let one_env = exec_ext.cmd_environ(cmd)
    testing.equal(one_env.length(), 1)
    testing.equal(one_env[0], "A=1")
}

function read_file_text(path: string) -> string {
    when filesystem.read_text(path) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return ""
}

function test_slog() {
    let rec = slog.new_record(SlogLevel.info, "m")
    slog.record_add(rec, [slog.string("k", "v")])
    let full = slog.apply_attr_context(rec, [slog.string("h", "x")], "g")
    let attrs = slog.record_attrs(full)
    testing.equal(attrs.length(), 2)
    testing.equal(attrs[0].key, "g.h")
    testing.equal(attrs[1].key, "g.k")
    let created = filesystem.temporary_file()
    let mutable path = ""
    when created is {
        Result.ok(value: file_path) => { path = file_path }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(path, read: true, write: true, truncate: true) is {
        Result.ok(value: file) => {
            let base = slog.new_json_handler(file.handle, SlogLevel.info)
            let handler = slog.json_handler_with_group(base, "g")
            when slog.json_handler_handle(handler, rec) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let text = read_file_text(path)
    testing.is_true(strings.contains(text, "\"g.k\":\"v\""), "json handler applies group prefix")
    filesystem.remove_file(path)
}

function test_user() {
    when user.current() is {
        Result.ok(value: account) => {
            when user.lookup_group(account.gid) is {
                Result.ok(value: group) => { testing.equal(group.gid, account.gid) }
                Result.error(problem: e) => { testing.fail("current gid group lookup failed: " + e.message) }
            }
            testing.is_true(errors.is_kind(user.lookup_group("no-such-group-xyz"), ErrorKind.not_found))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    test_filesystem()
    test_fstest()
    test_time()
    test_time_ext()
    test_timex()
    test_process_pty_exec()
    test_slog()
    test_user()
    print("platform fixes ok")
}
