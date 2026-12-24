// X standard library: declarative command-line option parsing
// (module command_line)
//
// Parsing is purely lexical and never invokes a shell or expands wildcards.
// The accepted forms are `--name`, `--name value`, `--name=value`, `-n`,
// `-n value`, `-n=value`, and `--` to end option processing.  Unknown options,
// missing values and repeated non-repeatable options return an invalid_input
// error.  The parser does not write to standard output; callers decide when to
// print usage text.

module command_line

import errors
import parse

record OptionSpec {
    name: string,
    short_name: string,
    takes_value: boolean,
    repeatable: boolean,
    help: string,
    default_value: string,
}

record ParsedOption {
    name: string,
    value: string,
    provided: boolean,
}

record ParsedCommandLine {
    options: [ParsedOption],
    positionals: [string],
}

record ParseCursor {
    index: integer,
}

function command_line_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function command_line_spec(name: string, short_name: string = "", takes_value: boolean = false, repeatable: boolean = false, help: string = "", default_value: string = "") -> OptionSpec {
    return OptionSpec(
        name: name,
        short_name: short_name,
        takes_value: takes_value,
        repeatable: repeatable,
        help: help,
        default_value: default_value)
}

function command_line_is_name_start(ch: character) -> boolean {
    let code = ch as integer
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    if code == 95 then { return true }
    return false
}

function command_line_is_name_continue(ch: character) -> boolean {
    if command_line_is_name_start(ch) then { return true }
    let code = ch as integer
    if code >= 48 and code <= 57 then { return true }
    if code == 45 or code == 46 then { return true }
    return false
}

function command_line_valid_long_name(name: string) -> boolean {
    if name.length() == 0 then {
        return false
    }
    if not command_line_is_name_start(name[0]) then {
        return false
    }
    let mutable index = 1
    while index < name.length() {
        if not command_line_is_name_continue(name[index]) then {
            return false
        }
        index += 1
    }
    return true
}

function command_line_valid_short_name(name: string) -> boolean {
    if name.length() == 0 then {
        return true
    }
    if name.length() != 1 then {
        return false
    }
    let ch = name[0]
    let code = ch as integer
    if code <= 32 or ch == '-' or ch == '=' then {
        return false
    }
    return true
}

function command_line_find_long_index(specs: [OptionSpec], name: string) -> integer {
    let mutable index = 0
    while index < specs.length() {
        if specs[index].name == name then {
            return index
        }
        index += 1
    }
    return -1
}

function command_line_find_short_index(specs: [OptionSpec], short: string) -> integer {
    let mutable index = 0
    while index < specs.length() {
        if specs[index].short_name.length() > 0 and specs[index].short_name == short then {
            return index
        }
        index += 1
    }
    return -1
}

function command_line_validate_specs(specs: [OptionSpec]) -> Result<unit, Error> {
    let mutable index = 0
    while index < specs.length() {
        let spec = specs[index]
        if not command_line_valid_long_name(spec.name) then {
            return Result.error(problem: command_line_error("command_line.parse: invalid option name"))
        }
        if not command_line_valid_short_name(spec.short_name) then {
            return Result.error(problem: command_line_error("command_line.parse: invalid short option for --" + spec.name))
        }
        let mutable earlier = 0
        while earlier < index {
            if specs[earlier].name == spec.name then {
                return Result.error(problem: command_line_error("command_line.parse: duplicate option --" + spec.name))
            }
            if spec.short_name.length() > 0 and specs[earlier].short_name == spec.short_name then {
                return Result.error(problem: command_line_error("command_line.parse: duplicate short option -" + spec.short_name))
            }
            earlier += 1
        }
        index += 1
    }
    return Result.ok(value: ())
}

function command_line_find_option_index(options: [ParsedOption], name: string) -> integer {
    let mutable index = 0
    while index < options.length() {
        if options[index].name == name then {
            return index
        }
        index += 1
    }
    return -1
}

function command_line_provided_count(options: [ParsedOption], name: string) -> integer {
    let mutable count = 0
    let mutable index = 0
    while index < options.length() {
        if options[index].name == name and options[index].provided then {
            count += 1
        }
        index += 1
    }
    return count
}

function command_line_add_option(mutable options: [ParsedOption], spec: OptionSpec, value: string) -> Result<unit, Error> {
    if not spec.repeatable and command_line_provided_count(options, spec.name) > 0 then {
        return Result.error(problem: command_line_error("command_line.parse: option --" + spec.name + " may only be given once"))
    }
    options.push(ParsedOption(name: spec.name, value: value, provided: true))
    return Result.ok(value: ())
}

