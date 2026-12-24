// X standard library: testing/fstest counterparts (module fstest)
//
// MapFS is an in-memory map-backed filesystem following the slash-separated,
// no-dot-segment fs.ValidPath rules, with implied directories, symlinks,
// Stat/Lstat/ReadDir/ReadFile/ReadLink/Glob/Sub and TestFS consistency checks.

module fstest

import bytes
import errors
import filesystem
import iofs
import lists
import maps
import sort
import strings
import time

constant FSTEST_MODE_DIR = 2147483648
constant FSTEST_MODE_SYMLINK = 134217728
constant FSTEST_MODE_PERM = 511

record MapFile {
    data: Bytes,
    mode: integer,
    mod_time: DateTime,
    sys: any,
}

record MapFS {
    files: {string: MapFile},
}

record MapFileInfo {
    name: string,
    size: integer,
    mode: integer,
    mod_time: DateTime,
    is_dir: boolean,
    sys: any,
}

record MapFileHandle {
    name: string,
    data: Bytes,
    mode: integer,
    mod_time: DateTime,
    is_dir: boolean,
    sys: any,
    offset: integer,
    entries: [DirEntry],
}

function fstest_zero_time() -> DateTime {
    return DateTime(year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0, nanosecond: 0, offset_seconds: 0)
}

function fstest_map_file(data: Bytes, mode: integer = 420, mod_time: DateTime = fstest_zero_time(), sys: any = 0) -> MapFile {
    return MapFile(data: data, mode: mode, mod_time: mod_time, sys: sys)
}

function fstest_new_map_fs() -> MapFS {
    let mutable files: {string: MapFile} = {}
    return MapFS(files: files)
}

function fstest_put(mutable fs: MapFS, name: string, file: MapFile) {
    fs.files[name] = file
}

function fstest_map_fs(entries: [(string, MapFile)]) -> MapFS {
    let mutable files: {string: MapFile} = {}
    let mutable index = 0
    while index < entries.length() {
        let (name, file) = entries[index]
        files[name] = file
        index += 1
    }
    return MapFS(files: files)
}

function fstest_path_error(op: string, name: string, kind: ErrorKind, message: string) -> Error {
    return errors.new(
        kind: kind,
        message: op + " " + name + ": " + message)
}

function fstest_has_meta(pattern: string) -> boolean {
    let mutable index = 0
    while index < pattern.length() {
        let ch = pattern[index]
        if ch == '*' or ch == '?' then {
            return true
        }
        index += 1
    }
    return false
}

function fstest_base_name(name: string) -> string {
    if name == "." or name == "" then {
        return "."
    }
    let mutable end = name.length()
    while end > 0 and name[end - 1] == '/' {
        end -= 1
    }
    let mutable start = end
    while start > 0 and name[start - 1] != '/' {
        start -= 1
    }
    return fstest_slice_text(name, start, end)
}

function fstest_slice_text(text: string, start: integer, end: integer) -> string {
    let mutable out = new_string_builder()
    let mutable index = start
    while index < end and index < text.length() {
        out.append_char(text[index])
        index += 1
    }
    return out.to_string()
}

function fstest_parent_name(name: string) -> string {
    if name == "." or name == "" then {
        return "."
    }
    let mutable cut = -1
    let mutable index = 0
    while index < name.length() {
        if name[index] == '/' then {
            cut = index
        }
        index += 1
    }
    if cut < 0 then {
        return "."
    }
    if cut == 0 then {
        return "/"
    }
    return fstest_slice_text(name, 0, cut)
}

function fstest_join(dir: string, elem: string) -> string {
    if dir == "." or dir == "" then {
        return elem
    }
    return dir + "/" + elem
}

function fstest_is_dir_entry(file: MapFile) -> boolean {
    return (file.mode & FSTEST_MODE_DIR) != 0
}

