// X standard library: lightweight structured logging (module logging)
//
// A Logger is an explicit value holding a writer handle, minimum level,
// optional prefix and optional UTC timestamp.  There is no hidden global
// logger; callers create loggers with logging.new_logger and handle the
// Result returned by every write.  Field values use logfmt-style quoting when
// they contain spaces, quotes, equals signs or control characters.

module logging

import errors
import io
import time

choice LogLevel {
    debug,
    info,
    warning,
    error,
}

record LogField {
    name: string,
    value: string,
}

record Logger {
    writer: integer,
    level: LogLevel,
    prefix: string,
    timestamps: boolean,
}

function logging_level_code(level: LogLevel) -> integer {
    when level is {
        LogLevel.debug => { return 0 }
        LogLevel.info => { return 1 }
        LogLevel.warning => { return 2 }
        LogLevel.error => { return 3 }
    }
}

function logging_level_name(level: LogLevel) -> string {
    when level is {
        LogLevel.debug => { return "DEBUG" }
        LogLevel.info => { return "INFO" }
        LogLevel.warning => { return "WARN" }
        LogLevel.error => { return "ERROR" }
    }
}

function logging_new_logger(writer: integer, level: LogLevel = LogLevel.info, prefix: string = "", timestamps: boolean = false) -> Logger {
    return Logger(writer: writer, level: level, prefix: prefix, timestamps: timestamps)
}

function logging_stderr_logger(level: LogLevel = LogLevel.info, prefix: string = "", timestamps: boolean = false) -> Logger {
    return Logger(writer: io.stderr(), level: level, prefix: prefix, timestamps: timestamps)
}

function logging_enabled(logger: Logger, level: LogLevel) -> boolean {
    return logging_level_code(level) >= logging_level_code(logger.level)
}

function logging_valid_field_name(name: string) -> boolean {
    if name.length() == 0 then {
        return false
    }
    let mutable index = 0
    while index < name.length() {
        let code = name[index] as integer
        let ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95 or code == 45 or code == 46
        if not ok then {
            return false
        }
        index += 1
    }
    return true
}

function logging_needs_quotes(text: string) -> boolean {
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        if code <= 32 or code == 34 or code == 61 or code == 92 or code >= 127 then {
            return true
        }
        index += 1
    }
    return false
}

function logging_escape_value(text: string) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        let code = ch as integer
        if ch == '"' then {
            out.append("\\\"")
        } else if ch == '\\' then {
            out.append("\\\\")
        } else if ch == '\n' then {
            out.append("\\n")
        } else if ch == '\r' then {
            out.append("\\r")
        } else if ch == '\t' then {
            out.append("\\t")
        } else if code < 32 or code == 127 then {
            out.append("\\u00")
            let high = (code / 16) & 15
            let low = code & 15
            let digits = "0123456789abcdef"
            out.append_char(digits[high])
            out.append_char(digits[low])
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    out.append_char('"')
    return out.to_string()
}

function logging_format_message(logger: Logger, level: LogLevel, message: string, fields: [LogField]) -> Result<string, Error> {
    let mutable out = new_string_builder()
    if logger.timestamps then {
        out.append(time.to_iso8601(time.now_utc()))
        out.append(" ")
    }
    out.append("[")
    out.append(logging_level_name(level))
    out.append("]")
    if logger.prefix.length() > 0 then {
        out.append(" ")
        out.append(logger.prefix)
    }
    if message.length() > 0 then {
        out.append(" ")
        out.append(message)
    }
    let mutable index = 0
    while index < fields.length() {
        let field = fields[index]
        if not logging_valid_field_name(field.name) then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "logging: invalid field name"))
        }
        out.append(" ")
        out.append(field.name)
        out.append("=")
        if logging_needs_quotes(field.value) then {
            out.append(logging_escape_value(field.value))
        } else {
            out.append(field.value)
        }
        index += 1
    }
    out.append_char('\n')
    return Result.ok(value: out.to_string())
}

