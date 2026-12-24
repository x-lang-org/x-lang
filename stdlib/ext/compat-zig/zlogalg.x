// X standard library: remaining std.log terminal/scoped formatting helpers (module zlogalg)

module zlogalg

import format
import os

record ZigLogScoped {
    scope: string,
}

function zlogalg_default_log_file_terminal(level: string, scope: string, message: string) -> string {
    let e = "\x1b["
    let mutable mut_color = e + "0m"
    if level == "error" then { mut_color = e + "31m" }
    else if level == "warn" then { mut_color = e + "33m" }
    else if level == "info" then { mut_color = e + "32m" }
    else if level == "debug" then { mut_color = e + "35m" }
    let reset = "\x1b[0m"
    let mutable mut_prefix = ""
    if scope.length() != 0 and scope != "default" then {
        mut_prefix = "(" + scope + "): "
    }
    return mut_color + level + reset + ": " + mut_prefix + message + "\n"
}

function zlogalg_default_terminal_mode() -> string {
    if os.is_windows() then { return "windows" }
    return "ansi"
}

function zlogalg_scoped(scope: string) -> ZigLogScoped {
    return ZigLogScoped(scope: scope)
}

function zlogalg_scoped_log(entry: ZigLogScoped, level: string, message: string) -> string {
    let prefix = "(" + entry.scope + "): "
    return format.integer(message.length()) + ":" + prefix + level + ":" + message
}
