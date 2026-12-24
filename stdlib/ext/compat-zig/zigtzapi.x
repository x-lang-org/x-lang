// X standard library compatibility layer: Zig TZif time-type flag helpers (module zigtzapi)

module zigtzapi

import strings

function zigtzapi_is_dst(flags: integer) -> boolean {
    return (flags & 1) != 0
}

function zigtzapi_standard_time_indicator(flags: integer) -> boolean {
    return (flags & 2) != 0
}

function zigtzapi_ut_indicator(flags: integer) -> boolean {
    return (flags & 4) != 0
}

function zigtzapi_timetype_name(name: string) -> string {
    return name
}