function fstest_is_symlink_entry(file: MapFile) -> boolean {
    return (file.mode & 2147483648) == 0 and (file.mode & FSTEST_MODE_SYMLINK) != 0
}

function fstest_has_children(fs: MapFS, name: string) -> boolean {
    if name == "." then {
        return maps.length(fs.files) > 0
    }
    let prefix = name + "/"
    let names = maps.keys(fs.files)
    let mutable index = 0
    while index < names.length() {
        if strings.starts_with(names[index], prefix) then {
            return true
        }
        index += 1
    }
    return false
}

function fstest_resolve_symlinks(fs: MapFS, name: string, depth: integer) -> Option<string> {
    if depth > 40 then {
        return Option.none
    }
    if not iofs.valid_path(name) then {
        return Option.none
    }
    if name == "." then {
        return Option.some(value: ".")
    }
    // Resolve the parent directory first so symlinked parents are followed.
    let parent = fstest_parent_name(name)
    let base = fstest_base_name(name)
    let mutable real_parent = parent
    if parent != "." and parent != "/" then {
        when fstest_resolve_symlinks(fs, parent, depth + 1) is {
            Option.some(value: resolved_parent) => { real_parent = resolved_parent }
            Option.none => { return Option.none }
        }
    }
    let candidate = fstest_join(real_parent, base)
    if candidate in fs.files then {
        let file = fs.files[candidate]
        if fstest_is_symlink_entry(file) then {
            let target = bytes.to_string(file.data)
            when target is {
                Result.error(problem: ignored) => { return Option.none }
                Result.ok(value: link_text) => {
                    let mutable target_path = ""
                    if strings.starts_with(link_text, "/") then {
                        target_path = fstest_slice_text(link_text, 1, link_text.length())
                    } else {
                        target_path = fstest_join(real_parent, link_text)
                    }
                    let cleaned = iofs_norm_path(target_path)
                    return fstest_resolve_symlinks(fs, cleaned, depth + 1)
                }
            }
        }
        return Option.some(value: candidate)
    }
    if fstest_has_children(fs, candidate) then {
        return Option.some(value: candidate)
    }
    return Option.none
}

// Normalizes an already-valid relative slash path with "." and ".." segments.
function iofs_norm_path(input: string) -> string {
    let parts = strings.split(input, "/")
    let mutable stack: [string] = []
    let mutable index = 0
    while index < parts.length() {
        let part = parts[index]
        if part == "" or part == "." then {
            // skip
        } else if part == ".." then {
            if stack.length() > 0 then {
                let mutable ignored = ""
                when lists.pop(stack) is {
                    Option.some(value: popped) => { ignored = popped }
                    Option.none => { }
                }
            }
        } else {
            stack.push(part)
        }
        index += 1
    }
    if stack.length() == 0 then {
        return "."
    }
    return strings.join(stack, "/")
}

function fstest_lstat_info(fs: MapFS, name: string) -> Result<MapFileInfo, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: fstest_path_error("lstat", name, ErrorKind.not_found, "file does not exist"))
    }
    if name == "." then {
        return Result.ok(value: MapFileInfo(
            name: ".",
            size: 0,
            mode: FSTEST_MODE_DIR + 365,
            mod_time: fstest_zero_time(),
            is_dir: true,
            sys: 0))
    }
    let parent = fstest_parent_name(name)
    let base = fstest_base_name(name)
    let mutable real_parent = parent
    if parent != "." and parent != "/" then {
        when fstest_resolve_symlinks(fs, parent, 0) is {
            Option.some(value: resolved) => { real_parent = resolved }
            Option.none => {
                return Result.error(problem: fstest_path_error("lstat", name, ErrorKind.not_found, "file does not exist"))
            }
        }
    }
    let real_name = fstest_join(real_parent, base)
    if real_name in fs.files then {
        let file = fs.files[real_name]
        return Result.ok(value: MapFileInfo(
            name: base,
            size: bytes.length(file.data),
            mode: file.mode,
            mod_time: file.mod_time,
            is_dir: fstest_is_dir_entry(file),
            sys: file.sys))
    }
    if fstest_has_children(fs, real_name) then {
        return Result.ok(value: MapFileInfo(
            name: base,
            size: 0,
            mode: FSTEST_MODE_DIR + 365,
            mod_time: fstest_zero_time(),
            is_dir: true,
            sys: 0))
    }
    return Result.error(problem: fstest_path_error("lstat", name, ErrorKind.not_found, "file does not exist"))
}

