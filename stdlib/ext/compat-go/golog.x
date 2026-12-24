// X standard library compatibility layer: Go log (module golog)
//
// A complete Go log implementation over X io handles:
//   * GoLogLogger holds the writer handle, prefix and flag bits; New creates
//     a logger, Flags/SetFlags, Prefix/SetPrefix, Writer/SetOutput,
//     Output(calldepth, s), Print/Printf/Println, Fatal/Fatalf/Fatalln
//     (print then exit with status 1), Panic/Panicf/Panicln (print then
//     throw the formatted message).
//   * The package-level functions operate on GOLOG_DEFAULT (created with the
//     package defaults: stderr, empty prefix, LstdFlags = Ldate|Ltime).
//   * Header formatting implements Ldate, Ltime, Lmicroseconds, LUTC,
//     Lmsgprefix and the file-flag bits are preserved in Flags (the X runtime
//     has no caller file/line metadata, so Llongfile/Lshortfile add no bogus
//     filename).  Printf supports %v, %s, %d, %f, %q and %%.
//   * Print concatenates operands and inserts a space between two non-string
//     operands (fmt.Sprint behavior); Println separates all operands with
//     spaces; Output always terminates the message with a newline.

module golog

import errors
import format
import io

constant GOLOG_LDATE = 1
constant GOLOG_LTIME = 2
constant GOLOG_LMICROSECONDS = 4
constant GOLOG_LLONGFILE = 8
constant GOLOG_LSHORTFILE = 16
constant GOLOG_LUTC = 32
constant GOLOG_LMSGPREFIX = 64
constant GOLOG_LSTDFLAGS = 3

record GoLogLogger {
    handle: integer,
    prefix: string,
    flags: integer,
}

constant GOLOG_DEFAULT = GoLogLogger(handle: 3, prefix: "", flags: 3)

// ---- logger accessors ----

function golog_new(handle: integer, prefix: string, flags: integer) -> GoLogLogger {
    return GoLogLogger(handle: handle, prefix: prefix, flags: flags)
}

function golog_logger_flags(logger: GoLogLogger) -> integer {
    return logger.flags
}

function golog_logger_set_flags(mutable logger: GoLogLogger, flags: integer) {
    logger.flags = flags
}

function golog_logger_prefix(logger: GoLogLogger) -> string {
    return logger.prefix
}

function golog_logger_set_prefix(mutable logger: GoLogLogger, prefix: string) {
    logger.prefix = prefix
}

function golog_logger_writer(logger: GoLogLogger) -> integer {
    return logger.handle
}

function golog_logger_set_output(mutable logger: GoLogLogger, handle: integer) {
    logger.handle = handle
}

// ---- formatting ----

function golog_any_string(value: any) -> string {
    return "{value}"
}

function golog_quote(text: string) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code == 34 then {
            out.append_string("\\\"")
        } else if code == 92 then {
            out.append_string("\\\\")
        } else if code == 10 then {
            out.append_string("\\n")
        } else if code == 13 then {
            out.append_string("\\r")
        } else if code == 9 then {
            out.append_string("\\t")
        } else {
            out.append_char(text[i])
        }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

function golog_format_message(format_text: string, args: [any]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let mutable arg_index = 0
    while i < format_text.length() {
        let ch = format_text[i]
        if (ch as integer) == 37 and i + 1 < format_text.length() then {
            let spec = format_text[i + 1]
            let code = spec as integer
            if code == 37 then {
                out.append_char('%')
                i += 2
            } else if code == 118 or code == 115 or code == 100 or code == 102 or code == 113 then {
                if arg_index < args.length() then {
                    let text = golog_any_string(args[arg_index])
                    if code == 113 then {
                        out.append_string(golog_quote(text))
                    } else {
                        out.append_string(text)
                    }
                    arg_index += 1
                } else {
                    out.append_string("%!")
                    out.append_char(spec)
                }
                i += 2
            } else {
                out.append_char(ch)
                i += 1
            }
        } else {
            out.append_char(ch)
            i += 1
        }
    }
    return out.to_string()
}

function golog_sprint(args: [any]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        let current = args[i]
        if i > 0 then {
            let previous = args[i - 1]
            if not (previous is string) and not (current is string) then {
                out.append_char(' ')
            }
        }
        out.append_string(golog_any_string(current))
        i += 1
    }
    return out.to_string()
}

function golog_sprintln(args: [any]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        if i > 0 then {
            out.append_char(' ')
        }
        out.append_string(golog_any_string(args[i]))
        i += 1
    }
    return out.to_string()
}

function golog_padded(value: integer, width: integer) -> string {
    return format.padded_integer(value, width, "0")
}

function golog_header(logger: GoLogLogger) -> string {
    let flags = logger.flags
    let need_date = (flags & GOLOG_LDATE) != 0
    let need_time = (flags & GOLOG_LTIME) != 0 or (flags & GOLOG_LMICROSECONDS) != 0
    if not need_date and not need_time then {
        return ""
    }
    let wall = _runtime_time_wall_ns()
    let seconds = wall / 1000000000
    let nanos = wall % 1000000000
    let mutable year = 1970
    let mutable month = 1
    let mutable day = 1
    let mutable hour = 0
    let mutable minute = 0
    let mutable second = 0
    if (flags & GOLOG_LUTC) != 0 then {
        let (y, mo, d, h, mi, s, ignored) = _runtime_time_utc_parts(seconds)
        year = y
        month = mo
        day = d
        hour = h
        minute = mi
        second = s
    } else {
        let (y, mo, d, h, mi, s, offset) = _runtime_time_local_parts(seconds)
        year = y
        month = mo
        day = d
        hour = h
        minute = mi
        second = s
    }
    let mutable out = new_string_builder()
    if need_date then {
        out.append_string(golog_padded(year, 4))
        out.append_char('/')
        out.append_string(golog_padded(month, 2))
        out.append_char('/')
        out.append_string(golog_padded(day, 2))
        out.append_char(' ')
    }
    if need_time then {
        out.append_string(golog_padded(hour, 2))
        out.append_char(':')
        out.append_string(golog_padded(minute, 2))
        out.append_char(':')
        out.append_string(golog_padded(second, 2))
        if (flags & GOLOG_LMICROSECONDS) != 0 then {
            out.append_char('.')
            out.append_string(golog_padded(nanos / 1000, 6))
        }
        out.append_char(' ')
    }
    return out.to_string()
}

