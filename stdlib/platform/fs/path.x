// X standard library: lexical path manipulation (module path)
//
// Paths are plain strings and are not implicitly Unicode-normalized.  clean
// is purely lexical and never touches the file system.  Rules for Windows
// (backslash and forward slash separators, drive letters, UNC prefixes) and
// POSIX (slash separator) are both implemented; the public functions select
// the rules of the current platform from os.platform().

module path

import errors
import os

function path_is_windows_platform() -> boolean {
    let platform = os.platform()
    return platform.name == "windows"
}

function path_separator_char(windows: boolean) -> character {
    if windows then {
        return (92) as character
    }
    return (47) as character
}

function path_separator_string(windows: boolean) -> string {
    if windows then {
        return "\\"
    }
    return "/"
}

function path_is_separator(ch: character, windows: boolean) -> boolean {
    let code = ch as integer
    if code == 47 then {
        return true
    }
    if windows and code == 92 then {
        return true
    }
    return false
}

function path_is_ascii_letter(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
}

function path_separator() -> string {
    return path_separator_string(path_is_windows_platform())
}

function path_list_separator() -> string {
    if path_is_windows_platform() then {
        return ";"
    }
    return ":"
}

function path_join_style(parts: [string], windows: boolean) -> string {
    let mutable out = ""
    let mutable index = 0
    while index < parts.length() {
        let part = parts[index]
        if part.length() > 0 then {
            if out.length() == 0 then {
                out = part
            } else {
                let last = out[out.length() - 1]
                let first = part[0]
                if path_is_separator(last, windows) or path_is_separator(first, windows) then {
                    out = out + part
                } else {
                    out = out + path_separator_string(windows) + part
                }
            }
        }
        index += 1
    }
    return out
}

function path_join(parts: [string]) -> string {
    return path_join_style(parts, path_is_windows_platform())
}

function path_base_name_style(value: string, windows: boolean) -> string {
    let length = value.length()
    if length == 0 then {
        return "."
    }
    let mutable end = length
    while end > 0 and path_is_separator(value[end - 1], windows) {
        end -= 1
    }
    if end == 0 then {
        return path_separator_string(windows)
    }
    let root_length = path_root_length_style(value, windows)
    if root_length > 0 and end <= root_length then {
        if path_is_separator(value[end - 1], windows) then {
            return value[from end - 1 until end]
        }
        return path_separator_string(windows)
    }
    let mutable start = end
    while start > 0 and not path_is_separator(value[start - 1], windows) {
        start -= 1
    }
    return value[from start until end]
}

function path_base_name(value: string) -> string {
    return path_base_name_style(value, path_is_windows_platform())
}

function path_extension_style(value: string, windows: boolean) -> string {
    let base = path_base_name_style(value, windows)
    let mutable index = base.length() - 1
    while index >= 0 {
        if base[index] == '.' then {
            return base[from index until base.length()]
        }
        index -= 1
    }
    return ""
}

function path_extension(value: string) -> string {
    return path_extension_style(value, path_is_windows_platform())
}

function path_file_stem_style(value: string, windows: boolean) -> string {
    let base = path_base_name_style(value, windows)
    let extension = path_extension_style(value, windows)
    if extension.length() == 0 then {
        return base
    }
    return base[from 0 until base.length() - extension.length()]
}

function path_file_stem(value: string) -> string {
    return path_file_stem_style(value, path_is_windows_platform())
}

function path_push_component(out: string, component: string, windows: boolean) -> string {
    if out.length() == 0 then {
        return component
    }
    if path_is_separator(out[out.length() - 1], windows) then {
        return out + component
    }
    return out + path_separator_string(windows) + component
}

