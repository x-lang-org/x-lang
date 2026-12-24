import bytes
import command_line
import errors
import filesystem
import io
import logging
import os
import path
import process
import strings
import testing
import time

function expect_ok_text(result: Result<string, Error>, expected: string) {
    when result is {
        Result.ok(value: text) => { testing.equal(text, expected) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function expect_ok_bytes_text(result: Result<Bytes, Error>, expected: string) {
    when result is {
        Result.ok(value: data) => {
            let text = bytes.to_string(data)
            when text is {
                Result.ok(value: content) => { testing.equal(content, expected) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    test_io()
    test_filesystem()
    test_path()
    test_os()
    test_process()
    test_time()
    test_command_line()
    test_logging()
    print("new platform ok")
}

function test_io() {
    let temp_file = filesystem.temporary_file()
    let mutable file_path = ""
    when temp_file is {
        Result.ok(value: created) => { file_path = created }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.write_text(file_path, "abcdefghij\nsecond line\r\nthird line") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            expect_ok_bytes_text(io.read_exact(file.handle, 3), "abc")
            when io.read_byte(file.handle) is {
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: byte) => { testing.equal(byte, 100) }
                        Option.none => { testing.fail("io.read_byte: missing byte") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            expect_ok_bytes_text(io.read_limited(file.handle, 3), "efg")
            expect_ok_bytes_text(io.read_limited(file.handle, 0), "")
            when io.read_lines(file.handle) is {
                Result.ok(value: lines) => {
                    testing.equal(lines.length(), 3)
                    testing.equal(lines[0], "hij")
                    testing.equal(lines[1], "second line")
                    testing.equal(lines[2], "third line")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let beyond = io.read_exact(file.handle, 4)
            testing.is_true(errors.is_kind(beyond, ErrorKind.invalid_data))
            let negative = io.read_exact(file.handle, -1)
            testing.is_true(errors.is_kind(negative, ErrorKind.invalid_input))
            let negative_limit = io.read_limited(file.handle, -1)
            testing.is_true(errors.is_kind(negative_limit, ErrorKind.invalid_input))
            when filesystem.file_close(file) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Buffered reader exact reads and read_all.
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = io.buffered_reader(file.handle, 4)
            expect_ok_bytes_text(io.buffered_read_exact(reader, 5), "abcde")
            when io.buffered_read_all(reader) is {
                Result.ok(value: rest) => {
                    let text = bytes.to_string(rest)
                    when text is {
                        Result.ok(value: content) => {
                            testing.equal(content, "fghij\nsecond line\r\nthird line")
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Buffered writer line writes and raw byte writes.
    let out_path = file_path + ".out"
    when filesystem.open(out_path, write: true, truncate: true) is {
        Result.ok(value: file) => {
            let mutable writer = io.buffered_writer(file.handle, 8)
            when io.buffered_write_line(writer, "one") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when io.buffered_write_line(writer, "two") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when io.buffered_flush(writer) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.equal(bytes.length(writer.buffer), 0)
            when io.write_line(file.handle, "three") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when io.write_byte(file.handle, 33) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let bad_byte = io.write_byte(file.handle, 300)
            testing.is_true(errors.is_kind(bad_byte, ErrorKind.invalid_input))
            when io.flush(file.handle) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    expect_ok_text(filesystem.read_text(out_path), "one\ntwo\nthree\n!")

    // Limited copy.
    let copy_path = file_path + ".copy"
    when filesystem.open(out_path, read: true) is {
        Result.ok(value: source) => {
            when filesystem.open(copy_path, write: true, truncate: true) is {
                Result.ok(value: target) => {
                    let copied = io.copy_limited(source.handle, target.handle, 7)
                    when copied is {
                        Result.ok(value: count) => { testing.equal(count, 7) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    filesystem.file_close(target)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(source)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    expect_ok_text(filesystem.read_text(copy_path), "one\ntwo")

    // Buffered flush failure must retain buffered bytes.
    let mutable bad_writer = io.buffered_writer(-1, 16)
    when io.buffered_write_text(bad_writer, "keep") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_flush = io.buffered_flush(bad_writer)
    testing.is_true(errors.is_error(bad_flush))
    testing.equal(bytes.length(bad_writer.buffer), 4)

    filesystem.remove_file(file_path)
    filesystem.remove_file(out_path)
    filesystem.remove_file(copy_path)
}

function test_filesystem() {
    let base_result = filesystem.temporary_directory()
    let mutable base = ""
    when base_result is {
        Result.ok(value: directory) => { base = directory }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let nested = path.join([base, "sub", "deep"])
    when filesystem.create_directories(nested) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.is_empty_directory(nested) is {
        Result.ok(value: empty) => { testing.is_true(empty) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let leaf = path.join([nested, "leaf.txt"])
    when filesystem.create_empty_file(leaf) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.metadata(leaf) is {
        Result.ok(value: info) => { testing.equal(info.size, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.is_empty_directory(nested) is {
        Result.ok(value: empty) => { testing.is_false(empty) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.append_bytes(leaf, bytes.from_string("hello")) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.append_text(leaf, " world") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    expect_ok_text(filesystem.read_text(leaf), "hello world")

    // Walk lists every descendant sorted.
    when filesystem.walk(base) is {
        Result.ok(value: entries) => {
            let mutable found_nested = false
            let mutable found_sub = false
            let mutable found_leaf = false
            let mutable index = 0
            while index < entries.length() {
                let cleaned = path.clean(entries[index])
                if cleaned == path.clean(nested) then { found_nested = true }
                if cleaned == path.clean(path.join([base, "sub"])) then { found_sub = true }
                if cleaned == path.clean(leaf) then { found_leaf = true }
                index += 1
            }
            testing.is_true(found_nested)
            testing.is_true(found_sub)
            testing.is_true(found_leaf)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // File handle helpers and read_all_text.
    when filesystem.open(leaf, read: true) is {
        Result.ok(value: file) => {
            when filesystem.file_read_line(file) is {
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: line) => { testing.equal(line, "hello world") }
                        Option.none => { testing.fail("missing line") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when filesystem.file_size(file) is {
                Result.ok(value: size) => { testing.equal(size, 11) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when filesystem.file_seek_start(file, 0) is {
                Result.ok(value: position) => { testing.equal(position, 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            expect_ok_bytes_text(filesystem.file_read_bytes(file, 5), "hello")
            when filesystem.file_seek_end(file, 0) is {
                Result.ok(value: end_position) => { testing.equal(end_position, 11) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_rewind(file)
            when filesystem.file_read_all_text(file) is {
                Result.ok(value: text) => { testing.equal(text, "hello world") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // File write_text through an open handle.
    let write_path = path.join([nested, "written.txt"])
    when filesystem.open(write_path, write: true, truncate: true) is {
        Result.ok(value: file) => {
            when filesystem.file_write_text(file, "from handle") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_flush(file)
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    expect_ok_text(filesystem.read_text(write_path), "from handle")

    // Absolute path resolution against the current directory.
    let relative_name = "x-stdlib-relative-probe-not-created.txt"
    when filesystem.absolute_path(relative_name) is {
        Result.ok(value: resolved) => {
            testing.is_true(path.is_absolute(resolved))
            testing.is_true(strings.ends_with(path.base_name(resolved), relative_name))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let already_absolute = path.join([base, "sub", "..", "sub", "deep"])
    when filesystem.absolute_path(already_absolute) is {
        Result.ok(value: resolved) => {
            testing.equal(path.clean(resolved), path.clean(nested))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // remove_all on a populated tree and on a missing path.
    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_false(filesystem.exists(base))
    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function expect_ok_relative(result: Result<string, Error>, expected: string) {
    when result is {
        Result.ok(value: value) => { testing.equal(path.clean_style(value, false), expected) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_path() {
    let posix_components = path.components_style("/a/b/../c", false)
    testing.equal(posix_components.length(), 3)
    testing.equal(posix_components[0], "/")
    testing.equal(posix_components[1], "a")
    testing.equal(posix_components[2], "c")

    let windows_components = path.components_style("C:\\a\\b", true)
    testing.equal(windows_components.length(), 3)
    testing.equal(windows_components[0], "C:\\")
    testing.equal(windows_components[1], "a")
    testing.equal(windows_components[2], "b")

    let dotted = path.components_style("./.", false)
    testing.equal(dotted.length(), 0)

    testing.is_true(path.is_clean_style("a/b", false))
    testing.is_false(path.is_clean_style("a/./b", false))
    testing.is_false(path.is_clean_style("a/b/", false))
    testing.is_false(path.is_clean_style("", false))
    testing.is_true(path.is_clean_style("C:\\a\\b", true))

    expect_ok_relative(path.relative_style("/a/b/c", "/a/d/e", false), "../../d/e")
    expect_ok_relative(path.relative_style("/a/b", "/a/b", false), ".")
    expect_ok_relative(path.relative_style("/root", "/root/x/y", false), "x/y")
    expect_ok_relative(path.relative_style("/a/b", "/a/b/c", false), "c")
    let relative_result = path.relative_style("C:\\a", "/a", true)
    testing.is_true(errors.is_kind(relative_result, ErrorKind.invalid_input))
    let windows_relative = path.relative_style("C:\\a", "c:\\a\\b\\c", true)
    when windows_relative is {
        Result.ok(value: value) => { testing.equal(value, "b\\c") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    testing.is_true(path.match_style("*.txt", "file.txt", false))
    testing.is_false(path.match_style("*.txt", "file.md", false))
    testing.is_false(path.match_style("*.txt", "dir/file.txt", false))
    testing.is_true(path.match_style("dir/*.txt", "dir/file.txt", false))
    testing.is_true(path.match_style("a?c", "abc", false))
    testing.is_false(path.match_style("a?c", "a/c", false))
    testing.is_true(path.match_style("**/*.x", "a/b/c.x", false))
    testing.is_true(path.match_style("src/**/*.x", "src/main.x", false))
    testing.is_true(path.match_style("src/**/*.x", "src/a/b/main.x", false))
    testing.is_false(path.match_style("src/*.x", "src/a/main.x", false))
    testing.is_true(path.match_style("*", "anything", false))
    testing.is_false(path.match_style("", "anything", false))
    testing.is_true(path.match_style("C:\\*.txt", "C:\\notes.txt", true))
    testing.is_true(path.match_style("C:/a/*", "C:\\a\\b", true))
}

function test_os() {
    let platform = os.platform()
    testing.equal(os.is_windows(), platform.name == "windows")
    testing.equal(os.is_linux(), platform.name == "linux")
    testing.equal(os.is_macos(), platform.name == "macos")
    testing.equal(os.is_unix(), platform.family == "unix")
    testing.is_true(os.available_parallelism() >= 1)

    let name = "X_STDLIB_NEW_PLATFORM_TEST"
    os.remove_environment(name)
    testing.is_false(os.environment_present(name))
    testing.equal(os.environment_or(name, "fallback"), "fallback")
    testing.is_false(os.environment_equals(name, "value"))
    when os.set_environment(name, "value") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(os.environment_present(name))
    testing.equal(os.environment_or(name, "fallback"), "value")
    testing.is_true(os.environment_equals(name, "value"))
    testing.is_false(os.environment_equals(name, "other"))
    os.remove_environment(name)
    testing.is_false(os.environment_present(name))
}

function test_process() {
    let windows = os.is_windows()
    let mutable program = "sh"
    let mutable echo_args = ["-c", "echo hello"]
    let mutable exit_args = ["-c", "exit 3"]
    let mutable input_program = "cat"
    let mutable input_args: [string] = []
    if windows then {
        program = "cmd.exe"
        echo_args = ["/c", "echo hello"]
        exit_args = ["/c", "exit 3"]
        input_program = "cmd.exe"
        input_args = ["/c", "more"]
    }

    // Command record evaluation and builders.
    let base_command = process.command(program, echo_args)
    testing.equal(base_command.arguments.length(), 2)
    let with_input = process.command_stdin_text(process.command_arguments(base_command, echo_args), "ignored")
    testing.equal(bytes.length(with_input.stdin), 7)
    when process.execute(with_input) is {
        Result.ok(value: output) => {
            testing.is_true(process.succeeded(output))
            testing.equal(process.status_name(output.status), "exited")
            when process.exit_code(output) is {
                Option.some(value: code) => { testing.equal(code, 0) }
                Option.none => { testing.fail("missing exit code") }
            }
            testing.is_none(process.signal(output))
            when process.stdout_text(output) is {
                Result.ok(value: text) => { testing.is_true(strings.contains(text, "hello")) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when process.stderr_text(output) is {
                Result.ok(value: text) => { testing.equal(text, "") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Working directory through Command and run_with_input.
    let dir_result = filesystem.temporary_directory()
    let mutable temp_dir = ""
    when dir_result is {
        Result.ok(value: directory) => { temp_dir = directory }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let in_dir = process.command_working_directory(
        process.command_stdin_text(process.command_working_directory(base_command, temp_dir), "ignored"),
        temp_dir)
    when process.execute(in_dir) is {
        Result.ok(value: output) => {
            testing.is_true(process.succeeded(output))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when process.run_with_input(program, echo_args, "ignored input") is {
        Result.ok(value: output) => {
            testing.is_true(process.succeeded(output))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    if not windows then {
        when process.run_with_input(input_program, input_args, "piped through") is {
            Result.ok(value: output) => {
                when process.stdout_text(output) is {
                    Result.ok(value: text) => { testing.is_true(strings.contains(text, "piped through")) }
                    Result.error(problem: e) => { testing.fail(e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
    }

    // Exit status accessors.
    when process.run(program, exit_args) is {
        Result.ok(value: output) => {
            testing.is_false(process.succeeded(output))
            when process.exit_code(output) is {
                Option.some(value: code) => { testing.equal(code, 3) }
                Option.none => { testing.fail("missing exit code for nonzero status") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let signaled_status = process.exited_status(7)
    testing.equal(process.status_name(signaled_status), "exited")
    when signaled_status is {
        ProcessStatus.exited(code: code) => { testing.equal(code, 7) }
        ProcessStatus.signaled(signal: signal) => { testing.fail("unexpected signaled status") }
    }
    testing.equal(process.status_name(ProcessStatus.signaled(signal: 9)), "signaled")

    // which and which_in against a custom directory.
    let mutable tool_name = "probe-tool"
    if windows then {
        tool_name = "probe-tool.exe"
    }
    let tool_path = path.join([temp_dir, tool_name])
    filesystem.write_text(tool_path, "not executable, just a file")
    let found = process.which_in("probe-tool", temp_dir)
    when found is {
        Option.some(value: candidate) => {
            testing.equal(path.clean(path.directory_name(candidate)), path.clean(temp_dir))
            testing.equal(strings.to_lower(path.base_name(candidate)), strings.to_lower(tool_name))
        }
        Option.none => { testing.fail("process.which_in did not find probe-tool") }
    }
    testing.is_none(process.which_in("x-no-such-tool-anywhere", temp_dir))
    testing.is_none(process.which_in("", temp_dir))
    when process.which(tool_path) is {
        Option.some(value: candidate) => {
            testing.equal(path.clean(candidate), path.clean(tool_path))
        }
        Option.none => { testing.fail("process.which did not find absolute tool path") }
    }
    testing.is_none(process.which(""))
    testing.is_none(process.which("x-stdlib-no-such-program-for-which"))
    filesystem.remove_all(temp_dir)
}

function test_time() {
    testing.equal(time.duration_abs(time.duration_negate(time.seconds(3))).nanoseconds, 3000000000)
    testing.equal(time.duration_abs(time.seconds(2)).nanoseconds, 2000000000)
    testing.equal(time.duration_total_seconds(time.milliseconds(2500)), 2)
    testing.equal(time.duration_total_milliseconds(time.seconds(2)), 2000)

    let instant = time.instant_from_unix_nanoseconds(1000)
    let moved = time.instant_add(instant, time.nanoseconds(500))
    testing.equal(moved.nanoseconds, 1500)
    testing.equal(time.instant_sub(moved, time.nanoseconds(200)).nanoseconds, 1300)
    testing.equal(time.instant_difference(moved, instant).nanoseconds, 500)
    testing.equal(time.instant_compare(instant, moved), -1)
    testing.equal(time.instant_compare(moved, instant), 1)
    testing.equal(time.instant_compare(instant, instant), 0)

    let new_year_result = time.from_unix_seconds(1704067200)
    when new_year_result is {
        Result.ok(value: dt) => {
            testing.equal(dt.year, 2024)
            testing.equal(time.weekday(dt), 1)
            testing.equal(time.weekday_name(dt), "Monday")
            testing.equal(time.day_of_year(dt), 1)
            testing.is_true(time.date_valid(dt))
            testing.equal(time.days_from_epoch(dt), time.days_from_civil(2024, 1, 1))
            testing.equal(time.format_date(dt), "2024-01-01")
            testing.equal(time.format_clock(dt), "00:00:00")
            when time.datetime_to_unix_nanoseconds(dt) is {
                Result.ok(value: nanos) => { testing.equal(nanos, 1704067200000000000) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let next_day = time.datetime_add_days(dt, 1)
            when next_day is {
                Result.ok(value: next) => {
                    testing.equal(time.format_date(next), "2024-01-02")
                    testing.equal(time.weekday(next), 2)
                    testing.equal(time.day_of_year(next), 2)
                    when time.datetime_compare(next, dt) is {
                        Result.ok(value: order) => { testing.equal(order, 1) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let shifted = time.datetime_add_duration(dt, time.milliseconds(1500))
            when shifted is {
                Result.ok(value: value) => {
                    testing.equal(value.nanosecond, 500000000)
                    testing.equal(value.second, 1)
                    testing.equal(time.format_date(value), "2024-01-01")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let offset = time.datetime_to_offset(dt, 7200)
            when offset is {
                Result.ok(value: value) => {
                    testing.equal(value.hour, 2)
                    testing.equal(value.offset_seconds, 7200)
                    testing.equal(time.to_iso8601(value), "2024-01-01T02:00:00+02:00")
                    when time.to_unix_seconds(value) is {
                        Result.ok(value: seconds) => { testing.equal(seconds, 1704067200) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let bad_offset = time.datetime_to_offset(dt, 90000)
            testing.is_true(errors.is_kind(bad_offset, ErrorKind.out_of_range))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let march_first = time.from_unix_seconds(1709251200)
    when march_first is {
        Result.ok(value: dt) => {
            testing.equal(time.day_of_year(dt), 61)
            testing.equal(time.format_date(dt), "2024-03-01")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let invalid = DateTime(
        year: 2023, month: 2, day: 29, hour: 0, minute: 0, second: 0,
        nanosecond: 0, offset_seconds: 0)
    testing.is_false(time.date_valid(invalid))
    let compare_invalid = time.datetime_compare(invalid, invalid)
    testing.is_true(errors.is_kind(compare_invalid, ErrorKind.out_of_range))
}

function test_command_line() {
    let specs = [
        command_line.spec("verbose", "v", help: "be verbose"),
        command_line.spec("output", "o", takes_value: true, repeatable: true),
        command_line.spec("count", "c", takes_value: true, default_value: "1"),
    ]
    let parsed_result = command_line.parse(["--verbose", "-o", "a.txt", "--output=b.txt", "first", "second"], specs)
    when parsed_result is {
        Result.ok(value: parsed) => {
            testing.equal(command_line.positional_count(parsed), 2)
            when command_line.positional(parsed, 0) is {
                Option.some(value: text) => { testing.equal(text, "first") }
                Option.none => { testing.fail("missing positional 0") }
            }
            when command_line.positional(parsed, 1) is {
                Option.some(value: text) => { testing.equal(text, "second") }
                Option.none => { testing.fail("missing positional 1") }
            }
            testing.is_none(command_line.positional(parsed, 2))
            testing.is_none(command_line.positional(parsed, -1))
            testing.equal(command_line.positional_or(parsed, 0, "fallback"), "first")
            testing.equal(command_line.positional_or(parsed, 5, "fallback"), "fallback")
            when command_line.option(parsed, "output") is {
                Option.some(value: option) => {
                    testing.equal(option.name, "output")
                    testing.equal(option.value, "b.txt")
                    testing.is_true(option.provided)
                }
                Option.none => { testing.fail("missing parsed option") }
            }
            when command_line.option(parsed, "count") is {
                Option.some(value: option) => {
                    testing.equal(option.value, "1")
                    testing.is_false(option.provided)
                }
                Option.none => { testing.fail("missing default option") }
            }
            testing.is_none(command_line.option(parsed, "absent"))
            when command_line.require_value(parsed, "output") is {
                Result.ok(value: value) => { testing.equal(value, "b.txt") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let default_only = command_line.require_value(parsed, "count")
            testing.is_true(errors.is_kind(default_only, ErrorKind.invalid_input))
            let missing = command_line.require_value(parsed, "absent")
            testing.is_true(errors.is_kind(missing, ErrorKind.invalid_input))
            testing.equal(command_line.integer(parsed, "count", 0), 1)
            testing.equal(command_line.integer(parsed, "absent", 42), 42)
            when command_line.integer_result(parsed, "count") is {
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: number) => { testing.equal(number, 1) }
                        Option.none => { testing.fail("missing integer result") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when command_line.integer_result(parsed, "absent") is {
                Result.ok(value: maybe) => { testing.is_none(maybe) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let names = command_line.spec_names(specs)
            testing.equal(names.length(), 3)
            testing.equal(names[0], "verbose")
            let provided = command_line.all_provided(parsed)
            testing.equal(provided.length(), 3)
            let pairs = command_line.option_pairs(parsed)
            testing.equal(pairs.length(), 4)
            let (first_name, first_value) = pairs[0]
            testing.equal(first_name, "verbose")
            testing.equal(first_value, "true")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let non_integer = command_line.parse(["-c", "not-a-number"], specs)
    when non_integer is {
        Result.ok(value: parsed) => {
            let result = command_line.integer_result(parsed, "count")
            testing.is_true(errors.is_kind(result, ErrorKind.invalid_input))
            testing.equal(command_line.integer(parsed, "count", 9), 9)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let required_specs = [command_line.spec("value", "v", takes_value: true)]
    let provided_parse = command_line.parse(["-v", "given"], required_specs)
    when provided_parse is {
        Result.ok(value: parsed) => {
            when command_line.require_value(parsed, "value") is {
                Result.ok(value: value) => { testing.equal(value, "given") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let omitted_parse = command_line.parse([], required_specs)
    when omitted_parse is {
        Result.ok(value: parsed) => {
            let required = command_line.require_value(parsed, "value")
            testing.is_true(errors.is_kind(required, ErrorKind.invalid_input))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_logging() {
    testing.is_true(logging.enabled(logging.new_logger(0, LogLevel.info), LogLevel.warning))
    let debug_result = logging.level_parse("DEBUG")
    when debug_result is {
        Result.ok(value: level) => { testing.equal(logging.level_name(level), "DEBUG") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let warning_result = logging.level_parse("Warning")
    when warning_result is {
        Result.ok(value: level) => { testing.equal(logging.level_name(level), "WARN") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_level = logging.level_parse("verbose")
    testing.is_true(errors.is_kind(bad_level, ErrorKind.invalid_input))

    let base = logging.new_logger(0, LogLevel.info, prefix: "app", timestamps: false)
    let filtered = logging.with_level(base, LogLevel.warning)
    testing.is_false(logging.is_debug_enabled(filtered))
    testing.is_false(logging.is_info_enabled(filtered))
    testing.is_true(logging.is_warning_enabled(filtered))
    testing.is_true(logging.is_error_enabled(filtered))
    let prefixed = logging.with_prefix(filtered, "svc")
    testing.equal(prefixed.prefix, "svc")
    testing.is_true(logging.is_warning_enabled(prefixed))
    let timestamped = logging.with_timestamps(prefixed, true)
    testing.is_true(timestamped.timestamps)
    testing.equal(timestamped.prefix, "svc")
    let rewired = logging.with_writer(timestamped, 123)
    testing.equal(rewired.writer, 123)
    testing.is_true(rewired.timestamps)

    let fields = [
        logging.field("user", "a b"),
        logging.field_integer("n", 7),
        logging.field_boolean("ok", true),
        logging.field_boolean("off", false),
    ]
    let formatted = logging.format_message(base, LogLevel.info, "started", fields)
    when formatted is {
        Result.ok(value: line) => {
            testing.equal(line, "[INFO] app started user=\"a b\" n=7 ok=true off=false\n")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    let temp_file = filesystem.temporary_file()
    when temp_file is {
        Result.ok(value: path) => {
            when filesystem.open(path, write: true, truncate: true) is {
                Result.ok(value: file) => {
                    let logger = logging.with_level(
                        logging.with_prefix(
                            logging.with_writer(
                                logging.with_timestamps(bad_logger_placeholder(), false),
                                file.handle),
                            "worker"),
                        LogLevel.warning)
                    let debug_write = logging.debug(logger, "hidden", [])
                    when debug_write is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let info_write = logging.info(logger, "also hidden", [])
                    when info_write is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when logging.warning(logger, "visible", [logging.field("k", "v")]) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    filesystem.file_close(file)
                    expect_ok_text(filesystem.read_text(path), "[WARN] worker visible k=v\n")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.remove_file(path)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function bad_logger_placeholder() -> Logger {
    return logging.new_logger(0, LogLevel.info)
}