function golog_format_line(logger: GoLogLogger, message: string) -> string {
    let mutable out = new_string_builder()
    let prefix_after = (logger.flags & GOLOG_LMSGPREFIX) != 0
    if not prefix_after and logger.prefix.length() > 0 then {
        out.append_string(logger.prefix)
    }
    out.append_string(golog_header(logger))
    if prefix_after and logger.prefix.length() > 0 then {
        out.append_string(logger.prefix)
    }
    out.append_string(message)
    if message.length() == 0 or (message[message.length() - 1] as integer) != 10 then {
        out.append_char('\n')
    }
    return out.to_string()
}

// ---- output ----

function golog_logger_output(logger: GoLogLogger, calldepth: integer, message: string) -> Result<unit, Error> {
    let line = golog_format_line(logger, message)
    return io.write_all(logger.handle, golog_bytes_from_text(line))
}

function golog_bytes_from_text(text: string) -> Bytes {
    return _runtime_bytes_from_string(text)
}

function golog_logger_print(logger: GoLogLogger, args: [any]) {
    let result = golog_logger_output(logger, 2, golog_sprint(args))
    when result is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => {}
    }
}

function golog_logger_printf(logger: GoLogLogger, format_text: string, args: [any]) {
    let result = golog_logger_output(logger, 2, golog_format_message(format_text, args))
    when result is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => {}
    }
}

function golog_logger_println(logger: GoLogLogger, args: [any]) {
    let result = golog_logger_output(logger, 2, golog_sprintln(args))
    when result is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => {}
    }
}

function golog_logger_fatal(logger: GoLogLogger, args: [any]) {
    let message = golog_sprint(args)
    let result = golog_logger_output(logger, 2, message)
    _runtime_os_exit(1)
}

function golog_logger_fatalf(logger: GoLogLogger, format_text: string, args: [any]) {
    let message = golog_format_message(format_text, args)
    let result = golog_logger_output(logger, 2, message)
    _runtime_os_exit(1)
}

function golog_logger_fatalln(logger: GoLogLogger, args: [any]) {
    let message = golog_sprintln(args)
    let result = golog_logger_output(logger, 2, message)
    _runtime_os_exit(1)
}

function golog_logger_panic(logger: GoLogLogger, args: [any]) {
    let message = golog_sprint(args)
    let result = golog_logger_output(logger, 2, message)
    throw message
}

function golog_logger_panicf(logger: GoLogLogger, format_text: string, args: [any]) {
    let message = golog_format_message(format_text, args)
    let result = golog_logger_output(logger, 2, message)
    throw message
}

function golog_logger_panicln(logger: GoLogLogger, args: [any]) {
    let message = golog_sprintln(args)
    let result = golog_logger_output(logger, 2, message)
    throw message
}

// ---- package-level functions on the default logger ----

function golog_default() -> GoLogLogger {
    return GOLOG_DEFAULT
}

function golog_flags() -> integer {
    return GOLOG_DEFAULT.flags
}

function golog_set_flags(flags: integer) {
    golog_logger_set_flags(GOLOG_DEFAULT, flags)
}

function golog_prefix() -> string {
    return GOLOG_DEFAULT.prefix
}

function golog_set_prefix(prefix: string) {
    golog_logger_set_prefix(GOLOG_DEFAULT, prefix)
}

function golog_writer() -> integer {
    return GOLOG_DEFAULT.handle
}

function golog_set_output(handle: integer) {
    golog_logger_set_output(GOLOG_DEFAULT, handle)
}

function golog_output(calldepth: integer, message: string) -> Result<unit, Error> {
    return golog_logger_output(GOLOG_DEFAULT, calldepth, message)
}

function golog_print(args: [any]) {
    golog_logger_print(GOLOG_DEFAULT, args)
}

function golog_printf(format_text: string, args: [any]) {
    golog_logger_printf(GOLOG_DEFAULT, format_text, args)
}

function golog_println(args: [any]) {
    golog_logger_println(GOLOG_DEFAULT, args)
}

function golog_fatal(args: [any]) {
    golog_logger_fatal(GOLOG_DEFAULT, args)
}

function golog_fatalf(format_text: string, args: [any]) {
    golog_logger_fatalf(GOLOG_DEFAULT, format_text, args)
}

function golog_fatalln(args: [any]) {
    golog_logger_fatalln(GOLOG_DEFAULT, args)
}

function golog_panic(args: [any]) {
    golog_logger_panic(GOLOG_DEFAULT, args)
}

function golog_panicf(format_text: string, args: [any]) {
    golog_logger_panicf(GOLOG_DEFAULT, format_text, args)
}

function golog_panicln(args: [any]) {
    golog_logger_panicln(GOLOG_DEFAULT, args)
}
