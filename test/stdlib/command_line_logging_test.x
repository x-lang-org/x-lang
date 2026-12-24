import command_line
import errors
import filesystem
import logging
import strings
import testing

function main() {
    let specs = [
        command_line.spec("verbose", "v", help: "be verbose"),
        command_line.spec("output", "o", takes_value: true, repeatable: true),
        command_line.spec("count", "c", takes_value: true, default_value: "1"),
    ]
    let parsed_result = command_line.parse(["--verbose", "-o", "a.txt", "--output=b.txt", "in1", "--", "-literal", "in2"], specs)
    when parsed_result is {
        Result.ok(value: parsed) => {
            testing.is_true(command_line.has(parsed, "verbose"))
            testing.equal(command_line.count(parsed, "output"), 2)
            let values = command_line.values(parsed, "output")
            testing.equal(values.length(), 2)
            testing.equal(values[0], "a.txt")
            testing.equal(values[1], "b.txt")
            testing.equal(command_line.value_or(parsed, "count", "x"), "1")
            testing.is_false(command_line.has(parsed, "count"))
            testing.equal(parsed.positionals.length(), 3)
            testing.equal(parsed.positionals[0], "in1")
            testing.equal(parsed.positionals[1], "-literal")
            testing.equal(parsed.positionals[2], "in2")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let short_eq = command_line.parse(["-o=file", "-c", "3"], specs)
    when short_eq is {
        Result.ok(value: parsed) => {
            testing.equal(command_line.value_or(parsed, "output", ""), "file")
            testing.equal(command_line.value_or(parsed, "count", ""), "3")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let duplicate = command_line.parse(["-o", "a", "-o", "b"], [command_line.spec("output", "o", takes_value: true)])
    testing.is_true(errors.is_kind(duplicate, ErrorKind.invalid_input))
    let unknown = command_line.parse(["--nope"], specs)
    testing.is_true(errors.is_kind(unknown, ErrorKind.invalid_input))
    let missing_value = command_line.parse(["-o"], specs)
    testing.is_true(errors.is_kind(missing_value, ErrorKind.invalid_input))
    let flag_value = command_line.parse(["--verbose=1"], specs)
    testing.is_true(errors.is_kind(flag_value, ErrorKind.invalid_input))
    let duplicate_spec = command_line.parse([], [command_line.spec("a"), command_line.spec("a")])
    testing.is_true(errors.is_kind(duplicate_spec, ErrorKind.invalid_input))
    let invalid_name = command_line.parse([], [command_line.spec("")])
    testing.is_true(errors.is_kind(invalid_name, ErrorKind.invalid_input))
    let usage = command_line.usage("tool", specs)
    testing.is_true(strings.contains(usage, "--verbose"))
    testing.is_true(strings.contains(usage, "--output <value>"))
    testing.is_true(strings.contains(usage, "be verbose"))

    // Logging to an explicit writer handle.
    let temp_file = filesystem.temporary_file()
    let mutable path = ""
    when temp_file is {
        Result.ok(value: created) => { path = created }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let opened = filesystem.open(path, write: true, truncate: true)
    when opened is {
        Result.ok(value: file) => {
            let logger = logging.new_logger(file.handle, LogLevel.info, prefix: "app", timestamps: false)
            testing.is_true(logging.enabled(logger, LogLevel.warning))
            testing.is_false(logging.enabled(logger, LogLevel.debug))
            let fields = [LogField(name: "user", value: "a b"), LogField(name: "n", value: "7")]
            when logging.info(logger, "started", fields) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when logging.debug(logger, "hidden", []) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when logging.warning(logger, "careful") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let bad_fields = [LogField(name: "bad name", value: "x")]
            let bad_log = logging.error(logger, "bad", bad_fields)
            testing.is_true(errors.is_kind(bad_log, ErrorKind.invalid_input))
            when filesystem.file_flush(file) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when filesystem.file_close(file) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let content = filesystem.read_text(path)
            when content is {
                Result.ok(value: text) => {
                    testing.equal(text, "[INFO] app started user=\"a b\" n=7\n[WARN] app careful\n")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    filesystem.remove_file(path)
    let timestamped = logging.new_logger(0, LogLevel.info, timestamps: true)
    let formatted = logging.format_message(timestamped, LogLevel.info, "message", [])
    when formatted is {
        Result.ok(value: line) => {
            testing.is_true(line.length() > 25)
            testing.is_true(strings.contains(line, "[INFO] message"))
            testing.is_true(strings.ends_with(line, "\n"))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("command_line_logging ok")
}