function fstest_stat(fs: MapFS, name: string) -> Result<MapFileInfo, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: fstest_path_error("stat", name, ErrorKind.not_found, "file does not exist"))
    }
    when fstest_resolve_symlinks(fs, name, 0) is {
        Option.none => {
            return Result.error(problem: fstest_path_error("stat", name, ErrorKind.not_found, "file does not exist"))
        }
        Option.some(value: resolved) => {
            let info = fstest_lstat_info(fs, resolved)
            when info is {
                Result.ok(value: found) => {
                    let mutable real_info = found
                    if real_info.name == base_name_check(resolved) then {
                        // keep
                    }
                    return Result.ok(value: MapFileInfo(
                        name: fstest_base_name(name),
                        size: real_info.size,
                        mode: real_info.mode,
                        mod_time: real_info.mod_time,
                        is_dir: real_info.is_dir,
                        sys: real_info.sys))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

function base_name_check(name: string) -> string {
    return fstest_base_name(name)
}

function fstest_lstat(fs: MapFS, name: string) -> Result<MapFileInfo, Error> {
    let result = fstest_lstat_info(fs, name)
    when result is {
        Result.ok(value: info) => {
            return Result.ok(value: MapFileInfo(
                name: fstest_base_name(name),
                size: info.size,
                mode: info.mode,
                mod_time: info.mod_time,
                is_dir: info.is_dir,
                sys: info.sys))
        }
        Result.error(problem: e) => {
            return Result.error(problem: fstest_path_error("lstat", name, e.kind, e.message))
        }
    }
}

function fstest_read_link(fs: MapFS, name: string) -> Result<string, Error> {
    let info = fstest_lstat_info(fs, name)
    when info is {
        Result.error(problem: e) => {
            return Result.error(problem: fstest_path_error("readlink", name, e.kind, e.message))
        }
        Result.ok(value: found) => {
            if (found.mode & FSTEST_MODE_SYMLINK) == 0 then {
                return Result.error(problem: fstest_path_error("readlink", name, ErrorKind.invalid_input, "not a symlink"))
            }
            if not (name in fs.files) then {
                return Result.error(problem: fstest_path_error("readlink", name, ErrorKind.invalid_input, "not a symlink"))
            }
            return bytes.to_string(fs.files[name].data)
        }
    }
}

function fstest_entry_less(a: DirEntry, b: DirEntry) -> boolean {
    return strings.compare(a.name, b.name) < 0
}

function fstest_read_dir(fs: MapFS, name: string) -> Result<[DirEntry], Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: fstest_path_error("readdir", name, ErrorKind.not_found, "file does not exist"))
    }
    if name != "." then {
        let info = fstest_lstat_info(fs, name)
        when info is {
            Result.error(problem: e) => {
                return Result.error(problem: fstest_path_error("readdir", name, e.kind, e.message))
            }
            Result.ok(value: found) => {
                if not found.is_dir then {
                    return Result.error(problem: fstest_path_error("readdir", name, ErrorKind.invalid_input, "not a directory"))
                }
            }
        }
    }
    let mutable resolved_name = name
    when fstest_resolve_symlinks(fs, name, 0) is {
        Option.some(value: resolved) => { resolved_name = resolved }
        Option.none => {
            return Result.error(problem: fstest_path_error("readdir", name, ErrorKind.not_found, "file does not exist"))
        }
    }
    let mutable prefix = resolved_name + "/"
    if resolved_name == "." then {
        prefix = ""
    }
    let mutable names: [string] = []
    let names_all = maps.keys(fs.files)
    let mutable index = 0
    while index < names_all.length() {
        let key = names_all[index]
        if strings.starts_with(key, prefix) and key.length() > prefix.length() then {
            let rest = fstest_slice_text(key, prefix.length(), key.length())
            let slash = strings.index_char(rest, '/')
            let mutable child = rest
            when slash is {
                Option.some(value: cut) => { child = fstest_slice_text(rest, 0, cut) }
                Option.none => { }
            }
            let mutable present = false
            let mutable j = 0
            while j < names.length() {
                if names[j] == child then { present = true }
                j += 1
            }
            if not present then {
                names.push(child)
            }
        }
        index += 1
    }
    sort.strings(names)
    let mutable entries: [DirEntry] = []
    index = 0
    while index < names.length() {
        let child = names[index]
        let child_path = fstest_join(resolved_name, child)
        let mutable is_dir = fstest_has_children(fs, child_path)
        let mutable is_file = false
        if child_path in fs.files then {
            let file = fs.files[child_path]
            if fstest_is_dir_entry(file) then {
                is_dir = true
            } else {
                is_file = true
            }
        } else if is_dir then {
            is_file = false
        }
        entries.push(DirEntry(name: child, is_file: is_file, is_directory: is_dir))
        index += 1
    }
    return Result.ok(value: entries)
}

function fstest_read_file(fs: MapFS, name: string) -> Result<Bytes, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: fstest_path_error("open", name, ErrorKind.not_found, "file does not exist"))
    }
    when fstest_resolve_symlinks(fs, name, 0) is {
        Option.none => {
            return Result.error(problem: fstest_path_error("open", name, ErrorKind.not_found, "file does not exist"))
        }
        Option.some(value: resolved) => {
            if resolved in fs.files then {
                let file = fs.files[resolved]
                if fstest_is_dir_entry(file) then {
                    return Result.error(problem: fstest_path_error("read", name, ErrorKind.invalid_input, "is a directory"))
                }
                return Result.ok(value: bytes.copy(file.data))
            }
            if fstest_has_children(fs, resolved) then {
                return Result.error(problem: fstest_path_error("read", name, ErrorKind.invalid_input, "is a directory"))
            }
            return Result.error(problem: fstest_path_error("open", name, ErrorKind.not_found, "file does not exist"))
        }
    }
}

