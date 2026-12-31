// X stage1 self-hosting compiler: shared helpers for the pure-X toolchain
// drivers (module stage1_toolchain_util)
//
// Pure-X mirror of compiler/lib/xcli_toolchain_util.ml.  Used by
// stage1_toolchain_c.x (x cc/ar/nm/objdump/strip), stage1_toolchain_go.x,
// stage1_toolchain_zig.x, stage1_toolchain_rust.x and stage1_cli_hooks.x.
// Only stdlib modules are imported so each driver can be compiled and tested
// independently of the compiler frontend.

module stage1_toolchain_util

import bytes
import errors
import filesystem
import io
import os
import parse
import path
import process
import sha256
import sort
import strings
import time

// ---------------------------------------------------------------- strings

function stage1_toolchain_util_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_toolchain_util_starts_with(text: string, prefix: string) -> boolean {
    return strings.starts_with(text, prefix)
}

function stage1_toolchain_util_ends_with(text: string, suffix: string) -> boolean {
    return strings.ends_with(text, suffix)
}

function stage1_toolchain_util_contains(text: string, needle: string) -> boolean {
    return strings.contains(text, needle)
}

function stage1_toolchain_util_trim(text: string) -> string {
    return strings.trim(text)
}

function stage1_toolchain_util_split_lines(text: string) -> [string] {
    return strings.lines(text)
}

function stage1_toolchain_util_split_ws(text: string) -> [string] {
    return strings.fields(text)
}

function stage1_toolchain_util_join(items: [string], separator: string) -> string {
    return strings.join(items, separator)
}

function stage1_toolchain_util_repeat(text: string, count: integer) -> string {
    return strings.repeat(text, count)
}

function stage1_toolchain_util_pad_left(text: string, width: integer, pad: string) -> string {
    return strings.pad_left(text, width, pad)
}

function stage1_toolchain_util_pad_right(text: string, width: integer, pad: string) -> string {
    return strings.pad_right(text, width, pad)
}