function path_clean_style(value: string, windows: boolean) -> string {
    let length = value.length()
    if length == 0 then {
        return "."
    }
    let mutable pos = 0
    let mutable root = ""
    let mutable absolute = false
    if windows then {
        if length >= 2 and path_is_separator(value[0], windows) and path_is_separator(value[1], windows) then {
            root = path_separator_string(windows) + path_separator_string(windows)
            pos = 2
            while pos < length and path_is_separator(value[pos], windows) {
                pos += 1
            }
            absolute = true
        } else if length >= 3 and path_is_ascii_letter(value[0]) and value[1] == ':' and path_is_separator(value[2], windows) then {
            root = value[from 0 until 2] + path_separator_string(windows)
            pos = 3
            while pos < length and path_is_separator(value[pos], windows) {
                pos += 1
            }
            absolute = true
        } else if length >= 2 and path_is_ascii_letter(value[0]) and value[1] == ':' then {
            root = value[from 0 until 2]
            pos = 2
            absolute = false
        } else if path_is_separator(value[0], windows) then {
            root = path_separator_string(windows)
            pos = 1
            while pos < length and path_is_separator(value[pos], windows) {
                pos += 1
            }
            absolute = true
        }
    } else {
        if path_is_separator(value[0], windows) then {
            root = "/"
            pos = 1
            while pos < length and path_is_separator(value[pos], windows) {
                pos += 1
            }
            absolute = true
        }
    }
    let mutable stack: [string] = []
    while pos < length {
        while pos < length and path_is_separator(value[pos], windows) {
            pos += 1
        }
        let start = pos
        while pos < length and not path_is_separator(value[pos], windows) {
            pos += 1
        }
        if pos > start then {
            let component = value[from start until pos]
            if component == "." then {
                // skip
            } else if component == ".." then {
                if stack.length() > 0 and stack[stack.length() - 1] != ".." then {
                    stack.pop()
                } else if not absolute then {
                    stack.push(component)
                }
            } else {
                stack.push(component)
            }
        }
    }
    if windows and root.length() == 2 and root[1] == ':' and stack.length() > 0 then {
        let first = stack[0]
        let mutable out = root + first
        let mutable index = 1
        while index < stack.length() {
            out = out + path_separator_string(windows) + stack[index]
            index += 1
        }
        return out
    }
    let mutable out = root
    let mutable index = 0
    while index < stack.length() {
        out = path_push_component(out, stack[index], windows)
        index += 1
    }
    if out.length() == 0 then {
        return "."
    }
    return out
}

function path_clean(value: string) -> string {
    return path_clean_style(value, path_is_windows_platform())
}

function path_directory_name_style(value: string, windows: boolean) -> string {
    let length = value.length()
    if length == 0 then {
        return "."
    }
    let mutable end = length
    while end > 1 and path_is_separator(value[end - 1], windows) {
        end -= 1
    }
    let mutable index = end - 1
    while index >= 0 and not path_is_separator(value[index], windows) {
        index -= 1
    }
    if index < 0 then {
        return "."
    }
    if index == 0 then {
        return path_separator_string(windows)
    }
    let prefix = value[from 0 until index]
    if windows and prefix.length() == 2 and path_is_ascii_letter(prefix[0]) and prefix[1] == ':' then {
        return prefix + path_separator_string(windows)
    }
    return path_clean_style(prefix, windows)
}

function path_directory_name(value: string) -> string {
    return path_directory_name_style(value, path_is_windows_platform())
}

function path_is_absolute_style(value: string, windows: boolean) -> boolean {
    let length = value.length()
    if length == 0 then {
        return false
    }
    if windows then {
        if length >= 2 and path_is_separator(value[0], windows) and path_is_separator(value[1], windows) then {
            return true
        }
        if length >= 3 and path_is_ascii_letter(value[0]) and value[1] == ':' and path_is_separator(value[2], windows) then {
            return true
        }
        return false
    }
    return value[0] == '/'
}

function path_is_absolute(value: string) -> boolean {
    return path_is_absolute_style(value, path_is_windows_platform())
}

function path_is_relative(value: string) -> boolean {
    return not path_is_absolute(value)
}

function path_has_root(value: string) -> boolean {
    return path_root_length_style(value, path_is_windows_platform()) > 0
}