function command_line_parse_long(mutable cursor: ParseCursor, arguments: [string], mutable options: [ParsedOption], specs: [OptionSpec], body: string) -> Result<unit, Error> {
    let mutable name = body
    let mutable inline_value = ""
    let mutable has_inline = false
    let mutable mut_equal = 0
    while mut_equal < body.length() {
        if body[mut_equal] == '=' then {
            name = body[from 0 until mut_equal]
            inline_value = body[from mut_equal + 1 until body.length()]
            has_inline = true
            break
        }
        mut_equal += 1
    }
    if name.length() == 0 then {
        return Result.error(problem: command_line_error("command_line.parse: missing option name after --"))
    }
    let spec_index = command_line_find_long_index(specs, name)
    if spec_index < 0 then {
        return Result.error(problem: command_line_error("command_line.parse: unknown option --" + name))
    }
    let spec = specs[spec_index]
    if spec.takes_value then {
        let mutable value = inline_value
        if not has_inline then {
            if cursor.index + 1 >= arguments.length() then {
                return Result.error(problem: command_line_error("command_line.parse: option --" + name + " requires a value"))
            }
            value = arguments[cursor.index + 1]
            cursor.index += 1
        }
        return command_line_add_option(options, spec, value)
    }
    if has_inline then {
        return Result.error(problem: command_line_error("command_line.parse: option --" + name + " does not take a value"))
    }
    return command_line_add_option(options, spec, "true")
}

function command_line_parse_short(mutable cursor: ParseCursor, arguments: [string], mutable options: [ParsedOption], specs: [OptionSpec], body: string) -> Result<unit, Error> {
    let mutable short = body
    let mutable inline_value = ""
    let mutable has_inline = false
    let mutable equal_pos = 0
    while equal_pos < body.length() {
        if body[equal_pos] == '=' then {
            short = body[from 0 until equal_pos]
            inline_value = body[from equal_pos + 1 until body.length()]
            has_inline = true
            break
        }
        equal_pos += 1
    }
    if short.length() != 1 then {
        return Result.error(problem: command_line_error("command_line.parse: unknown option -" + short))
    }
    let spec_index = command_line_find_short_index(specs, short)
    if spec_index < 0 then {
        return Result.error(problem: command_line_error("command_line.parse: unknown option -" + short))
    }
    let spec = specs[spec_index]
    if spec.takes_value then {
        let mutable value = inline_value
        if not has_inline then {
            if cursor.index + 1 >= arguments.length() then {
                return Result.error(problem: command_line_error("command_line.parse: option -" + short + " requires a value"))
            }
            value = arguments[cursor.index + 1]
            cursor.index += 1
        }
        return command_line_add_option(options, spec, value)
    }
    if has_inline then {
        return Result.error(problem: command_line_error("command_line.parse: option -" + short + " does not take a value"))
    }
    return command_line_add_option(options, spec, "true")
}

function command_line_parse(arguments: [string], specs: [OptionSpec]) -> Result<ParsedCommandLine, Error> {
    let valid = command_line_validate_specs(specs)
    when valid is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable options: [ParsedOption] = []
    let mutable positionals: [string] = []
    let mutable cursor = ParseCursor(index: 0)
    let mutable options_ended = false
    while cursor.index < arguments.length() {
        let arg = arguments[cursor.index]
        if options_ended then {
            positionals.push(arg)
            cursor.index += 1
            continue
        }
        if arg == "--" then {
            options_ended = true
            cursor.index += 1
            continue
        }
        if arg.length() > 2 and arg[from 0 until 2] == "--" then {
            let body = arg[from 2 until arg.length()]
            let added = command_line_parse_long(cursor, arguments, options, specs, body)
            when added is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            cursor.index += 1
            continue
        }
        if arg.length() >= 2 and arg[0] == '-' and arg != "--" then {
            let body = arg[from 1 until arg.length()]
            let added = command_line_parse_short(cursor, arguments, options, specs, body)
            when added is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            cursor.index += 1
            continue
        }
        positionals.push(arg)
        cursor.index += 1
    }
    let mutable spec_index = 0
    while spec_index < specs.length() {
        let spec = specs[spec_index]
        if spec.default_value.length() > 0 and command_line_find_option_index(options, spec.name) < 0 then {
            options.push(ParsedOption(name: spec.name, value: spec.default_value, provided: false))
        }
        spec_index += 1
    }
    return Result.ok(value: ParsedCommandLine(options: options, positionals: positionals))
}

function command_line_has(parsed: ParsedCommandLine, name: string) -> boolean {
    let mutable index = 0
    while index < parsed.options.length() {
        if parsed.options[index].name == name and parsed.options[index].provided then {
            return true
        }
        index += 1
    }
    return false
}

function command_line_count(parsed: ParsedCommandLine, name: string) -> integer {
    let mutable count = 0
    let mutable index = 0
    while index < parsed.options.length() {
        if parsed.options[index].name == name and parsed.options[index].provided then {
            count += 1
        }
        index += 1
    }
    return count
}

function command_line_value(parsed: ParsedCommandLine, name: string) -> Option<string> {
    let mutable found = false
    let mutable value = ""
    let mutable index = 0
    while index < parsed.options.length() {
        if parsed.options[index].name == name then {
            found = true
            value = parsed.options[index].value
        }
        index += 1
    }
    if found then {
        return Option.some(value: value)
    }
    return Option.none
}

