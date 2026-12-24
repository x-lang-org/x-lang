// X standard library compatibility layer: Zig process helpers (module zigprocessapi)
//
// Argument/environment helpers and thin wrappers over X's process, os and osx
// capabilities.

module zigprocessapi

import os
import osx
import process
import maps
import lists
import strings
import errors
import bytes

function zigprocessapi_args() -> [string] {
    return os_arguments()
}

function zigprocessapi_args_init() -> [string] {
    return os_arguments()
}

function zigprocessapi_args_at(args: [string], index: integer) -> Option<string> {
    if index < 0 or index >= args.length() then { return Option.none }
    return Option.some(value: args[index])
}

function zigprocessapi_args_next(args: [string], index: integer) -> Option<string> {
    return zigprocessapi_args_at(args, index)
}

function zigprocessapi_args_skip(args: [string], index: integer, count: integer) -> integer {
    let next = index + count
    if next < 0 then { return 0 }
    if next > args.length() then { return args.length() }
    return next
}

function zigprocessapi_args_empty(args: [string]) -> boolean {
    return args.length() == 0
}

function zigprocessapi_environ_map() -> {string: string} {
    let mutable env: {string: string} = {}
    let loaded = osx_environ()
    when loaded is {
        Result.ok(value: items) => {
            let mutable i = 0
            while i < items.length() {
                let item = items[i]
                let cut = strings_cut(item, "=")
                when cut is {
                    Option.some(value: pair) => {
                        let (key, value) = pair
                        if key.length() > 0 then { env[key] = value }
                    }
                    Option.none => { }
                }
                i = i + 1
            }
        }
        Result.error(problem: problem) => { }
    }
    return env
}

function zigprocessapi_environ_put_all(mutable env: {string: string}, items: [string]) -> Result<unit, Error> {
    let mutable i = 0
    while i < items.length() {
        let item = items[i]
        let cut = strings_cut(item, "=")
        when cut is {
            Option.some(value: pair) => {
                let (key, value) = pair
                if not zigprocessapi_environ_validate_key(key) then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "invalid environment key"))
                }
                env[key] = value
            }
            Option.none => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "environment entry lacks equals sign"))
            }
        }
        i = i + 1
    }
    return Result.ok(value: ())
}

function zigprocessapi_environ_validate_key(key: string) -> boolean {
    if key.length() == 0 then { return false }
    let index = strings_index_char(key, '=')
    when index is {
        Option.some(value: pos) => { return false }
        Option.none => { return true }
    }
    return true
}

function zigprocessapi_environ_format(env: {string: string}) -> [string] {
    let keys = maps_keys(env)
    let mutable out: [string] = []
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        let value = maps_get_or(env, key, "")
        out.push(key + "=" + value)
        i = i + 1
    }
    return out
}

function zigprocessapi_environ_create_posix_block(env: {string: string}) -> [string] {
    return zigprocessapi_environ_format(env)
}

function zigprocessapi_environ_create_windows_block(env: {string: string}) -> [string] {
    return zigprocessapi_environ_format(env)
}

function zigprocessapi_environ_get(env: {string: string}, key: string) -> Option<string> {
    return maps_get(env, key)
}

function zigprocessapi_environ_is_empty(env: {string: string}) -> boolean {
    return maps_length(env) == 0
}

function zigprocessapi_current_path() -> Result<string, Error> {
    return os_current_directory()
}

function zigprocessapi_set_current_dir(path: string) -> Result<unit, Error> {
    return os_change_directory(path)
}

function zigprocessapi_executable_path() -> Result<string, Error> {
    return os_executable_path()
}

function zigprocessapi_run(program: string, arguments: [string], stdin: Bytes = bytes.new(), working_directory: string = "") -> Result<ProcessOutput, Error> {
    return process_run(program, arguments, stdin, working_directory)
}

function zigprocessapi_process_run(program: string, arguments: [string]) -> Result<ProcessOutput, Error> {
    return process_run(program, arguments)
}

function zigprocessapi_fatal(message: string) -> unit {
    _runtime_fail(message)
}