function path_split_list_style(value: string, windows: boolean) -> [string] {
    let mutable out: [string] = []
    let length = value.length()
    if length == 0 then {
        return out
    }
    if not windows then {
        // ':' is 58, ';' is 59
        let mutable start = 0
        let mutable index = 0
        while index < length {
            if value[index] == ':' then {
                out.push(value[from start until index])
                start = index + 1
            }
            index += 1
        }
        out.push(value[from start until length])
        return out
    }
    let mutable start = 0
    let mutable index = 0
    while index < length {
        if value[index] == ';' then {
            out.push(value[from start until index])
            start = index + 1
        }
        index += 1
    }
    out.push(value[from start until length])
    return out
}

function path_split_list(value: string) -> [string] {
    return path_split_list_style(value, path_is_windows_platform())
}

function path_join_list_style(parts: [string], windows: boolean) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < parts.length() {
        if index > 0 then {
            if windows then {
                out.append_char(';')
            } else {
                out.append_char(':')
            }
        }
        out.append(parts[index])
        index += 1
    }
    return out.to_string()
}

function path_join_list(parts: [string]) -> string {
    return path_join_list_style(parts, path_is_windows_platform())
}

function path_root_length_style(value: string, windows: boolean) -> integer {
    let length = value.length()
    if length == 0 then {
        return 0
    }
    if windows then {
        if length >= 2 and path_is_separator(value[0], windows) and path_is_separator(value[1], windows) then {
            return 2
        }
        if length >= 3 and path_is_ascii_letter(value[0]) and value[1] == ':' and path_is_separator(value[2], windows) then {
            return 3
        }
        if length >= 2 and path_is_ascii_letter(value[0]) and value[1] == ':' then {
            return 2
        }
        if path_is_separator(value[0], windows) then {
            return 1
        }
        return 0
    }
    if value[0] == '/' then {
        return 1
    }
    return 0
}

function path_components_style(value: string, windows: boolean) -> [string] {
    let cleaned = path_clean_style(value, windows)
    let mutable out: [string] = []
    if cleaned == "." then {
        return out
    }
    let root_length = path_root_length_style(cleaned, windows)
    if root_length > 0 then {
        out.push(cleaned[from 0 until root_length])
    }
    let length = cleaned.length()
    let mutable pos = root_length
    while pos < length {
        while pos < length and path_is_separator(cleaned[pos], windows) {
            pos += 1
        }
        let start = pos
        while pos < length and not path_is_separator(cleaned[pos], windows) {
            pos += 1
        }
        if pos > start then {
            out.push(cleaned[from start until pos])
        }
    }
    return out
}

function path_components(value: string) -> [string] {
    return path_components_style(value, path_is_windows_platform())
}

function path_is_clean_style(value: string, windows: boolean) -> boolean {
    if value.length() == 0 then {
        return false
    }
    return path_clean_style(value, windows) == value
}

function path_is_clean(value: string) -> boolean {
    return path_is_clean_style(value, path_is_windows_platform())
}

function path_component_equal(left: string, right: string, windows: boolean) -> boolean {
    if left == right then {
        return true
    }
    if not windows then {
        return false
    }
    if left.length() != right.length() then {
        return false
    }
    let mutable index = 0
    while index < left.length() {
        let a = left[index] as integer
        let b = right[index] as integer
        let mutable normal_a = a
        let mutable normal_b = b
        if a >= 65 and a <= 90 then {
            normal_a = a + 32
        }
        if b >= 65 and b <= 90 then {
            normal_b = b + 32
        }
        if normal_a != normal_b then {
            return false
        }
        index += 1
    }
    return true
}

