import bytes
import errors
import filesystem
import io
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

function main() {
    // OS environment and platform information.
    let platform = os.platform()
    testing.is_true(platform.name == "windows" or platform.name == "linux" or platform.name == "macos")
    testing.is_true(platform.pointer_bits == 32 or platform.pointer_bits == 64)
    testing.is_true(os.program_name().length() > 0)
    testing.is_true(os.process_id() >= 0)
    let env_name = "X_STDLIB_PLATFORM_TEST_VALUE"
    let removed = os.remove_environment(env_name)
    when removed is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when os.environment(env_name) is {
        Option.some(value: ignored) => { testing.fail("environment variable should be absent") }
        Option.none => { }
    }
    when os.set_environment(env_name, "hello") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when os.environment(env_name) is {
        Option.some(value: got) => { testing.equal(got, "hello") }
        Option.none => { testing.fail("environment variable missing") }
    }
    let bad_env = os.set_environment("", "x")
    testing.is_true(errors.is_kind(bad_env, ErrorKind.invalid_input))
    when os.remove_environment(env_name) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when os.current_directory() is {
        Result.ok(value: directory) => { testing.is_true(directory.length() > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when os.temporary_directory() is {
        Result.ok(value: directory) => { testing.is_true(directory.length() > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when os.executable_path() is {
        Result.ok(value: executable) => { testing.is_true(executable.length() > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Path rules for both Windows and POSIX styles.
    testing.equal(path.join_style(["a", "b"], false), "a/b")
    testing.equal(path.join_style(["a", "b"], true), "a\\b")
    testing.equal(path.base_name_style("C:\\dir\\file.txt", true), "file.txt")
    testing.equal(path.base_name_style("/a/b.txt", false), "b.txt")
    testing.equal(path.extension_style("file.tar.gz", false), ".gz")
    testing.equal(path.file_stem_style("file.tar.gz", false), "file.tar")
    testing.equal(path.clean_style("a/./b/../c", false), "a/c")
    testing.equal(path.clean_style("C:\\a\\..\\b", true), "C:\\b")
    testing.equal(path.directory_name_style("a/b/c", false), "a/b")
    testing.equal(path.directory_name_style("C:\\a\\b", true), "C:\\a")
    testing.is_true(path.is_absolute_style("/x", false))
    testing.is_false(path.is_absolute_style("x/y", false))
    testing.is_true(path.is_absolute_style("C:\\x", true))
    testing.is_false(path.is_absolute_style("C:x", true))
    let posix_list = path.split_list_style("a:b:c", false)
    testing.equal(posix_list.length(), 3)
    testing.equal(posix_list[1], "b")
    let win_list = path.split_list_style("a;b", true)
    testing.equal(win_list.length(), 2)
    testing.equal(path.join_list_style(["a", "b"], false), "a:b")
    testing.equal(path.join_list_style(["a", "b"], true), "a;b")
    testing.is_true(path.separator().length() == 1)
    testing.is_true(path.list_separator().length() == 1)

    // Time: durations, calendar values and ISO 8601.
    let duration = time.seconds(2)
    testing.equal(duration.nanoseconds, 2000000000)
    testing.close_enough(time.duration_seconds(duration), 2.0, 1.0e-9)
    let sum = time.duration_add(time.milliseconds(500), time.seconds(1))
    testing.equal(sum.nanoseconds, 1500000000)
    let difference = time.duration_sub(time.seconds(3), time.seconds(1))
    testing.equal(difference.nanoseconds, 2000000000)
    testing.equal(time.duration_compare(time.seconds(1), time.seconds(2)), -1)
    testing.is_true(time.duration_is_negative(time.duration_negate(time.seconds(1))))
    testing.is_true(time.is_leap_year(2024))
    testing.is_false(time.is_leap_year(1900))
    testing.equal(time.days_in_month(2024, 2), 29)
    testing.equal(time.days_in_month(2023, 2), 28)
    testing.is_true(time.valid_date(2024, 2, 29))
    testing.is_false(time.valid_date(2023, 2, 29))
    testing.is_false(time.valid_time(24, 0, 0, 0))
    let epoch = time.from_unix_seconds(1704067200)
    when epoch is {
        Result.ok(value: dt) => {
            testing.equal(dt.year, 2024)
            testing.equal(dt.month, 1)
            testing.equal(dt.day, 1)
            testing.equal(time.to_iso8601(dt), "2024-01-01T00:00:00Z")
            when time.to_unix_seconds(dt) is {
                Result.ok(value: seconds) => { testing.equal(seconds, 1704067200) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let parsed_time = time.parse_iso8601("2024-01-02T03:04:05.123456789+02:00")
    when parsed_time is {
        Result.ok(value: dt) => {
            testing.equal(dt.year, 2024)
            testing.equal(dt.hour, 3)
            testing.equal(dt.offset_seconds, 7200)
            testing.equal(dt.nanosecond, 123456789)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(time.parse_iso8601("not-a-time"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_iso8601("2023-02-29T00:00:00Z"), ErrorKind.out_of_range))
    let start = time.monotonic()
    time.sleep(time.milliseconds(1))
    testing.is_true(time.since(start).nanoseconds >= 0)
    testing.is_true(time.now_utc().year >= 2024)
    when time.now_local() is {
        Result.ok(value: local) => { testing.is_true(local.year >= 2024) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Filesystem and IO through temporary files and directories.
    let temp_file = filesystem.temporary_file()
    let mutable file_path = ""
    when temp_file is {
        Result.ok(value: created) => { file_path = created }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(filesystem.exists(file_path))
    when filesystem.write_text(file_path, "first line\nsecond line\r\n") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.append_text(file_path, "tail") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    expect_ok_text(filesystem.read_text(file_path), "first line\nsecond line\r\ntail")
    when filesystem.metadata(file_path) is {
        Result.ok(value: info) => {
            testing.is_true(info.is_file)
            testing.is_false(info.is_directory)
            testing.equal(info.size, 28)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let opened = filesystem.open(file_path, read: true)
    when opened is {
        Result.ok(value: file) => {
            let mutable reader = io.buffered_reader(file.handle, 16)
            let line1 = io.buffered_read_line(reader)
            when line1 is {
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: line) => { testing.equal(line, "first line") }
                        Option.none => { testing.fail("missing first line") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let line2 = io.buffered_read_line(reader)
            when line2 is {
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: line) => { testing.equal(line, "second line") }
                        Option.none => { testing.fail("missing second line") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let line3 = io.buffered_read_line(reader)
            when line3 is {
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: line) => { testing.equal(line, "tail") }
                        Option.none => { testing.fail("missing third line") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let line4 = io.buffered_read_line(reader)
            when line4 is {
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: ignored) => { testing.fail("unexpected extra line") }
                        Option.none => { }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when filesystem.file_close(file) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_true(filesystem.file_is_closed(file))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let missing_file = filesystem.open(file_path + ".missing", read: true)
    testing.is_true(errors.is_kind(missing_file, ErrorKind.not_found))
    let bad_mode = filesystem.open(file_path, read: false)
    testing.is_true(errors.is_kind(bad_mode, ErrorKind.invalid_input))

    // Buffered writer and copy.
    let out_path = file_path + ".copy"
    let opened_out = filesystem.open(out_path, write: true, truncate: true)
    when opened_out is {
        Result.ok(value: out_file) => {
            let mutable writer = io.buffered_writer(out_file.handle, 4)
            when io.buffered_write_text(writer, "buffered data") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when io.buffered_flush(writer) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when filesystem.file_close(out_file) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let copy_read = filesystem.open(out_path, read: true)
    when copy_read is {
        Result.ok(value: source_file) => {
            let copy_bytes = io.read_all(source_file.handle)
            when copy_bytes is {
                Result.ok(value: data) => {
                    let as_text = bytes.to_string(data)
                    when as_text is {
                        Result.ok(value: text) => { testing.equal(text, "buffered data") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(source_file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let invalid_utf8 = bytes.new()
    bytes.append(invalid_utf8, 255)
    when filesystem.write_bytes(file_path + ".bad", invalid_utf8) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_text = filesystem.read_text(file_path + ".bad")
    testing.is_true(errors.is_kind(bad_text, ErrorKind.invalid_data))
    filesystem.remove_file(file_path + ".bad")

    // Directories, listing, rename, copy and removal.
    let temp_dir_result = filesystem.temporary_directory()
    let mutable base_dir = ""
    when temp_dir_result is {
        Result.ok(value: directory) => { base_dir = directory }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let separator = path.separator()
    let nested = base_dir + separator + "nested"
    let leaf = nested + separator + "leaf.txt"
    when filesystem.create_directories(nested) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.write_text(leaf, "leaf") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.list_directory(base_dir) is {
        Result.ok(value: entries) => {
            testing.is_true(entries.length() >= 1)
            testing.equal(entries[0].name, "nested")
            testing.is_true(entries[0].is_directory)
            testing.is_false(entries[0].is_file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let renamed = nested + separator + "renamed.txt"
    when filesystem.rename(leaf, renamed) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_false(filesystem.exists(leaf))
    testing.is_true(filesystem.exists(renamed))
    let copied = base_dir + separator + "copied.txt"
    when filesystem.copy(renamed, copied) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    expect_ok_text(filesystem.read_text(copied), "leaf")
    let duplicate_dir = filesystem.create_directory(base_dir)
    testing.is_true(errors.is_kind(duplicate_dir, ErrorKind.already_exists))
    let missing_dir = filesystem.remove_directory(base_dir + separator + "absent")
    testing.is_true(errors.is_kind(missing_dir, ErrorKind.not_found))
    when filesystem.remove_file(copied) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.remove_file(renamed) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.remove_directory(nested) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.remove_directory(base_dir) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.remove_file(file_path) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.remove_file(out_path) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Process execution: explicit argument arrays, exit status and shell.
    let windows = os.platform().name == "windows"
    let mutable program = "sh"
    let mutable echo_args = ["-c", "echo hello"]
    let mutable exit_args = ["-c", "exit 3"]
    let mutable stdin_program = "sh"
    let mutable stdin_args = ["-c", "cat"]
    if windows then {
        program = "cmd.exe"
        echo_args = ["/c", "echo hello"]
        exit_args = ["/c", "exit 3"]
        stdin_program = "cmd.exe"
        stdin_args = ["/c", "more"]
    }
    let echo_result = process.run(program, echo_args)
    when echo_result is {
        Result.ok(value: out) => {
            when out.status is {
                ProcessStatus.exited(code: c) => { testing.equal(c, 0) }
                ProcessStatus.signaled(signal: s) => { testing.fail("unexpected signal") }
            }
            testing.equal(bytes.length(out.stderr), 0)
            let text_result = bytes.to_string(out.stdout)
            when text_result is {
                Result.ok(value: text) => { testing.is_true(strings.contains(text, "hello")) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let exit_result = process.run(program, exit_args)
    when exit_result is {
        Result.ok(value: out) => {
            when out.status is {
                ProcessStatus.exited(code: c) => { testing.equal(c, 3) }
                ProcessStatus.signaled(signal: s) => { testing.fail("unexpected signal") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let missing_program = process.run("x-no-such-program-for-test", [])
    testing.is_true(errors.is_kind(missing_program, ErrorKind.not_found))
    if not windows then {
        let stdin_result = process.run(stdin_program, stdin_args, bytes.from_string("piped input"))
        when stdin_result is {
            Result.ok(value: out) => {
                let text_result = bytes.to_string(out.stdout)
                when text_result is {
                    Result.ok(value: text) => { testing.is_true(strings.contains(text, "piped input")) }
                    Result.error(problem: e) => { testing.fail(e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
    } else {
        let stdin_result = process.run(program, echo_args, bytes.from_string("ignored stdin"))
        when stdin_result is {
            Result.ok(value: out) => {
                when out.status is {
                    ProcessStatus.exited(code: c) => { testing.equal(c, 0) }
                    ProcessStatus.signaled(signal: s) => { testing.fail("unexpected signal") }
                }
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
    }
    let shell_result = process.shell("exit 5")
    when shell_result is {
        Result.ok(value: code) => { testing.equal(code, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("platform ok")
}
