// X standard library: flag set helpers (module flagmore)
//
// Complements the flagx and command_line modules with the remaining Go flag
// package helpers: positional argument access, count of set flags and
// UnquoteUsage-style backquoted placeholder extraction.

module flagmore

import command_line
import errors
import flagx

record FlagmoreGlobalState {
    args: [string],
    nflag: integer,
}

constant FLAGMORE_GLOBAL = FlagmoreGlobalState(args: [], nflag: 0)

function flagmore_error_free() -> boolean {
    return true
}

function flagmore_args(parsed: ParsedCommandLine) -> [string] {
    return parsed.positionals
}

function flagmore_nflag(parsed: ParsedCommandLine) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < parsed.options.length() {
        if parsed.options[i].provided then {
            count = count + 1
        }
        i = i + 1
    }
    return count
}

function flagmore_store(mutable state: FlagmoreGlobalState, args: [string], nflag: integer) {
    state.args = args
    state.nflag = nflag
}

function flagmore_set_parsed(parsed: ParsedCommandLine) {
    let mutable copied: [string] = []
    let mutable i = 0
    while i < parsed.positionals.length() {
        copied.push(parsed.positionals[i])
        i = i + 1
    }
    flagmore_store(FLAGMORE_GLOBAL, copied, flagmore_nflag(parsed))
}

function flagmore_set_args(args: [string], nflag: integer) {
    let mutable copied: [string] = []
    let mutable i = 0
    while i < args.length() {
        copied.push(args[i])
        i = i + 1
    }
    flagmore_store(FLAGMORE_GLOBAL, copied, nflag)
}

function flagmore_global_args() -> [string] {
    return FLAGMORE_GLOBAL.args
}

function flagmore_global_nflag() -> integer {
    return FLAGMORE_GLOBAL.nflag
}

// Mirrors flag.UnquoteUsage: a backquoted word in the usage string names the
// placeholder; otherwise the placeholder is "value", except for boolean flags
// which have no placeholder. Returns (name, usage-with-backquotes-stripped).
function flagmore_unquote_usage_text(usage: string, is_bool: boolean) -> (string, string) {
    let mutable start = -1
    let mutable end = -1
    let mutable i = 0
    while i < usage.length() {
        if usage[i] == '`' then {
            if start < 0 then {
                start = i
            } else {
                end = i
                i = usage.length()
            }
        }
        i = i + 1
    }
    if start >= 0 and end > start then {
        let name = usage[from start + 1 until end]
        let stripped = usage[from 0 until start] + usage[from end + 1 until usage.length()]
        return (name, stripped)
    }
    if is_bool then {
        return ("", usage)
    }
    return ("value", usage)
}

function flagmore_unquote_usage(usage: string) -> (string, string) {
    return flagmore_unquote_usage_text(usage, false)
}

function flagmore_unquote_bool_usage(usage: string) -> (string, string) {
    return flagmore_unquote_usage_text(usage, true)
}

// ---- Go/GNU flag parsing with custom Value callbacks ----

record FlagmoreFlag {
    name: string,
    short_name: string,
    takes_value: boolean,
    default_value: string,
    usage: string,
    value: FlagValue,
}

function flagmore_flag(name: string, short_name: string, takes_value: boolean, default_value: string, usage: string, setter: function(string) -> Result<unit, Error>) -> FlagmoreFlag {
    return FlagmoreFlag(
        name: name,
        short_name: short_name,
        takes_value: takes_value,
        default_value: default_value,
        usage: usage,
        value: flagx.value(default_value, setter))
}

function flagmore_bool_flag(name: string, short_name: string, default_value: string, usage: string, setter: function(string) -> Result<unit, Error>) -> FlagmoreFlag {
    return flagmore_flag(name, short_name, false, default_value, usage, setter)
}

function flagmore_flag_value(flag: FlagmoreFlag) -> string {
    return flagx.value_string(flag.value)
}

function flagmore_bool_value(text: string) -> Result<boolean, Error> {
    if text == "1" or text == "t" or text == "T" or text == "true" or text == "TRUE" or text == "True" then {
        return Result.ok(value: true)
    }
    if text == "0" or text == "f" or text == "F" or text == "false" or text == "FALSE" or text == "False" then {
        return Result.ok(value: false)
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_input,
        message: "invalid boolean value: " + text))
}

function flagmore_find_long(flags: [FlagmoreFlag], name: string) -> integer {
    let mutable index = 0
    while index < flags.length() {
        if flags[index].name == name then {
            return index
        }
        index += 1
    }
    return -1
}