function path_relative_style(base: string, target: string, windows: boolean) -> Result<string, Error> {
    let base_clean = path_clean_style(base, windows)
    let target_clean = path_clean_style(target, windows)
    let base_root_length = path_root_length_style(base_clean, windows)
    let target_root_length = path_root_length_style(target_clean, windows)
    let mutable base_root = ""
    if base_root_length > 0 then {
        base_root = base_clean[from 0 until base_root_length]
    }
    let mutable target_root = ""
    if target_root_length > 0 then {
        target_root = target_clean[from 0 until target_root_length]
    }
    if not path_component_equal(base_root, target_root, windows) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "path.relative: paths have different roots"))
    }
    let base_components = path_components_style(base_clean, windows)
    let target_components = path_components_style(target_clean, windows)
    let mutable common = 0
    if base_root_length > 0 then {
        common = 1
    }
    while common < base_components.length() and common < target_components.length() {
        if not path_component_equal(base_components[common], target_components[common], windows) then {
            break
        }
        common += 1
    }
    let mutable out: [string] = []
    let mutable index = common
    while index < base_components.length() {
        out.push("..")
        index += 1
    }
    index = common
    while index < target_components.length() {
        out.push(target_components[index])
        index += 1
    }
    if out.length() == 0 then {
        return Result.ok(value: ".")
    }
    return Result.ok(value: path_join_style(out, windows))
}

function path_relative(base: string, target: string) -> Result<string, Error> {
    return path_relative_style(base, target, path_is_windows_platform())
}

function path_match_from(pattern: string, name: string, pattern_index: integer, name_index: integer, windows: boolean) -> boolean {
    let pattern_length = pattern.length()
    let name_length = name.length()
    if pattern_index >= pattern_length then {
        return name_index >= name_length
    }
    let ch = pattern[pattern_index]
    if ch == '*' and pattern_index + 1 < pattern_length and pattern[pattern_index + 1] == '*' then {
        let mutable next = pattern_index + 2
        while next < pattern_length and pattern[next] == '*' {
            next += 1
        }
        if next < pattern_length and path_is_separator(pattern[next], windows) then {
            if path_match_from(pattern, name, next + 1, name_index, windows) then {
                return true
            }
        }
        let mutable candidate = name_index
        while candidate <= name_length {
            if path_match_from(pattern, name, next, candidate, windows) then {
                return true
            }
            candidate += 1
        }
        return false
    }
    if ch == '*' then {
        let mutable candidate = name_index
        loop {
            if path_match_from(pattern, name, pattern_index + 1, candidate, windows) then {
                return true
            }
            if candidate >= name_length then {
                break
            }
            if path_is_separator(name[candidate], windows) then {
                break
            }
            candidate += 1
        }
        return false
    }
    if name_index >= name_length then {
        return false
    }
    if ch == '?' then {
        if path_is_separator(name[name_index], windows) then {
            return false
        }
        return path_match_from(pattern, name, pattern_index + 1, name_index + 1, windows)
    }
    if ch == '[' then {
        let target = name[name_index] as integer
        if path_is_separator(name[name_index], windows) then {
            return false
        }
        let mutable pos = pattern_index + 1
        let mutable negated = false
        if pos < pattern_length and pattern[pos] == '^' then {
            negated = true
            pos += 1
        }
        let mutable matched = false
        let mutable first = true
        let mutable closed = false
        while pos < pattern_length {
            let c = pattern[pos]
            if c == ']' and not first then {
                closed = true
                pos += 1
                break
            }
            first = false
            let mutable lo = c as integer
            if pos + 2 < pattern_length and pattern[pos + 1] == '-' and pattern[pos + 2] != ']' then {
                let hi = pattern[pos + 2] as integer
                if target >= lo and target <= hi then { matched = true }
                pos += 3
            } else {
                if target == lo then { matched = true }
                pos += 1
            }
        }
        if not closed then { return false }
        if negated then { matched = not matched }
        if not matched then { return false }
        return path_match_from(pattern, name, pos, name_index + 1, windows)
    }
    if path_is_separator(ch, windows) then {
        if not path_is_separator(name[name_index], windows) then {
            return false
        }
        return path_match_from(pattern, name, pattern_index + 1, name_index + 1, windows)
    }
    if ch != name[name_index] then {
        return false
    }
    return path_match_from(pattern, name, pattern_index + 1, name_index + 1, windows)
}

function path_match_style(pattern: string, name: string, windows: boolean) -> boolean {
    return path_match_from(pattern, name, 0, 0, windows)
}