function stage1_toolchain_util_parse_int_opt(text: string) -> Option<integer> {
    let trimmed = strings.trim(text)
    if trimmed == "" then {
        return Option.none
    }
    when parse.parse_integer(trimmed, 10, false) is {
        Result.ok(value: n) => {
            return Option.some(value: n)
        }
        Result.error(problem: _) => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_toolchain_util_hex_digit(value: integer) -> character {
    let digits = "0123456789abcdef"
    let v = value & 15
    return digits[v]
}

function stage1_toolchain_util_hex_of_bytes(data: Bytes) -> string {
    let count = bytes.length(data)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        let v = bytes.at(data, i)
        out.append_char(stage1_toolchain_util_hex_digit(v >> 4))
        out.append_char(stage1_toolchain_util_hex_digit(v))
        i += 1
    }
    return out.to_string()
}

function stage1_toolchain_util_hex64(value: integer) -> string {
    let mutable out = new_string_builder()
    let mutable shift = 60
    while shift >= 0 {
        let nib = (value >> shift) & 15
        out.append_char(stage1_toolchain_util_hex_digit(nib))
        shift -= 4
    }
    return out.to_string()
}

function stage1_toolchain_util_hex32(value: integer) -> string {
    let mutable out = new_string_builder()
    let mutable shift = 28
    while shift >= 0 {
        let nib = (value >> shift) & 15
        out.append_char(stage1_toolchain_util_hex_digit(nib))
        shift -= 4
    }
    return out.to_string()
}

function stage1_toolchain_util_hex_lower(value: integer) -> string {
    if value == 0 then {
        return "0"
    }
    let mutable v = value
    let mutable negative = false
    if v < 0 then {
        negative = true
        v = -v
    }
    let mutable digits: [character] = []
    while v > 0 {
        digits.push(stage1_toolchain_util_hex_digit(v))
        v = v >> 4
    }
    let mutable out = new_string_builder()
    if negative then {
        out.append_char('-')
    }
    let mutable i = digits.length() - 1
    while i >= 0 {
        out.append_char(digits[i])
        i -= 1
    }
    return out.to_string()
}

function stage1_toolchain_util_replace_all(text: string, sub: string, by: string) -> string {
    if sub == "" then {
        return text
    }
    return strings.replace(text, sub, by)
}

function stage1_toolchain_util_basename(value: string) -> string {
    let normalized = strings.replace(value, "\\", "/")
    when strings.last_index_char(normalized, '/') is {
        Option.some(value: index) => {
            return normalized[from index + 1 until normalized.length()]
        }
        Option.none => {
            return normalized
        }
    }
    return normalized
}

function stage1_toolchain_util_dirname(value: string) -> string {
    let normalized = strings.replace(value, "\\", "/")
    when strings.last_index_char(normalized, '/') is {
        Option.some(value: index) => {
            if index == 0 then {
                return "/"
            }
            return normalized[from 0 until index]
        }
        Option.none => {
            return "."
        }
    }
    return "."
}

function stage1_toolchain_util_join_path(dir: string, name: string) -> string {
    if dir == "" or dir == "." then {
        return name
    }
    if strings.ends_with(dir, "/") then {
        return dir + name
    }
    return dir + "/" + name
}

function stage1_toolchain_util_sanitize_module_path(raw: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < raw.length() {
        let ch = raw[i]
        let code = ch as integer
        let ok = (code >= 97 and code <= 122) or (code >= 65 and code <= 90) or (code >= 48 and code <= 57) or code == 45 or code == 95 or code == 46 or code == 47
        if ok then {
            out.append_char(ch)
        } else {
            out.append_char('-')
        }
        i += 1
    }
    let text = out.to_string()
    if text == "" then {
        return "example.com/module"
    }
    return text
}

// ---------------------------------------------------------------- bytes

function stage1_toolchain_util_byte_at(data: Bytes, index: integer) -> integer {
    let count = bytes.length(data)
    if index < 0 or index >= count then {
        return 0
    }
    return bytes.at(data, index)
}

function stage1_toolchain_util_u16_le(data: Bytes, index: integer) -> integer {
    return stage1_toolchain_util_byte_at(data, index) + (stage1_toolchain_util_byte_at(data, index + 1) << 8)
}

function stage1_toolchain_util_u32_le(data: Bytes, index: integer) -> integer {
    return stage1_toolchain_util_byte_at(data, index) + (stage1_toolchain_util_byte_at(data, index + 1) << 8) + (stage1_toolchain_util_byte_at(data, index + 2) << 16) + (stage1_toolchain_util_byte_at(data, index + 3) << 24)
}

function stage1_toolchain_util_i32_le(data: Bytes, index: integer) -> integer {
    let v = stage1_toolchain_util_u32_le(data, index)
    if (v & 0x80000000) != 0 then {
        return v - 0x100000000
    }
    return v
}

function stage1_toolchain_util_u64_le(data: Bytes, index: integer) -> integer {
    let lo = stage1_toolchain_util_u32_le(data, index)
    let hi = stage1_toolchain_util_u32_le(data, index + 4)
    return lo | (hi << 32)
}

function stage1_toolchain_util_u16_be(data: Bytes, index: integer) -> integer {
    return (stage1_toolchain_util_byte_at(data, index) << 8) + stage1_toolchain_util_byte_at(data, index + 1)
}

function stage1_toolchain_util_u32_be(data: Bytes, index: integer) -> integer {
    return (stage1_toolchain_util_byte_at(data, index) << 24) + (stage1_toolchain_util_byte_at(data, index + 1) << 16) + (stage1_toolchain_util_byte_at(data, index + 2) << 8) + stage1_toolchain_util_byte_at(data, index + 3)
}

function stage1_toolchain_util_u64_be(data: Bytes, index: integer) -> integer {
    let hi = stage1_toolchain_util_u32_be(data, index)
    let lo = stage1_toolchain_util_u32_be(data, index + 4)
    return lo | (hi << 32)
}

function stage1_toolchain_util_cstring_at(data: Bytes, offset: integer, limit: integer) -> string {
    if offset < 0 or offset >= limit then {
        return ""
    }
    let mutable out = new_string_builder()
    let mutable i = offset
    while i < limit {
        let b = bytes.at(data, i)
        if b == 0 then {
            i = limit
        } else {
            out.append_byte(b)
            i += 1
        }
    }
    return out.to_string()
}

function stage1_toolchain_util_bytes_starts_with(data: Bytes, prefix: string) -> boolean {
    let p = bytes.from_string(prefix)
    let plen = bytes.length(p)
    if bytes.length(data) < plen then {
        return false
    }
    let mutable i = 0
    while i < plen {
        if bytes.at(data, i) != bytes.at(p, i) then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_toolchain_util_bytes_to_string_or(data: Bytes, fallback: string) -> string {
    when bytes.to_string(data) is {
        Result.ok(value: text) => {
            return text
        }
        Result.error(problem: _) => {
            return fallback
        }
    }
    return fallback
}

// ---------------------------------------------------------------- files

function stage1_toolchain_util_read_text(path_text: string) -> Result<string, string> {
    when filesystem.read_text(path_text) is {
        Result.ok(value: text) => {
            return Result.ok(value: text)
        }
        Result.error(problem: e) => {
            return Result.error(problem: path_text + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_toolchain_util_write_text(path_text: string, content: string) -> Result<unit, string> {
    when filesystem.write_text(path_text, content) is {
        Result.ok(value: _) => {
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: path_text + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_toolchain_util_read_bytes(path_text: string) -> Result<Bytes, string> {
    when filesystem.read_bytes(path_text) is {
        Result.ok(value: data) => {
            return Result.ok(value: data)
        }
        Result.error(problem: e) => {
            return Result.error(problem: path_text + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_toolchain_util_write_bytes(path_text: string, data: Bytes) -> Result<unit, string> {
    when filesystem.write_bytes(path_text, data) is {
        Result.ok(value: _) => {
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: path_text + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

// ---------------------------------------------------------------- output

function stage1_toolchain_util_write_stdout(text: string) {
    when io.write_text(io.stdout(), text) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stage1_toolchain_util_write_stderr(text: string) {
    when io.write_text(io.stderr(), text) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stage1_toolchain_util_fail_code(command: string, code: integer, message: string) {
    stage1_toolchain_util_write_stderr("x " + command + ": " + message + "\n")
    os.exit(code)
}

function stage1_toolchain_util_fail_io(command: string, message: string) {
    stage1_toolchain_util_write_stderr("x " + command + ": " + message + "\n")
    os.exit(2)
}

// ---------------------------------------------------------------- json

function stage1_toolchain_util_json_escape(text: string) -> string {
    let digits = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code == 34 then {
            out.append("\\\"")
        } else if code == 92 then {
            out.append("\\\\")
        } else if code == 10 then {
            out.append("\\n")
        } else if code == 13 then {
            out.append("\\r")
        } else if code == 9 then {
            out.append("\\t")
        } else if code == 8 then {
            out.append("\\b")
        } else if code == 12 then {
            out.append("\\f")
        } else if code < 32 then {
            out.append("\\u")
            out.append_char(digits[(code >> 12) & 15])
            out.append_char(digits[(code >> 8) & 15])
            out.append_char(digits[(code >> 4) & 15])
            out.append_char(digits[code & 15])
        } else {
            out.append_char(text[i])
        }
        i += 1
    }
    return out.to_string()
}

function stage1_toolchain_util_json_string(text: string) -> string {
    return "\"" + stage1_toolchain_util_json_escape(text) + "\""
}

function stage1_toolchain_util_json_bool(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_toolchain_util_json_int(value: integer) -> string {
    return string(value)
}

function stage1_toolchain_util_json_array(items: [string]) -> string {
    return "[" + strings.join(items, ",") + "]"
}

function stage1_toolchain_util_json_strings(items: [string]) -> string {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(stage1_toolchain_util_json_string(items[i]))
        i += 1
    }
    return stage1_toolchain_util_json_array(out)
}

function stage1_toolchain_util_json_object(fields: [(string, string)]) -> string {
    let mutable out = new_string_builder()
    out.append("{{")
    let mutable i = 0
    while i < fields.length() {
        if i > 0 then {
            out.append(",")
        }
        let (key, value) = fields[i]
        out.append(stage1_toolchain_util_json_string(key))
        out.append(":")
        out.append(value)
        i += 1
    }
    out.append("}}\n")
    return out.to_string()
}

// ---------------------------------------------------------------- host tools

function stage1_toolchain_util_path_list_separator() -> string {
    if os.is_windows() then {
        return ";"
    }
    return ":"
}

function stage1_toolchain_util_pathext_list() -> [string] {
    when os.environment("PATHEXT") is {
        Option.some(value: raw) => {
            let parts = strings.split(raw, ";")
            let mutable out: [string] = []
            let mutable i = 0
            while i < parts.length() {
                let item = strings.trim(parts[i])
                if item != "" then {
                    out.push(strings.to_ascii_lower(item))
                }
                i += 1
            }
            if out.length() > 0 then {
                return out
            }
        }
        Option.none => { }
    }
    return [".com", ".exe", ".bat", ".cmd"]
}

function stage1_toolchain_util_has_path_sep(value: string) -> boolean {
    return strings.contains(value, "/") or (os.is_windows() and strings.contains(value, "\\"))
}

function stage1_toolchain_util_which(program: string) -> Option<string> {
    if program == "" then {
        return Option.none
    }
    if stage1_toolchain_util_has_path_sep(program) then {
        if filesystem.is_file(program) then {
            return Option.some(value: program)
        }
        return Option.none
    }
    let search_path = os.environment_or("PATH", "")
    let dirs = strings.split(search_path, stage1_toolchain_util_path_list_separator())
    let mutable exts: [string] = [""]
    if os.is_windows() then {
        let lower = strings.to_ascii_lower(program)
        let pe = stage1_toolchain_util_pathext_list()
        let mutable has_ext = false
        let mutable i = 0
        while i < pe.length() {
            if strings.ends_with(lower, pe[i]) then {
                has_ext = true
            }
            i += 1
        }
        exts = []
        if has_ext then {
            exts.push("")
        }
        let mutable j = 0
        while j < pe.length() {
            exts.push(pe[j])
            j += 1
        }
        if not has_ext then {
            exts.push("")
        }
    }
    let mutable di = 0
    while di < dirs.length() {
        let mutable dir = strings.trim(dirs[di])
        if dir == "" then {
            dir = "."
        }
        let mutable ei = 0
        while ei < exts.length() {
            let candidate = stage1_toolchain_util_join_path(dir, program + exts[ei])
            if filesystem.is_file(candidate) then {
                return Option.some(value: candidate)
            }
            ei += 1
        }
        di += 1
    }
    return Option.none
}

function stage1_toolchain_util_command_line(program: string, args: [string]) -> string {
    let mutable out = new_string_builder()
    out.append(program)
    let mutable i = 0
    while i < args.length() {
        out.append(" ")
        let a = args[i]
        if a == "" or strings.contains(a, " ") then {
            out.append("\"")
            out.append(a)
            out.append("\"")
        } else {
            out.append(a)
        }
        i += 1
    }
    return out.to_string()
}

record Stage1ToolchainUtilExec {
    exit_code: integer,
    stdout: string,
    stderr: string,
    timed_out: boolean,
}

function stage1_toolchain_util_process_status_code(output: ProcessOutput) -> integer {
    when output.status is {
        ProcessStatus.exited(code: code) => {
            return code
        }
        ProcessStatus.signaled(signal: signal) => {
            return 128 + signal
        }
    }
    return 1
}

// Runs a child process with captured output (stdin is not inherited).
function stage1_toolchain_util_run_capture(program: string, args: [string]) -> Result<Stage1ToolchainUtilExec, string> {
    when process.run(program, args) is {
        Result.ok(value: output) => {
            let code = stage1_toolchain_util_process_status_code(output)
            let out_text = stage1_toolchain_util_bytes_to_string_or(output.stdout, "")
            let err_text = stage1_toolchain_util_bytes_to_string_or(output.stderr, "")
            return Result.ok(value: Stage1ToolchainUtilExec( exit_code: code,
                stdout: out_text,
                stderr: err_text,
                timed_out: false))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

// Runs a child process and replays its stdout/stderr to our own streams.
function stage1_toolchain_util_run_and_forward(program: string, args: [string]) -> Result<integer, string> {
    when process.run(program, args) is {
        Result.ok(value: output) => {
            when io.write_all(io.stdout(), output.stdout) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
            when io.write_all(io.stderr(), output.stderr) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
            return Result.ok(value: stage1_toolchain_util_process_status_code(output))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

// Forwards [args] to host tool [program]; returns the exit code (2 when the
// tool is missing or cannot be started).
function stage1_toolchain_util_forward(command: string, tool_label: string, env_name: string, program: string, args: [string]) -> integer {
    when stage1_toolchain_util_which(program) is {
        Option.none => {
            stage1_toolchain_util_write_stderr("x " + command + ": host tool `" + program + "` not found on PATH (needed for " + tool_label + "; set " + env_name + " to override)\n")
            return 2
        }
        Option.some(value: _) => { }
    }
    when stage1_toolchain_util_run_and_forward(program, args) is {
        Result.ok(value: code) => {
            return code
        }
        Result.error(problem: message) => {
            stage1_toolchain_util_write_stderr("x " + command + ": " + message + "\n")
            return 2
        }
    }
    return 2
}

function stage1_toolchain_util_tool_env(env_name: string, fallback: string) -> string {
    when os.environment(env_name) is {
        Option.some(value: raw) => {
            if strings.trim(raw) != "" then {
                return raw
            }
        }
        Option.none => { }
    }
    return fallback
}

// ---------------------------------------------------------------- crc32

function stage1_toolchain_util_crc32_string(text: string) -> integer {
    let mutable crc = 0xFFFFFFFF
    let data = bytes.from_string(text)
    let count = bytes.length(data)
    let mutable i = 0
    while i < count {
        crc = crc ^ bytes.at(data, i)
        let mutable bit = 0
        while bit < 8 {
            if (crc & 1) != 0 then {
                crc = (crc >> 1) ^ 0xEDB88320
            } else {
                crc = crc >> 1
            }
            bit += 1
        }
        i += 1
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF
}

// ---------------------------------------------------------------- demangle

function stage1_toolchain_util_demangle_itanium(name: string) -> string {
    let n = name.length()
    if n < 3 or not strings.starts_with(name, "_Z") then {
        return name
    }
    let mutable pos = 2
    let mutable failed = false
    let parse_ident = function () -> Option<string> {
        let start = pos
        while pos < n and name[pos] >= '0' and name[pos] <= '9' {
            pos += 1
        }
        if pos == start then {
            return Option.none
        }
        when parse.parse_integer(name[from start until pos], 10, false) is {
            Result.ok(value: len) => {
                if pos + len > n then {
                    return Option.none
                }
                let text = name[from pos until pos + len]
                pos += len
                return Option.some(value: text)
            }
            Result.error(problem: _) => {
                return Option.none
            }
        }
        return Option.none
    }
    let parse_name = function () -> Option<string> {
        if pos < n and name[pos] == 'N' then {
            pos += 1
            let mutable parts: [string] = []
            while pos < n and name[pos] != 'E' {
                when parse_ident() is {
                    Option.some(value: id) => {
                        parts.push(id)
                    }
                    Option.none => {
                        pos = n
                    }
                }
            }
            if pos < n then {
                pos += 1
            }
            return Option.some(value: strings.join(parts, "::"))
        }
        return parse_ident()
    }
    let prim = function (ch: character) -> string {
        let code = ch as integer
        if code == 118 then { return "void" }
        if code == 98 then { return "bool" }
        if code == 99 then { return "char" }
        if code == 97 then { return "signed char" }
        if code == 104 then { return "unsigned char" }
        if code == 115 then { return "short" }
        if code == 116 then { return "unsigned short" }
        if code == 105 then { return "int" }
        if code == 106 then { return "unsigned int" }
        if code == 108 then { return "long" }
        if code == 109 then { return "unsigned long" }
        if code == 120 then { return "long long" }
        if code == 121 then { return "unsigned long long" }
        if code == 102 then { return "float" }
        if code == 100 then { return "double" }
        if code == 101 then { return "long double" }
        if code == 119 then { return "wchar_t" }
        if code == 122 then { return "..." }
        return "?"
    }
    let mutable base = ""
    when parse_name() is {
        Option.some(value: b) => {
            base = b
        }
        Option.none => {
            return name
        }
    }
    let mutable args: [string] = []
    let mutable ok = true
    while pos < n and ok {
        let ch = name[pos]
        let code = ch as integer
        if code == 80 or code == 82 or code == 75 or code == 79 then {
            pos += 1
            if pos < n then {
                args.push(prim(name[pos]) + "*")
                pos += 1
            } else {
                ok = false
            }
        } else if code == 105 or code == 106 or code == 108 or code == 109 or code == 120 or code == 121 or code == 102 or code == 100 or code == 101 or code == 98 or code == 99 or code == 97 or code == 104 or code == 115 or code == 116 or code == 118 or code == 119 or code == 122 then {
            args.push(prim(ch))
            pos += 1
        } else {
            ok = false
        }
    }
    if not ok then {
        return name
    }
    return base + "(" + strings.join(args, ", ") + ")"
}