function flagmore_find_short(flags: [FlagmoreFlag], short: string) -> integer {
    let mutable index = 0
    while index < flags.length() {
        if flags[index].short_name.length() > 0 and flags[index].short_name == short then {
            return index
        }
        index += 1
    }
    return -1
}

function flagmore_validate_flags(flags: [FlagmoreFlag]) -> Result<unit, Error> {
    let mutable index = 0
    while index < flags.length() {
        let flag = flags[index]
        if flag.name.length() == 0 or flag.name[0] == '-' or flag.name[0] == '=' then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "flagmore.parse: invalid flag name"))
        }
        if flag.short_name.length() > 1 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "flagmore.parse: short flag name must be one character"))
        }
        if flag.short_name.length() == 1 then {
            let ch = flag.short_name[0]
            if ch == '-' or ch == '=' or ch == ' ' then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "flagmore.parse: invalid short flag name"))
            }
        }
        let mutable earlier = 0
        while earlier < index {
            if flags[earlier].name == flag.name then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "flagmore.parse: duplicate flag -" + flag.name))
            }
            if flag.short_name.length() == 1 and flags[earlier].short_name == flag.short_name then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "flagmore.parse: duplicate short flag -" + flag.short_name))
            }
            earlier += 1
        }
        index += 1
    }
    return Result.ok(value: ())
}

function flagmore_split_inline(body: string) -> (string, string, boolean) {
    let mutable index = 0
    while index < body.length() {
        if body[index] == '=' then {
            return (body[from 0 until index], body[from index + 1 until body.length()], true)
        }
        index += 1
    }
    return (body, "", false)
}

function flagmore_apply_flag(mutable options: [ParsedOption], flag: FlagmoreFlag, text: string) -> Result<unit, Error> {
    if not flag.takes_value then {
        let parsed_bool = flagmore_bool_value(text)
        when parsed_bool is {
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "invalid boolean value \"" + text + "\" for flag -" + flag.name))
            }
            Result.ok(value: ignored) => { }
        }
    }
    let mutable target = flag
    let result = flagx.value_set(target.value, text)
    when result is {
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(
                kind: e.kind,
                message: "invalid value \"" + text + "\" for flag -" + flag.name + ": " + e.message,
                code: e.code))
        }
        Result.ok(value: ignored) => { }
    }
    let option = ParsedOption(name: flag.name, value: text, provided: true)
    let existing = command_line.find_option_index(options, flag.name)
    if existing >= 0 then {
        options[existing] = option
    } else {
        options.push(option)
    }
    return Result.ok(value: ())
}

function flagmore_parse_named(arguments: [string], index: integer, mutable options: [ParsedOption], flags: [FlagmoreFlag], body: string, allow_long: boolean, allow_short: boolean) -> Result<integer, Error> {
    let (name, inline, has_inline) = flagmore_split_inline(body)
    if name.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "flagmore.parse: bad flag syntax: -" + body))
    }
    let mutable flag_index = -1
    if allow_short and name.length() == 1 then {
        flag_index = flagmore_find_short(flags, name)
    }
    if flag_index < 0 and allow_long then {
        flag_index = flagmore_find_long(flags, name)
    }
    if flag_index < 0 and allow_short then {
        flag_index = flagmore_find_long(flags, name)
    }
    if flag_index < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "flag provided but not defined: -" + name))
    }
    let flag = flags[flag_index]
    let mutable next_index = index
    if flag.takes_value then {
        if has_inline then {
            let applied = flagmore_apply_flag(options, flag, inline)
            when applied is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ignored) => { }
            }
        } else {
            if index + 1 >= arguments.length() then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "flag needs an argument: -" + name))
            }
            next_index = index + 1
            let applied = flagmore_apply_flag(options, flag, arguments[next_index])
            when applied is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ignored) => { }
            }
        }
    } else {
        if has_inline then {
            let applied = flagmore_apply_flag(options, flag, inline)
            when applied is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ignored) => { }
            }
        } else {
            let applied = flagmore_apply_flag(options, flag, "true")
            when applied is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ignored) => { }
            }
        }
    }
    return Result.ok(value: next_index)
}