function path_match(pattern: string, name: string) -> boolean {
    return path_match_from(pattern, name, 0, 0, path_is_windows_platform())
}

// Returns the volume name prefix of value: a drive letter and colon such as
// "C:" on Windows, or a UNC prefix such as "\\\\host\\share".  POSIX paths and
// Windows paths without a volume return "".
function path_volume_name_style(value: string, windows: boolean) -> string {
    if not windows then {
        return ""
    }
    let length = value.length()
    if length < 2 then {
        return ""
    }
    if path_is_ascii_letter(value[0]) and value[1] == ':' then {
        return value[from 0 until 2]
    }
    if length < 5 or not path_is_separator(value[0], windows) or not path_is_separator(value[1], windows) then {
        return ""
    }
    if path_is_separator(value[2], windows) or value[2] == '.' then {
        return ""
    }
    let mutable host_end = 2
    while host_end < length and not path_is_separator(value[host_end], windows) {
        host_end += 1
    }
    if host_end >= length then {
        return value[from 0 until host_end]
    }
    let mutable share_start = host_end
    while share_start < length and path_is_separator(value[share_start], windows) {
        share_start += 1
    }
    if share_start >= length then {
        return value[from 0 until host_end]
    }
    let mutable share_end = share_start
    while share_end < length and not path_is_separator(value[share_end], windows) {
        share_end += 1
    }
    if share_end == share_start then {
        return value[from 0 until host_end]
    }
    return value[from 0 until share_end]
}

function path_volume_name(value: string) -> string {
    return path_volume_name_style(value, path_is_windows_platform())
}

// Converts path separators to forward slashes; a no-op on POSIX.
function path_to_slash_style(value: string, windows: boolean) -> string {
    if not windows then {
        return value
    }
    let length = value.length()
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < length {
        let ch = value[index]
        if (ch as integer) == 92 then {
            out.append_char('/')
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    return out.to_string()
}

function path_to_slash(value: string) -> string {
    return path_to_slash_style(value, path_is_windows_platform())
}

// Converts forward slashes to path separators; a no-op on POSIX.
function path_from_slash_style(value: string, windows: boolean) -> string {
    if not windows then {
        return value
    }
    let length = value.length()
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < length {
        let ch = value[index]
        if (ch as integer) == 47 then {
            out.append_char('\\')
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    return out.to_string()
}

function path_from_slash(value: string) -> string {
    return path_from_slash_style(value, path_is_windows_platform())
}

// Reports whether value is a local relative path that stays within the
// directory it is relative to.  Empty, absolute, volume-qualified and
// root-escaping (".."-prefixed after cleaning) paths are not local.
function path_is_local_style(value: string, windows: boolean) -> boolean {
    let length = value.length()
    if length == 0 then {
        return false
    }
    if path_is_absolute_style(value, windows) then {
        return false
    }
    if windows then {
        if path_is_separator(value[0], windows) then {
            return false
        }
        if length >= 2 and path_is_ascii_letter(value[0]) and value[1] == ':' then {
            return false
        }
    }
    let cleaned = path_clean_style(value, windows)
    if cleaned == ".." then {
        return false
    }
    if cleaned.length() >= 3 and cleaned[0] == '.' and cleaned[1] == '.' and path_is_separator(cleaned[2], windows) then {
        return false
    }
    return true
}

function path_is_local(value: string) -> boolean {
    return path_is_local_style(value, path_is_windows_platform())
}

// Splits value immediately after its final separator, returning the
// directory (including the trailing separator, or "") and the file name.
function path_split_style(value: string, windows: boolean) -> (string, string) {
    let length = value.length()
    let mutable index = length - 1
    while index >= 0 {
        if path_is_separator(value[index], windows) then {
            return (value[from 0 until index + 1], value[from index + 1 until length])
        }
        index -= 1
    }
    return ("", value)
}

function path_split(value: string) -> (string, string) {
    return path_split_style(value, path_is_windows_platform())
}