function fstest_open(fs: MapFS, name: string) -> Result<MapFileHandle, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: fstest_path_error("open", name, ErrorKind.not_found, "file does not exist"))
    }
    when fstest_resolve_symlinks(fs, name, 0) is {
        Option.none => {
            return Result.error(problem: fstest_path_error("open", name, ErrorKind.not_found, "file does not exist"))
        }
        Option.some(value: resolved) => {
            let mutable long_name = fstest_base_name(name)
            if name == "." then {
                long_name = "."
            }
            if resolved in fs.files then {
                let file = fs.files[resolved]
                if fstest_is_dir_entry(file) then {
                    let entries = fstest_read_dir(fs, resolved)
                    when entries is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: list) => {
                            return Result.ok(value: MapFileHandle(
                                name: long_name,
                                data: bytes.new(),
                                mode: file.mode,
                                mod_time: file.mod_time,
                                is_dir: true,
                                sys: file.sys,
                                offset: 0,
                                entries: list))
                        }
                    }
                }
                return Result.ok(value: MapFileHandle(
                    name: long_name,
                    data: file.data,
                    mode: file.mode,
                    mod_time: file.mod_time,
                    is_dir: false,
                    sys: file.sys,
                    offset: 0,
                    entries: []))
            }
            if fstest_has_children(fs, resolved) then {
                let entries = fstest_read_dir(fs, resolved)
                when entries is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: list) => {
                        return Result.ok(value: MapFileHandle(
                            name: long_name,
                            data: bytes.new(),
                            mode: FSTEST_MODE_DIR + 365,
                            mod_time: fstest_zero_time(),
                            is_dir: true,
                            sys: 0,
                            offset: 0,
                            entries: list))
                    }
                }
            }
            return Result.error(problem: fstest_path_error("open", name, ErrorKind.not_found, "file does not exist"))
        }
    }
}