function command_line_value_or(parsed: ParsedCommandLine, name: string, fallback: string) -> string {
    let found = command_line_value(parsed, name)
    when found is {
        Option.some(value: value) => { return value }
        Option.none => { return fallback }
    }
}

function command_line_values(parsed: ParsedCommandLine, name: string) -> [string] {
    let mutable values: [string] = []
    let mutable index = 0
    while index < parsed.options.length() {
        if parsed.options[index].name == name and parsed.options[index].provided then {
            values.push(parsed.options[index].value)
        }
        index += 1
    }
    return values
}

function command_line_usage(program_name: string, specs: [OptionSpec]) -> string {
    let mutable out = new_string_builder()
    out.append("Usage: ")
    out.append(program_name)
    out.append(" [options]")
    out.append_char('\n')
    let mutable index = 0
    while index < specs.length() {
        let spec = specs[index]
        out.append("  ")
        if spec.short_name.length() > 0 then {
            out.append("-")
            out.append(spec.short_name)
            out.append(", ")
        } else {
            out.append("    ")
        }
        out.append("--")
        out.append(spec.name)
        if spec.takes_value then {
            out.append(" <value>")
        }
        if spec.repeatable then {
            out.append(" ...")
        }
        if spec.help.length() > 0 then {
            out.append("  ")
            out.append(spec.help)
        }
        if spec.default_value.length() > 0 then {
            out.append(" (default: ")
            out.append(spec.default_value)
            out.append(")")
        }
        out.append_char('\n')
        index += 1
    }
    return out.to_string()
}

function command_line_option(parsed: ParsedCommandLine, name: string) -> Option<ParsedOption> {
    let mutable found = false
    let mutable result = ParsedOption(name: "", value: "", provided: false)
    let mutable index = 0
    while index < parsed.options.length() {
        if parsed.options[index].name == name then {
            found = true
            result = parsed.options[index]
        }
        index += 1
    }
    if found then {
        return Option.some(value: result)
    }
    return Option.none
}

function command_line_positional_count(parsed: ParsedCommandLine) -> integer {
    return parsed.positionals.length()
}

function command_line_positional(parsed: ParsedCommandLine, index: integer) -> Option<string> {
    if index < 0 or index >= parsed.positionals.length() then {
        return Option.none
    }
    return Option.some(value: parsed.positionals[index])
}

function command_line_positional_or(parsed: ParsedCommandLine, index: integer, fallback: string) -> string {
    when command_line_positional(parsed, index) is {
        Option.some(value: text) => { return text }
        Option.none => { return fallback }
    }
    return fallback
}

function command_line_require_value(parsed: ParsedCommandLine, name: string) -> Result<string, Error> {
    when command_line_option(parsed, name) is {
        Option.some(value: option) => {
            if option.provided then {
                return Result.ok(value: option.value)
            }
            return Result.error(problem: command_line_error("command_line: option --" + name + " is required"))
        }
        Option.none => {
            return Result.error(problem: command_line_error("command_line: option --" + name + " is required"))
        }
    }
}

function command_line_integer(parsed: ParsedCommandLine, name: string, fallback: integer) -> integer {
    when command_line_value(parsed, name) is {
        Option.some(value: text) => {
            let parsed_value = parse.integer(text, 10, true)
            when parsed_value is {
                Result.ok(value: number) => { return number }
                Result.error(problem: e) => { return fallback }
            }
        }
        Option.none => {
            return fallback
        }
    }
    return fallback
}

function command_line_integer_result(parsed: ParsedCommandLine, name: string) -> Result<Option<integer>, Error> {
    when command_line_option(parsed, name) is {
        Option.some(value: option) => {
            let parsed_value = parse.integer(option.value, 10, true)
            when parsed_value is {
                Result.ok(value: number) => {
                    return Result.ok(value: Option.some(value: number))
                }
                Result.error(problem: e) => {
                    return Result.error(problem: e)
                }
            }
        }
        Option.none => {
            return Result.ok(value: Option.none)
        }
    }
}

function command_line_spec_names(specs: [OptionSpec]) -> [string] {
    let mutable names: [string] = []
    let mutable index = 0
    while index < specs.length() {
        names.push(specs[index].name)
        index += 1
    }
    return names
}

function command_line_all_provided(parsed: ParsedCommandLine) -> [ParsedOption] {
    let mutable out: [ParsedOption] = []
    let mutable index = 0
    while index < parsed.options.length() {
        if parsed.options[index].provided then {
            out.push(parsed.options[index])
        }
        index += 1
    }
    return out
}

function command_line_option_pairs(parsed: ParsedCommandLine) -> [(string, string)] {
    let mutable out: [(string, string)] = []
    let mutable index = 0
    while index < parsed.options.length() {
        out.push((parsed.options[index].name, parsed.options[index].value))
        index += 1
    }
    return out
}
