// X standard library compatibility layer: Zig log helpers (module ziglogapi)
//
// Scope formatting, level filtering, and conservative terminal-mode detection
// used by the Zig std.log declaration surface.

module ziglogapi

import os
import strings

function ziglogapi_log_enabled(level: integer, threshold: integer) -> boolean {
    return level >= threshold
}

function ziglogapi_scoped(scope: string) -> string {
    return "(" + scope + "): "
}

function ziglogapi_default_terminal_mode() -> integer {
    if os_environment_or("NO_COLOR", "") != "" then { return 0 }
    if strings_to_ascii_lower(os_environment_or("TERM", "")) == "dumb" then { return 0 }
    return 1
}

function ziglogapi_default_log_file_terminal() -> boolean {
    return ziglogapi_default_terminal_mode() != 0
}
