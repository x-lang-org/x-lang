// X standard library: path mutation helpers (module pathx)
//
// Complements module path with the Rust PathBuf mutation surface: file-name
// and extension replacement (with_extension/set_extension/add_extension),
// with_file_name/set_file_name and trailing-separator helpers.  Both '/'
// (code 47) and '\\' (code 92) are recognised as separators so the helpers
// behave consistently across platforms.

module pathx

function pathx_is_sep(ch: character) -> boolean {
    let code = ch as integer
    return code == 47 or code == 92
}

function pathx_last_sep_index(path: string) -> integer {
    let n = path.length()
    let mutable i = n - 1
    while i >= 0 {
        if pathx_is_sep(path[i]) then { return i }
        i = i - 1
    }
    return -1
}

function pathx_file_name(path: string) -> string {
    let n = path.length()
    if n == 0 then { return "" }
    let mutable end = n
    while end > 1 and pathx_is_sep(path[end - 1]) {
        end = end - 1
    }
    let sep = pathx_last_sep_index(path[from 0 until end])
    if sep < 0 then { return path[from 0 until end] }
    return path[from sep + 1 until end]
}

function pathx_parent_part(path: string) -> string {
    let n = path.length()
    if n == 0 then { return "" }
    let mutable end = n
    while end > 1 and pathx_is_sep(path[end - 1]) {
        end = end - 1
    }
    let sep = pathx_last_sep_index(path[from 0 until end])
    if sep < 0 then { return "" }
    return path[from 0 until sep + 1]
}

function pathx_with_file_name(path: string, name: string) -> string {
    let parent = pathx_parent_part(path)
    return parent + name
}

function pathx_set_file_name(path: string, name: string) -> string {
    return pathx_with_file_name(path, name)
}

function pathx_without_extension(path: string) -> string {
    let parent = pathx_parent_part(path)
    let name = pathx_file_name(path)
    let n = name.length()
    let mutable dot = -1
    let mutable i = n - 1
    while i > 0 {
        if name[i] == '.' then {
            dot = i
            i = 0
        } else {
            i = i - 1
        }
    }
    if dot <= 0 then { return path }
    return parent + name[from 0 until dot]
}

function pathx_with_extension(path: string, extension: string) -> string {
    let base = pathx_without_extension(path)
    if extension == "" then { return base }
    if extension[0] == '.' then { return base + extension }
    return base + "." + extension
}

function pathx_set_extension(path: string, extension: string) -> string {
    return pathx_with_extension(path, extension)
}

function pathx_add_extension(path: string, extension: string) -> string {
    let base = pathx_without_extension(path)
    let ext = pathx_with_extension(path, extension)
    let name = pathx_file_name(path)
    let parent = pathx_parent_part(path)
    if extension == "" then { return path }
    if extension[0] == '.' then { return path + extension }
    return path + "." + extension
}

function pathx_with_added_extension(path: string, extension: string) -> string {
    return pathx_add_extension(path, extension)
}

function pathx_has_trailing_sep(path: string) -> boolean {
    let n = path.length()
    if n == 0 then { return false }
    return pathx_is_sep(path[n - 1])
}

// Trailing-separator helpers use the portable '/' separator on every
// platform (the documented pathx contract; pathx_is_sep still recognizes
// both '/' and '\\' on input).
function pathx_push_trailing_sep(value: string) -> string {
    if value == "" then { return "" }
    if pathx_has_trailing_sep(value) then { return value }
    return value + "/"
}

function pathx_pop_trailing_sep(value: string) -> string {
    let n = value.length()
    if n == 0 then { return value }
    if pathx_has_trailing_sep(value) then {
        if n == 1 then { return "/" }
        return value[from 0 until n - 1]
    }
    return value
}

function pathx_set_trailing_sep(path: string, trailing: boolean) -> string {
    if trailing then { return pathx_push_trailing_sep(path) }
    return pathx_pop_trailing_sep(path)
}

function pathx_with_trailing_sep(path: string) -> string {
    return pathx_push_trailing_sep(path)
}

function pathx_reserve(path: string) -> string {
    let ignored = path
    return path
}