function fstest_handle_read(mutable handle: MapFileHandle, max_bytes: integer) -> Result<Bytes, Error> {
    if handle.is_dir then {
        return Result.error(problem: fstest_path_error("read", handle.name, ErrorKind.invalid_input, "is a directory"))
    }
    if max_bytes < 0 then {
        return Result.error(problem: fstest_path_error("read", handle.name, ErrorKind.invalid_input, "negative max_bytes"))
    }
    if handle.offset >= bytes.length(handle.data) then {
        return Result.ok(value: bytes.new())
    }
    let remaining = bytes.length(handle.data) - handle.offset
    let mutable take = remaining
    if max_bytes < remaining then {
        take = max_bytes
    }
    let chunk = bytes.slice(handle.data, handle.offset, handle.offset + take)
    handle.offset += take
    return Result.ok(value: chunk)
}

function fstest_handle_read_at(handle: MapFileHandle, offset: integer, count: integer) -> Result<Bytes, Error> {
    if handle.is_dir then {
        return Result.error(problem: fstest_path_error("read", handle.name, ErrorKind.invalid_input, "is a directory"))
    }
    if offset < 0 or offset > bytes.length(handle.data) then {
        return Result.error(problem: fstest_path_error("readat", handle.name, ErrorKind.out_of_range, "offset out of range"))
    }
    if count < 0 then {
        return Result.error(problem: fstest_path_error("readat", handle.name, ErrorKind.invalid_input, "negative count"))
    }
    let remaining = bytes.length(handle.data) - offset
    let mutable take = remaining
    if count < remaining then {
        take = count
    }
    return Result.ok(value: bytes.slice(handle.data, offset, offset + take))
}

function fstest_handle_seek(mutable handle: MapFileHandle, offset: integer, whence: integer) -> Result<integer, Error> {
    let mutable target = offset
    if whence == 1 then {
        target += handle.offset
    } else if whence == 2 then {
        target += bytes.length(handle.data)
    }
    if target < 0 or target > bytes.length(handle.data) then {
        return Result.error(problem: fstest_path_error("seek", handle.name, ErrorKind.invalid_input, "invalid offset"))
    }
    handle.offset = target
    return Result.ok(value: target)
}

function fstest_handle_stat(handle: MapFileHandle) -> MapFileInfo {
    return MapFileInfo(
        name: handle.name,
        size: bytes.length(handle.data),
        mode: handle.mode,
        mod_time: handle.mod_time,
        is_dir: handle.is_dir,
        sys: handle.sys)
}

function fstest_handle_read_dir(handle: MapFileHandle) -> Result<[DirEntry], Error> {
    if not handle.is_dir then {
        return Result.error(problem: fstest_path_error("readdir", handle.name, ErrorKind.invalid_input, "not a directory"))
    }
    return Result.ok(value: handle.entries)
}

function fstest_glob(fs: MapFS, pattern: string) -> Result<[string], Error> {
    let mutable names: [string] = []
    let keys = maps.keys(fs.files)
    let mutable index = 0
    while index < keys.length() {
        let key = keys[index]
        if not fstest_has_meta(pattern) then {
            if key == pattern then { names.push(key) }
        } else if path_match_compat(pattern, key) then {
            names.push(key)
        }
        index += 1
    }
    // Include implied directories when the pattern has meta characters.
    if fstest_has_meta(pattern) then {
        let mutable i = 0
        while i < keys.length() {
            let key = keys[i]
            let mutable scan = 0
            while scan < key.length() {
                if key[scan] == '/' then {
                    let dir = fstest_slice_text(key, 0, scan)
                    if path_match_compat(pattern, dir) then {
                        let mutable present = false
                        let mutable j = 0
                        while j < names.length() {
                            if names[j] == dir then { present = true }
                            j += 1
                        }
                        if not present then { names.push(dir) }
                    }
                }
                scan += 1
            }
            i += 1
        }
    }
    sort.strings(names)
    return Result.ok(value: names)
}

