// X standard library compatibility layer: Go testing/slogtest (module goslogtest)
//
// TestHandler and Run exercise real slog handlers against a temporary file and
// validate their emitted output:
//   * TestHandler(handler_kind) writes debug/info/warn/error records with
//     string and integer attributes through slog.new_text_handler or
//     slog.new_json_handler, reads the output back, and verifies each line
//     has the expected level, message and attributes (JSON lines are parsed
//     with the json module).
//   * Run(records, handler_kind) writes the supplied SlogRecord list to a
//     fresh handler, reads it back and checks every entry is represented.
// Results are Result<unit, Error>: ok on success, an invalid_data error
// describing the first mismatch otherwise.  The X slog module has no Handler
// interface value, so the handler under test is selected by kind ("text" or
// "json"); unknown kinds return an invalid_input error.

module goslogtest

import bytes
import errors
import filesystem
import json
import slog
import strings

function goslogtest_error(kind: ErrorKind, message: string) -> Error {
    return errors.new(kind: kind, message: message)
}

function goslogtest_lines(text: string) -> [string] {
    let parts = strings.split(text, "\n")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        if parts[i].length() > 0 then {
            out.push(parts[i])
        }
        i += 1
    }
    return out
}

function goslogtest_json_field_text(value: JsonValue, name: string) -> Option<string> {
    let found = json.object_get(value, name)
    when found is {
        Option.some(value: field) => {
            let text = json.as_string(field)
            when text is {
                Option.some(value: s) => { return Option.some(value: s) }
                Option.none => {}
            }
            let number = json.as_number(field)
            when number is {
                Option.some(value: n) => { return Option.some(value: json.number_text(n)) }
                Option.none => {}
            }
        }
        Option.none => {}
    }
    return Option.none
}