function logging_log(logger: Logger, level: LogLevel, message: string, fields: [LogField] = []) -> Result<unit, Error> {
    if not logging_enabled(logger, level) then {
        return Result.ok(value: ())
    }
    let formatted = logging_format_message(logger, level, message, fields)
    when formatted is {
        Result.ok(value: line) => {
            return io.write_text(logger.writer, line)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function logging_debug(logger: Logger, message: string, fields: [LogField] = []) -> Result<unit, Error> {
    return logging_log(logger, LogLevel.debug, message, fields)
}

function logging_info(logger: Logger, message: string, fields: [LogField] = []) -> Result<unit, Error> {
    return logging_log(logger, LogLevel.info, message, fields)
}

function logging_warning(logger: Logger, message: string, fields: [LogField] = []) -> Result<unit, Error> {
    return logging_log(logger, LogLevel.warning, message, fields)
}

function logging_error(logger: Logger, message: string, fields: [LogField] = []) -> Result<unit, Error> {
    return logging_log(logger, LogLevel.error, message, fields)
}

function logging_with_level(logger: Logger, level: LogLevel) -> Logger {
    return Logger(
        writer: logger.writer,
        level: level,
        prefix: logger.prefix,
        timestamps: logger.timestamps)
}

function logging_with_prefix(logger: Logger, prefix: string) -> Logger {
    return Logger(
        writer: logger.writer,
        level: logger.level,
        prefix: prefix,
        timestamps: logger.timestamps)
}

function logging_with_timestamps(logger: Logger, timestamps: boolean) -> Logger {
    return Logger(
        writer: logger.writer,
        level: logger.level,
        prefix: logger.prefix,
        timestamps: timestamps)
}

function logging_with_writer(logger: Logger, writer: integer) -> Logger {
    return Logger(
        writer: writer,
        level: logger.level,
        prefix: logger.prefix,
        timestamps: logger.timestamps)
}

function logging_field(name: string, value: string) -> LogField {
    return LogField(name: name, value: value)
}

function logging_field_integer(name: string, value: integer) -> LogField {
    return LogField(name: name, value: string(value))
}

function logging_field_boolean(name: string, value: boolean) -> LogField {
    if value then {
        return LogField(name: name, value: "true")
    }
    return LogField(name: name, value: "false")
}

function logging_field_float(name: string, value: float) -> LogField {
    return LogField(name: name, value: string(value))
}

function logging_level_from_code(code: integer) -> Result<LogLevel, Error> {
    if code == 0 then { return Result.ok(value: LogLevel.debug) }
    if code == 1 then { return Result.ok(value: LogLevel.info) }
    if code == 2 then { return Result.ok(value: LogLevel.warning) }
    if code == 3 then { return Result.ok(value: LogLevel.error) }
    return Result.error(problem: errors.new(
        kind: ErrorKind.out_of_range,
        message: "logging.level_from_code: level code is out of range"))
}

function logging_level_from_name(text: string) -> Result<LogLevel, Error> {
    return logging_level_parse(text)
}

function logging_lowercase(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        if code >= 65 and code <= 90 then {
            out.append_char((code + 32) as character)
        } else {
            out.append_char(text[index])
        }
        index += 1
    }
    return out.to_string()
}

function logging_level_parse(text: string) -> Result<LogLevel, Error> {
    let lowered = logging_lowercase(text)
    if lowered == "debug" then {
        return Result.ok(value: LogLevel.debug)
    }
    if lowered == "info" then {
        return Result.ok(value: LogLevel.info)
    }
    if lowered == "warn" or lowered == "warning" then {
        return Result.ok(value: LogLevel.warning)
    }
    if lowered == "error" then {
        return Result.ok(value: LogLevel.error)
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_input,
        message: "logging.parse_level: unknown level"))
}

function logging_is_debug_enabled(logger: Logger) -> boolean {
    return logging_enabled(logger, LogLevel.debug)
}

function logging_is_info_enabled(logger: Logger) -> boolean {
    return logging_enabled(logger, LogLevel.info)
}

function logging_is_warning_enabled(logger: Logger) -> boolean {
    return logging_enabled(logger, LogLevel.warning)
}

function logging_is_error_enabled(logger: Logger) -> boolean {
    return logging_enabled(logger, LogLevel.error)
}