function path_match_compat(pattern: string, name: string) -> boolean {
    // Match path segments independently so '*' does not cross '/'.
    let pattern_parts = strings.split(pattern, "/")
    let name_parts = strings.split(name, "/")
    if pattern_parts.length() != name_parts.length() then {
        return false
    }
    let mutable index = 0
    while index < pattern_parts.length() {
        if not segment_match(pattern_parts[index], name_parts[index]) then {
            return false
        }
        index += 1
    }
    return true
}

function segment_match(pattern: string, name: string) -> boolean {
    let mutable p = 0
    let mutable n = 0
    let mutable star_p = -1
    let mutable star_n = 0
    while n < name.length() {
        if p < pattern.length() and (pattern[p] == '?' or pattern[p] == name[n]) then {
            p += 1
            n += 1
        } else if p < pattern.length() and pattern[p] == '*' then {
            star_p = p
            star_n = n
            p += 1
        } else if star_p >= 0 then {
            p = star_p + 1
            star_n += 1
            n = star_n
        } else {
            return false
        }
    }
    while p < pattern.length() and pattern[p] == '*' {
        p += 1
    }
    return p == pattern.length()
}

function fstest_sub(fs: MapFS, dir: string) -> Result<MapFS, Error> {
    if not iofs.valid_path(dir) then {
        return Result.error(problem: fstest_path_error("sub", dir, ErrorKind.invalid_input, "invalid path"))
    }
    let mutable files: {string: MapFile} = {}
    if dir != "." then {
        let prefix = dir + "/"
        let keys = maps.keys(fs.files)
        let mutable index = 0
        while index < keys.length() {
            let key = keys[index]
            if strings.starts_with(key, prefix) then {
                let rest = fstest_slice_text(key, prefix.length(), key.length())
                if rest.length() > 0 then {
                    files[rest] = fs.files[key]
                }
            }
            index += 1
        }
    } else {
        let keys = maps.keys(fs.files)
        let mutable index = 0
        while index < keys.length() {
            files[keys[index]] = fs.files[keys[index]]
            index += 1
        }
    }
    return Result.ok(value: MapFS(files: files))
}

function fstest_test_fs(fs: MapFS, expected: [string] = []) -> Result<unit, Error> {
    let keys = maps.keys(fs.files)
    let mutable index = 0
    while index < keys.length() {
        let name = keys[index]
        if not iofs.valid_path(name) then {
            return Result.error(problem: fstest_path_error("testfs", name, ErrorKind.invalid_input, "invalid path in MapFS"))
        }
        let stat = fstest_stat(fs, name)
        when stat is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: info) => {
                if info.is_dir then {
                    when fstest_read_dir(fs, name) is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: entries) => {
                            let mutable j = 0
                            while j < entries.length() {
                                let child = fstest_join(name, entries[j].name)
                                when fstest_stat(fs, child) is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: _) => { }
                                }
                                j += 1
                            }
                        }
                    }
                } else if (info.mode & FSTEST_MODE_SYMLINK) != 0 then {
                    when fstest_read_link(fs, name) is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: _) => { }
                    }
                } else {
                    when fstest_read_file(fs, name) is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: _) => { }
                    }
                }
            }
        }
        index += 1
    }
    index = 0
    while index < expected.length() {
        let name = expected[index]
        when fstest_stat(fs, name) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        index += 1
    }
    return Result.ok(value: ())
}

function fstest_handle_close(handle: MapFileHandle) -> Result<unit, Error> {
    return Result.ok(value: ())
}