function flagmore_parse_cluster(arguments: [string], index: integer, mutable options: [ParsedOption], flags: [FlagmoreFlag], body: string) -> Result<integer, Error> {
    let mutable scan = 0
    let mutable value_index = -1
    while scan < body.length() {
        let one = body[from scan until scan + 1]
        let short_index = flagmore_find_short(flags, one)
        if short_index < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "flag provided but not defined: -" + body))
        }
        if flags[short_index].takes_value then {
            value_index = scan
            scan = body.length()
        } else {
            scan += 1
        }
    }
    let mutable next_index = index
    let mutable position = 0
    while position < body.length() {
        let one = body[from position until position + 1]
        let short_index = flagmore_find_short(flags, one)
        let flag = flags[short_index]
        if position == value_index then {
            let mutable value_text = body[from position + 1 until body.length()]
            if value_text.length() == 0 then {
                if index + 1 >= arguments.length() then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_input,
                        message: "flag needs an argument: -" + one))
                }
                next_index = index + 1
                value_text = arguments[next_index]
            }
            let applied = flagmore_apply_flag(options, flag, value_text)
            when applied is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ignored) => { }
            }
            position = body.length()
        } else {
            let applied = flagmore_apply_flag(options, flag, "true")
            when applied is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ignored) => { }
            }
            position += 1
        }
    }
    return Result.ok(value: next_index)
}

function flagmore_parse_impl(arguments: [string], flags: [FlagmoreFlag], interspersed: boolean) -> Result<ParsedCommandLine, Error> {
    let valid = flagmore_validate_flags(flags)
    when valid is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ignored) => { }
    }
    let mutable options: [ParsedOption] = []
    let mutable positionals: [string] = []
    let mutable index = 0
    let mutable options_ended = false
    while index < arguments.length() {
        let arg = arguments[index]
        if options_ended then {
            positionals.push(arg)
            index += 1
            continue
        }
        if arg == "--" then {
            options_ended = true
            index += 1
            continue
        }
        if arg.length() >= 2 and arg[0] == '-' then {
            if arg.length() >= 3 and arg[0] == '-' and arg[1] == '-' then {
                let body = arg[from 2 until arg.length()]
                let parsed = flagmore_parse_named(arguments, index, options, flags, body, true, false)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: next_index) => { index = next_index }
                }
                index += 1
                continue
            }
            let body = arg[from 1 until arg.length()]
            let (name_part, inline_part, has_inline) = flagmore_split_inline(body)
            let long_index = flagmore_find_long(flags, name_part)
            let mutable short_index = -1
            if name_part.length() == 1 then {
                short_index = flagmore_find_short(flags, name_part)
            }
            if long_index >= 0 or short_index >= 0 then {
                let parsed = flagmore_parse_named(arguments, index, options, flags, body, true, true)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: next_index) => { index = next_index }
                }
                index += 1
                continue
            }
            if not has_inline and name_part.length() > 1 then {
                let parsed = flagmore_parse_cluster(arguments, index, options, flags, body)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: next_index) => { index = next_index }
                }
                index += 1
                continue
            }
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "flag provided but not defined: -" + name_part))
        }
        if not interspersed then {
            while index < arguments.length() {
                positionals.push(arguments[index])
                index += 1
            }
            break
        }
        positionals.push(arg)
        index += 1
    }
    let mutable flag_index = 0
    while flag_index < flags.length() {
        let flag = flags[flag_index]
        if command_line.find_option_index(options, flag.name) < 0 then {
            if flag.default_value.length() > 0 then {
                options.push(ParsedOption(name: flag.name, value: flag.default_value, provided: false))
            }
        }
        flag_index += 1
    }
    return Result.ok(value: ParsedCommandLine(options: options, positionals: positionals))
}

function flagmore_parse(arguments: [string], flags: [FlagmoreFlag]) -> Result<ParsedCommandLine, Error> {
    return flagmore_parse_impl(arguments, flags, false)
}

function flagmore_parse_flags(arguments: [string], flags: [FlagmoreFlag]) -> Result<ParsedCommandLine, Error> {
    return flagmore_parse(arguments, flags)
}

function flagmore_parse_gnu(arguments: [string], flags: [FlagmoreFlag]) -> Result<ParsedCommandLine, Error> {
    return flagmore_parse_impl(arguments, flags, true)
}

function flagmore_print_defaults(flags: [FlagmoreFlag]) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < flags.length() {
        let flag = flags[index]
        out.append("  ")
        if flag.short_name.length() > 0 then {
            out.append("-")
            out.append(flag.short_name)
            out.append(", ")
        }
        out.append("--")
        out.append(flag.name)
        if flag.takes_value then {
            let (placeholder, usage_text) = flagmore_unquote_usage_text(flag.usage, false)
            if placeholder.length() > 0 and placeholder != "value" then {
                out.append(" ")
                out.append(placeholder)
            } else {
                out.append(" value")
            }
        }
        out.append_char('\n')
        out.append("      ")
        out.append(flag.usage)
        if flag.default_value.length() > 0 then {
            out.append(" (default \"")
            out.append(flag.default_value)
            out.append("\")")
        }
        out.append_char('\n')
        index += 1
    }
    return out.to_string()
}
