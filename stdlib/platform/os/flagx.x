// X standard library: flag package state and value interfaces (module flagx)
//
// Complements the command_line parser with the Go flag.FlagSet state model
// (name, output writer, error handling, parsed state, usage callback) and
// callback-based Value/Getter interfaces.

module flagx

import errors
import io

choice ErrorHandling {
    continue_on_error,
    exit_on_error,
    panic_on_error,
}

constant FLAGX_CONTINUE_ON_ERROR = 0
constant FLAGX_EXIT_ON_ERROR = 1
constant FLAGX_PANIC_ON_ERROR = 2

record FlagSet {
    name: string,
    output: integer,
    handling: ErrorHandling,
    parsed_flag: boolean,
    usage: function() -> unit,
}

record FlagValue {
    text_value: string,
    setter: function(string) -> Result<unit, Error>,
}

record FlagGetter {
    text_value: string,
    getter: function() -> any,
    setter: function(string) -> Result<unit, Error>,
}

// Default usage callback for a flag set whose caller has not installed one.
// flagx models the FlagSet state and Value/Getter callbacks but has no flag
// registry to print (flag parsing lives in command_line), so the Go-style
// default "print defaults" callback is intentionally a no-op placeholder that
// callers can replace with flagx.usage_set.
function flagx_noop() {
}

function flagx_handling_code(handling: ErrorHandling) -> integer {
    when handling is {
        ErrorHandling.continue_on_error => { return FLAGX_CONTINUE_ON_ERROR }
        ErrorHandling.exit_on_error => { return FLAGX_EXIT_ON_ERROR }
        ErrorHandling.panic_on_error => { return FLAGX_PANIC_ON_ERROR }
    }
}

function flagx_new(name: string, handling: ErrorHandling = ErrorHandling.continue_on_error) -> FlagSet {
    return FlagSet(
        name: name,
        output: io.stderr(),
        handling: handling,
        parsed_flag: false,
        usage: flagx_noop)
}

function flagx_init(mutable flag_set: FlagSet, name: string) {
    flag_set.name = name
    flag_set.parsed_flag = false
    flag_set.handling = ErrorHandling.continue_on_error
}

function flagx_name(flag_set: FlagSet) -> string {
    return flag_set.name
}

function flagx_output(flag_set: FlagSet) -> integer {
    return flag_set.output
}

function flagx_set_output(mutable flag_set: FlagSet, writer: integer) {
    flag_set.output = writer
}

function flagx_parsed(flag_set: FlagSet) -> boolean {
    return flag_set.parsed_flag
}

function flagx_set_parsed(mutable flag_set: FlagSet, value: boolean) {
    flag_set.parsed_flag = value
}

function flagx_error_handling(flag_set: FlagSet) -> ErrorHandling {
    return flag_set.handling
}

function flagx_value(text: string, setter: function(string) -> Result<unit, Error>) -> FlagValue {
    return FlagValue(text_value: text, setter: setter)
}

function flagx_value_string(value: FlagValue) -> string {
    return value.text_value
}

function flagx_value_set(mutable value: FlagValue, text: string) -> Result<unit, Error> {
    let setter = value.setter
    let result = setter(text)
    when result is {
        Result.ok(value: _) => {
            value.text_value = text
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function flagx_getter(
    text: string,
    getter: function() -> any,
    setter: function(string) -> Result<unit, Error>) -> FlagGetter {
    return FlagGetter(text_value: text, getter: getter, setter: setter)
}

function flagx_getter_get(value: FlagGetter) -> any {
    let getter = value.getter
    return getter()
}

function flagx_getter_set(mutable value: FlagGetter, text: string) -> Result<unit, Error> {
    let setter = value.setter
    let result = setter(text)
    when result is {
        Result.ok(value: _) => {
            value.text_value = text
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function flagx_getter_string(value: FlagGetter) -> string {
    let current = flagx_getter_get(value)
    if value.text_value.length() > 0 then {
        return value.text_value
    }
    return "{current}"
}

record FlagxGlobalState {
    parsed_flag: boolean,
    usage_configured: boolean,
    usage: function() -> unit,
}

constant FLAGX_GLOBAL = FlagxGlobalState(
    parsed_flag: false,
    usage_configured: false,
    usage: flagx_noop)

function flagx_global_store(mutable state: FlagxGlobalState, value: boolean) {
    state.parsed_flag = value
}

function flagx_global_usage_store(mutable state: FlagxGlobalState, value: function() -> unit) {
    state.usage = value
    state.usage_configured = true
}

function flagx_parsed_global() -> boolean {
    return FLAGX_GLOBAL.parsed_flag
}

function flagx_set_parsed_global(value: boolean) {
    flagx_global_store(FLAGX_GLOBAL, value)
}

function flagx_usage_get() -> function() -> unit {
    return FLAGX_GLOBAL.usage
}

function flagx_usage_set(usage: function() -> unit) {
    flagx_global_usage_store(FLAGX_GLOBAL, usage)
}

function flagx_usage_configured() -> boolean {
    return FLAGX_GLOBAL.usage_configured
}