function goslogtest_validate_output(
    handler_kind: string,
    text: string,
    records: [SlogRecord],
    check_attrs: boolean) -> Result<unit, Error> {
    let lines = goslogtest_lines(text)
    if lines.length() != records.length() then {
        return Result.error(problem: goslogtest_error(
            kind: ErrorKind.invalid_data,
            message: "goslogtest: expected {records.length()} output lines, got {lines.length()}"))
    }
    if handler_kind != "json" and handler_kind != "text" then {
        return Result.error(problem: goslogtest_error(
            kind: ErrorKind.invalid_input,
            message: "goslogtest: unknown handler kind {handler_kind}"))
    }
    let mutable i = 0
    while i < lines.length() {
        let entry = records[i]
        let line = lines[i]
        let level_name = slog.level_name(entry.level)
        if handler_kind == "json" then {
            let parsed = json.parse(line)
            when parsed is {
                Result.error(problem: e) => {
                    return Result.error(problem: goslogtest_error(
                        kind: ErrorKind.invalid_data,
                        message: "goslogtest: invalid JSON line: {e.message}"))
                }
                Result.ok(value: value) => {
                    let msg = goslogtest_json_field_text(value, "msg")
                    when msg is {
                        Option.some(value: actual) => {
                            if actual != entry.message then {
                                return Result.error(problem: goslogtest_error(
                                    kind: ErrorKind.invalid_data,
                                    message: "goslogtest: line {i}: msg = {actual}, want {entry.message}"))
                            }
                        }
                        Option.none => {
                            return Result.error(problem: goslogtest_error(
                                kind: ErrorKind.invalid_data,
                                message: "goslogtest: line {i}: missing msg field"))
                        }
                    }
                    let lvl = goslogtest_json_field_text(value, "level")
                    when lvl is {
                        Option.some(value: actual) => {
                            if actual != level_name then {
                                return Result.error(problem: goslogtest_error(
                                    kind: ErrorKind.invalid_data,
                                    message: "goslogtest: line {i}: level = {actual}, want {level_name}"))
                            }
                        }
                        Option.none => {
                            return Result.error(problem: goslogtest_error(
                                kind: ErrorKind.invalid_data,
                                message: "goslogtest: line {i}: missing level field"))
                        }
                    }
                    if check_attrs then {
                        let key = goslogtest_json_field_text(value, "key")
                        let count = goslogtest_json_field_text(value, "count")
                        when key is {
                            Option.some(value: actual) => {
                                if actual != "value" then {
                                    return Result.error(problem: goslogtest_error(
                                        kind: ErrorKind.invalid_data,
                                        message: "goslogtest: line {i}: key = {actual}"))
                                }
                            }
                            Option.none => {
                                return Result.error(problem: goslogtest_error(
                                    kind: ErrorKind.invalid_data,
                                    message: "goslogtest: line {i}: missing key attr"))
                            }
                        }
                        when count is {
                            Option.some(value: actual) => {
                                if actual != "{i}" then {
                                    return Result.error(problem: goslogtest_error(
                                        kind: ErrorKind.invalid_data,
                                        message: "goslogtest: line {i}: count = {actual}"))
                                }
                            }
                            Option.none => {
                                return Result.error(problem: goslogtest_error(
                                    kind: ErrorKind.invalid_data,
                                    message: "goslogtest: line {i}: missing count attr"))
                            }
                        }
                    }
                }
            }
        } else {
            if not strings.contains(line, "level=" + level_name) then {
                return Result.error(problem: goslogtest_error(
                    kind: ErrorKind.invalid_data,
                    message: "goslogtest: line {i}: missing level={level_name}"))
            }
            if not strings.contains(line, "msg=" + entry.message) then {
                return Result.error(problem: goslogtest_error(
                    kind: ErrorKind.invalid_data,
                    message: "goslogtest: line {i}: missing msg={entry.message}"))
            }
            if check_attrs then {
                if not strings.contains(line, "key=value") then {
                    return Result.error(problem: goslogtest_error(
                        kind: ErrorKind.invalid_data,
                        message: "goslogtest: line {i}: missing key=value"))
                }
                if not strings.contains(line, "count={i}") then {
                    return Result.error(problem: goslogtest_error(
                        kind: ErrorKind.invalid_data,
                        message: "goslogtest: line {i}: missing count={i}"))
                }
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

function goslogtest_open_temp() -> Result<(string, File), Error> {
    let path_result = filesystem.temporary_file()
    when path_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: path) => {
            let opened = filesystem.open(path, read: true, write: true, create: true, truncate: true)
            when opened is {
                Result.ok(value: file) => { return Result.ok(value: (path, file)) }
                Result.error(problem: e) => {
                    let removed = filesystem.remove_file(path)
                    return Result.error(problem: e)
                }
            }
        }
    }
    return Result.error(problem: goslogtest_error(
        kind: ErrorKind.io_failure,
        message: "goslogtest: failed to create temporary file"))
}

function goslogtest_test_handler(handler_kind: string) -> Result<unit, Error> {
    if handler_kind != "text" and handler_kind != "json" then {
        return Result.error(problem: goslogtest_error(
            kind: ErrorKind.invalid_input,
            message: "goslogtest: unknown handler kind {handler_kind}"))
    }
    let opened = goslogtest_open_temp()
    let mutable path = ""
    let mutable file = File(handle: 0)
    when opened is {
        Result.ok(value: pair) => {
            let (temp_path, temp_file) = pair
            path = temp_path
            file = temp_file
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let text_handler = slog.new_text_handler(file.handle, SlogLevel.info)
    let json_handler = slog.new_json_handler(file.handle, SlogLevel.info)
    let mutable records: [SlogRecord] = []
    let mutable i = 0
    while i < 4 {
        let mutable level = SlogLevel.debug
        if i == 1 then {
            level = SlogLevel.info
        } else if i == 2 then {
            level = SlogLevel.warn
        } else if i == 3 then {
            level = SlogLevel.error
        }
        let mutable rec = slog.new_record(level, "message {i}")
        slog.record_add(rec, [slog.string("key", "value"), slog.int("count", i)])
        records.push(rec)
        let mutable handled: Result<unit, Error> = Result.ok(value: ())
        if handler_kind == "json" then {
            handled = slog.json_handler_handle(json_handler, rec)
        } else {
            handled = slog.text_handler_handle(text_handler, rec)
        }
        when handled is {
            Result.error(problem: e) => {
                let closed = filesystem.file_close(file)
                let removed = filesystem.remove_file(path)
                return Result.error(problem: e)
            }
            Result.ok(value: ok) => {}
        }
        i += 1
    }
    let seeked = filesystem.file_seek_start(file, 0)
    let read_back = filesystem.file_read_all_text(file)
    let closed = filesystem.file_close(file)
    let removed = filesystem.remove_file(path)
    when read_back is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: output) => {
            return goslogtest_validate_output(handler_kind, output, records, true)
        }
    }
    return Result.error(problem: goslogtest_error(
        kind: ErrorKind.io_failure,
        message: "goslogtest: failed to read handler output"))
}

function goslogtest_run(records: [SlogRecord], handler_kind: string) -> Result<unit, Error> {
    if handler_kind != "text" and handler_kind != "json" then {
        return Result.error(problem: goslogtest_error(
            kind: ErrorKind.invalid_input,
            message: "goslogtest: unknown handler kind {handler_kind}"))
    }
    let opened = goslogtest_open_temp()
    let mutable path = ""
    let mutable file = File(handle: 0)
    when opened is {
        Result.ok(value: pair) => {
            let (temp_path, temp_file) = pair
            path = temp_path
            file = temp_file
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let text_handler = slog.new_text_handler(file.handle, SlogLevel.debug)
    let json_handler = slog.new_json_handler(file.handle, SlogLevel.debug)
    let mutable i = 0
    while i < records.length() {
        let mutable handled: Result<unit, Error> = Result.ok(value: ())
        if handler_kind == "json" then {
            handled = slog.json_handler_handle(json_handler, records[i])
        } else {
            handled = slog.text_handler_handle(text_handler, records[i])
        }
        when handled is {
            Result.error(problem: e) => {
                let closed = filesystem.file_close(file)
                let removed = filesystem.remove_file(path)
                return Result.error(problem: e)
            }
            Result.ok(value: ok) => {}
        }
        i += 1
    }
    let seeked = filesystem.file_seek_start(file, 0)
    let read_back = filesystem.file_read_all_text(file)
    let closed = filesystem.file_close(file)
    let removed = filesystem.remove_file(path)
    when read_back is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: output) => {
            return goslogtest_validate_output(handler_kind, output, records, false)
        }
    }
    return Result.error(problem: goslogtest_error(
        kind: ErrorKind.io_failure,
        message: "goslogtest: failed to read handler output"))
}
