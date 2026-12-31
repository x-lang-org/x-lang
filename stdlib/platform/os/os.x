// X standard library: process-level environment information (module os)
//
// Arguments are UTF-8 strings supplied by the operating system; environment
// lookup distinguishes a missing variable (none) from an empty string.
// Paths use the platform text encoding and are exposed as X strings.

module os

import errors

record Platform {
    name: string,
    architecture: string,
    pointer_bits: integer,
    endian: string,
    family: string,
}

function os_program_name() -> string {
    return _runtime_os_program_name()
}

function os_arguments() -> [string] {
    return _runtime_os_arguments()
}

function os_environment(name: string) -> Option<string> {
    let (found, value) = _runtime_os_environment(name)
    if found then {
        return Option.some(value: value)
    }
    return Option.none
}

function os_set_environment(name: string, value: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_os_set_environment(name, value)
    if status == 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function os_environment_present(name: string) -> boolean {
    return errors.is_some(os_environment(name))
}

function os_environment_or(name: string, fallback: string) -> string {
    return errors.option_or(os_environment(name), fallback)
}

function os_environment_equals(name: string, expected: string) -> boolean {
    when os_environment(name) is {
        Option.some(value: value) => { return value == expected }
        Option.none => { return false }
    }
}

function os_remove_environment(name: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_os_remove_environment(name)
    if status == 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function os_current_directory() -> Result<string, Error> {
    let (status, payload) = _runtime_os_current_directory()
    if status == 0 then {
        return Result.ok(value: payload)
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function os_change_directory(path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_os_change_directory(path)
    if status == 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function os_home_directory() -> Option<string> {
    when os_environment("HOME") is {
        Option.some(value: home) => {
            if home.length() > 0 then { return Option.some(value: home) }
        }
        Option.none => { }
    }
    when os_environment("USERPROFILE") is {
        Option.some(value: home) => {
            if home.length() > 0 then { return Option.some(value: home) }
        }
        Option.none => { }
    }
    if os_is_windows() then {
        let mutable drive = ""
        let mutable home_path = ""
        when os_environment("HOMEDRIVE") is {
            Option.some(value: value) => { drive = value }
            Option.none => { }
        }
        when os_environment("HOMEPATH") is {
            Option.some(value: value) => { home_path = value }
            Option.none => { }
        }
        if drive.length() > 0 and home_path.length() > 0 then {
            return Option.some(value: drive + home_path)
        }
    }
    return Option.none
}

function os_temporary_directory() -> Result<string, Error> {
    let mutable directory = ""
    when os_environment("TMPDIR") is {
        Option.some(value: value) => {
            if value.length() > 0 then { directory = value }
        }
        Option.none => { }
    }
    if directory.length() == 0 then {
        when os_environment("TEMP") is {
            Option.some(value: value) => {
                if value.length() > 0 then { directory = value }
            }
            Option.none => { }
        }
    }
    if directory.length() == 0 then {
        when os_environment("TMP") is {
            Option.some(value: value) => {
                if value.length() > 0 then { directory = value }
            }
            Option.none => { }
        }
    }
    if directory.length() == 0 then {
        if os_is_windows() then {
            directory = "."
        } else {
            directory = "/tmp"
        }
    }
    return Result.ok(value: directory)
}

function os_executable_path() -> Result<string, Error> {
    let (status, payload) = _runtime_os_executable_path()
    if status == 0 then {
        return Result.ok(value: payload)
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function os_process_id() -> integer {
    return _runtime_os_process_id()
}

function os_platform() -> Platform {
    let (name, architecture, pointer_bits, endian, family) = _runtime_os_platform_info()
    return Platform(
        name: name,
        architecture: architecture,
        pointer_bits: pointer_bits,
        endian: endian,
        family: family)
}

function os_is_windows() -> boolean {
    return os_platform().name == "windows"
}

function os_is_linux() -> boolean {
    return os_platform().name == "linux"
}

function os_is_macos() -> boolean {
    return os_platform().name == "macos"
}

function os_is_unix() -> boolean {
    return os_platform().family == "unix"
}

function os_available_parallelism() -> integer {
    return _runtime_thread_available_parallelism()
}

function os_exit(code: integer) {
    _runtime_os_exit(code)
}
