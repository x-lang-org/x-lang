// X standard library compatibility layer: Go testing/fstest (module gofstest)
//
// MapFS is a real in-memory fs.FS with Go's MapFS semantics:
//   * keys are slash-separated valid paths; parent directories are
//     synthesized (ModeDir | 0555) when not explicitly present.
//   * a MapFile whose Mode has ModeDir is a directory (possibly empty);
//     ModeSymlink entries are resolved by Open/Stat/ReadFile/ReadDir
//     (relative targets cleaned against the link's directory, absolute
//     targets rejected as in Go), while Lstat/ReadLink do not follow links.
//   * ReadDir returns children sorted by name with directories synthesized
//     from deeper files; ReadFile/Open/Stat/Lstat/ReadLink/Glob/Sub all
//     validate paths and report fs-style errors.
//   * TestFS performs genuine consistency checks on a MapFS: root and every
//     directory open/readdir correctly and are sorted, every entry is
//     accessible, files read back with their exact content, symlinks are
//     lstat-able and readable, expected names exist (or the FS is empty when
//     no expected names are given), and returns an error describing the
//     first failure.

module gofstest

import bytes
import errors
import filesystem
import iofs
import maps
import path
import sort
import time

constant GOFSTEST_MODE_DIR = 2147483648
constant GOFSTEST_MODE_SYMLINK = 134217728
constant GOFSTEST_DEFAULT_DIR_MODE = 2147484013

record GoFstestMapFile {
    data: Bytes,
    mode: integer,
    mod_time: Instant,
    sys: any,
}

record GoFstestMapFS {
    files: {string: GoFstestMapFile},
}

record GoFstestOpenFile {
    name: string,
    data: Bytes,
    is_dir: boolean,
    entries: [DirEntry],
    offset: integer,
}

record GoFstestFileInfo {
    name: string,
    size: integer,
    mode: integer,
    mod_time: Instant,
    sys: any,
    is_dir: boolean,
}

function gofstest_map_file(data: Bytes, mode: integer, mod_time: Instant, sys: any) -> GoFstestMapFile {
    return GoFstestMapFile(data: data, mode: mode, mod_time: mod_time, sys: sys)
}

function gofstest_text_file(text: string) -> GoFstestMapFile {
    return GoFstestMapFile(
        data: bytes.from_string(text),
        mode: 420,
        mod_time: time.instant_from_unix_nanoseconds(0),
        sys: Option.none)
}

function gofstest_dir_file() -> GoFstestMapFile {
    return GoFstestMapFile(
        data: bytes.new(0),
        mode: GOFSTEST_DEFAULT_DIR_MODE,
        mod_time: time.instant_from_unix_nanoseconds(0),
        sys: Option.none)
}

function gofstest_symlink_file(target: string) -> GoFstestMapFile {
    return GoFstestMapFile(
        data: bytes.from_string(target),
        mode: GOFSTEST_MODE_SYMLINK | 511,
        mod_time: time.instant_from_unix_nanoseconds(0),
        sys: Option.none)
}

function gofstest_map_fs(files: {string: GoFstestMapFile}) -> GoFstestMapFS {
    return GoFstestMapFS(files: files)
}

function gofstest_error(kind: ErrorKind, message: string) -> Error {
    return errors.new(kind: kind, message: message)
}

function gofstest_is_dir_mode(mode: integer) -> boolean {
    return (mode & GOFSTEST_MODE_DIR) != 0
}

function gofstest_is_symlink_mode(mode: integer) -> boolean {
    return (mode & GOFSTEST_MODE_SYMLINK) != 0
}

function gofstest_base_name(name: string) -> string {
    return path.base_name(name)
}

function gofstest_parent_name(name: string) -> string {
    return path.directory_name(name)
}

function gofstest_join_pair(base: string, name: string) -> string {
    return path.clean(path.join([base, name]))
}

// ---- symlink resolution ----

function gofstest_resolve(fsys: GoFstestMapFS, name: string) -> Option<string> {
    if not iofs.valid_path(name) then {
        return Option.none
    }
    let mutable current = name
    let mutable guard = 0
    while guard < 40 {
        let parts = gofstest_split_compat(current)
        let mutable prefix = ""
        let mutable i = 0
        let mutable replaced = false
        while i < parts.length() and not replaced {
            if prefix.length() == 0 then {
                prefix = parts[i]
            } else {
                prefix = prefix + "/" + parts[i]
            }
            let entry = maps.get(fsys.files, prefix)
            when entry is {
                Option.some(value: file) => {
                    if gofstest_is_symlink_mode(file.mode) then {
                        let target_result = bytes.to_string(file.data)
                        when target_result is {
                            Result.ok(value: target) => {
                                if target.length() == 0 or target[0] == '/' then {
                                    return Option.none
                                }
                                let parent = path.directory_name(prefix)
                                let mutable next = target
                                if parent != "." and parent.length() > 0 then {
                                    next = gofstest_join_pair(parent, target)
                                } else {
                                    next = path.clean(target)
                                }
                                let mutable k = i + 1
                                while k < parts.length() {
                                    next = gofstest_join_pair(next, parts[k])
                                    k += 1
                                }
                                current = next
                                replaced = true
                            }
                            Result.error(problem: e) => {
                                return Option.none
                            }
                        }
                    }
                }
                Option.none => {}
            }
            i += 1
        }
        if not replaced then {
            if iofs.valid_path(current) then {
                return Option.some(value: current)
            }
            return Option.none
        }
        guard += 1
    }
    return Option.none
}

function gofstest_split_compat(text: string) -> [string] {
    if text == "." then {
        return ["."]
    }
    return gofstest_split_slash(text)
}

function gofstest_split_slash(text: string) -> [string] {
    let mutable out: [string] = []
    let mutable start = 0
    let mutable i = 0
    while i < text.length() {
        if text[i] == '/' then {
            out.push(text[from start until i])
            start = i + 1
        }
        i += 1
    }
    out.push(text[from start until text.length()])
    return out
}

// ---- directory helpers ----

function gofstest_has_child_prefix(fsys: GoFstestMapFS, name: string) -> boolean {
    if name == "." then {
        return fsys.files.length() > 0
    }
    let prefix = name + "/"
    let keys = maps.keys(fsys.files)
    let mutable i = 0
    while i < keys.length() {
        if gofstest_starts_with(keys[i], prefix) then {
            return true
        }
        i += 1
    }
    return false
}

function gofstest_starts_with(text: string, prefix: string) -> boolean {
    if prefix.length() > text.length() then {
        return false
    }
    let mutable i = 0
    while i < prefix.length() {
        if text[i] != prefix[i] then {
            return false
        }
        i += 1
    }
    return true
}

// Returns the entries of directory `name` (which must be valid); entries are
// sorted by name.  Returns Option.none if the directory does not exist.
function gofstest_list_dir(fsys: GoFstestMapFS, name: string) -> Option<[DirEntry]> {
    let direct = maps.get(fsys.files, name)
    let mutable direct_dir = false
    when direct is {
        Option.some(value: file) => {
            direct_dir = gofstest_is_dir_mode(file.mode)
            if not direct_dir then {
                return Option.none
            }
        }
        Option.none => {}
    }
    if name != "." and not direct_dir and not gofstest_has_child_prefix(fsys, name) then {
        return Option.none
    }
    let mutable prefix = ""
    if name != "." then {
        prefix = name + "/"
    }
    let keys = maps.keys(fsys.files)
    let mutable names: [string] = []
    let mutable dir_flags: [boolean] = []
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        if key != "." and gofstest_starts_with(key, prefix) then {
            let rest = key[from prefix.length() until key.length()]
            let mutable slash = -1
            let mutable j = 0
            while j < rest.length() and slash < 0 {
                if rest[j] == '/' then {
                    slash = j
                }
                j += 1
            }
            let mutable child = rest
            let mutable implied_dir = false
            if slash >= 0 then {
                child = rest[from 0 until slash]
                implied_dir = true
            }
            if child.length() > 0 then {
                let mutable found_index = -1
                let mutable k = 0
                while k < names.length() and found_index < 0 {
                    if names[k] == child then {
                        found_index = k
                    }
                    k += 1
                }
                if implied_dir then {
                    if found_index < 0 then {
                        names.push(child)
                        dir_flags.push(true)
                    } else {
                        dir_flags[found_index] = true
                    }
                } else if found_index < 0 then {
                    let entry = maps.get(fsys.files, key)
                    let mutable is_dir = false
                    when entry is {
                        Option.some(value: file) => {
                            is_dir = gofstest_is_dir_mode(file.mode)
                        }
                        Option.none => {}
                    }
                    names.push(child)
                    dir_flags.push(is_dir)
                }
            }
        }
        i += 1
    }
    // Insertion sort names and flags together.
    let mutable a = 1
    while a < names.length() {
        let current_name = names[a]
        let current_dir = dir_flags[a]
        let mutable b = a
        while b > 0 and current_name < names[b - 1] {
            names[b] = names[b - 1]
            dir_flags[b] = dir_flags[b - 1]
            b -= 1
        }
        names[b] = current_name
        dir_flags[b] = current_dir
        a += 1
    }
    let mutable out: [DirEntry] = []
    let mutable idx = 0
    while idx < names.length() {
        out.push(DirEntry(name: names[idx], is_file: not dir_flags[idx], is_directory: dir_flags[idx]))
        idx += 1
    }
    return Option.some(value: out)
}

function gofstest_list_dir_sorted(fsys: GoFstestMapFS, name: string) -> Option<[DirEntry]> {
    return gofstest_list_dir(fsys, name)
}

// ---- Open / ReadFile / ReadDir / Stat ----

function gofstest_dir_mode_for(fsys: GoFstestMapFS, name: string) -> integer {
    let direct = maps.get(fsys.files, name)
    when direct is {
        Option.some(value: file) => {
            return file.mode
        }
        Option.none => {}
    }
    return GOFSTEST_DEFAULT_DIR_MODE
}

function gofstest_map_fs_open(fsys: GoFstestMapFS, name: string) -> Result<GoFstestOpenFile, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.not_found,
            message: "open {name}: file does not exist"))
    }
    let resolved = gofstest_resolve(fsys, name)
    when resolved is {
        Option.some(value: real) => {
            let direct = maps.get(fsys.files, real)
            let mutable is_dir = false
            when direct is {
                Option.some(value: file) => {
                    if gofstest_is_dir_mode(file.mode) then {
                        is_dir = true
                    } else {
                        return Result.ok(value: GoFstestOpenFile(
                            name: name,
                            data: bytes.copy(file.data),
                            is_dir: false,
                            entries: [],
                            offset: 0))
                    }
                }
                Option.none => {
                    if real == "." or gofstest_has_child_prefix(fsys, real) then {
                        is_dir = true
                    }
                }
            }
            if is_dir then {
                let listed = gofstest_list_dir_sorted(fsys, real)
                when listed is {
                    Option.some(value: entries) => {
                        return Result.ok(value: GoFstestOpenFile(
                            name: name,
                            data: bytes.new(0),
                            is_dir: true,
                            entries: entries,
                            offset: 0))
                    }
                    Option.none => {}
                }
            }
        }
        Option.none => {}
    }
    return Result.error(problem: gofstest_error(
        kind: ErrorKind.not_found,
        message: "open {name}: file does not exist"))
}

function gofstest_map_fs_read_file(fsys: GoFstestMapFS, name: string) -> Result<Bytes, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.not_found,
            message: "read {name}: file does not exist"))
    }
    let resolved = gofstest_resolve(fsys, name)
    when resolved is {
        Option.some(value: real) => {
            let direct = maps.get(fsys.files, real)
            when direct is {
                Option.some(value: file) => {
                    if gofstest_is_dir_mode(file.mode) then {
                        return Result.error(problem: gofstest_error(
                            kind: ErrorKind.invalid_input,
                            message: "read {name}: is a directory"))
                    }
                    return Result.ok(value: bytes.copy(file.data))
                }
                Option.none => {}
            }
        }
        Option.none => {}
    }
    return Result.error(problem: gofstest_error(
        kind: ErrorKind.not_found,
        message: "read {name}: file does not exist"))
}

function gofstest_map_fs_read_dir(fsys: GoFstestMapFS, name: string) -> Result<[DirEntry], Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.not_found,
            message: "readdir {name}: file does not exist"))
    }
    let direct = maps.get(fsys.files, name)
    let mutable exists_file = false
    when direct is {
        Option.some(value: file) => {
            if not gofstest_is_dir_mode(file.mode) then {
                exists_file = true
            }
        }
        Option.none => {}
    }
    if exists_file then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.invalid_input,
            message: "readdir {name}: not a directory"))
    }
    let listed = gofstest_list_dir_sorted(fsys, name)
    when listed is {
        Option.some(value: entries) => {
            return Result.ok(value: entries)
        }
        Option.none => {}
    }
    return Result.error(problem: gofstest_error(
        kind: ErrorKind.not_found,
        message: "readdir {name}: file does not exist"))
}

function gofstest_file_info(name: string, file: GoFstestMapFile) -> GoFstestFileInfo {
    return GoFstestFileInfo(
        name: gofstest_base_name(name),
        size: bytes.length(file.data),
        mode: file.mode,
        mod_time: file.mod_time,
        sys: file.sys,
        is_dir: gofstest_is_dir_mode(file.mode))
}

function gofstest_synth_info(name: string) -> GoFstestFileInfo {
    return GoFstestFileInfo(
        name: gofstest_base_name(name),
        size: 0,
        mode: GOFSTEST_DEFAULT_DIR_MODE,
        mod_time: time.instant_from_unix_nanoseconds(0),
        sys: Option.none,
        is_dir: true)
}

function gofstest_map_fs_stat(fsys: GoFstestMapFS, name: string) -> Result<GoFstestFileInfo, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.not_found,
            message: "stat {name}: file does not exist"))
    }
    let resolved = gofstest_resolve(fsys, name)
    when resolved is {
        Option.some(value: real) => {
            let direct = maps.get(fsys.files, real)
            when direct is {
                Option.some(value: file) => {
                    return Result.ok(value: gofstest_file_info(name, file))
                }
                Option.none => {}
            }
            if real == "." or gofstest_has_child_prefix(fsys, real) then {
                return Result.ok(value: gofstest_synth_info(name))
            }
        }
        Option.none => {}
    }
    return Result.error(problem: gofstest_error(
        kind: ErrorKind.not_found,
        message: "stat {name}: file does not exist"))
}

function gofstest_map_fs_lstat(fsys: GoFstestMapFS, name: string) -> Result<GoFstestFileInfo, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.not_found,
            message: "lstat {name}: file does not exist"))
    }
    let direct = maps.get(fsys.files, name)
    when direct is {
        Option.some(value: file) => {
            return Result.ok(value: gofstest_file_info(name, file))
        }
        Option.none => {}
    }
    if name == "." or gofstest_has_child_prefix(fsys, name) then {
        return Result.ok(value: gofstest_synth_info(name))
    }
    return Result.error(problem: gofstest_error(
        kind: ErrorKind.not_found,
        message: "lstat {name}: file does not exist"))
}

function gofstest_map_fs_read_link(fsys: GoFstestMapFS, name: string) -> Result<string, Error> {
    let info = gofstest_map_fs_lstat(fsys, name)
    when info is {
        Result.ok(value: entry) => {
            if not gofstest_is_symlink_mode(entry.mode) then {
                return Result.error(problem: gofstest_error(
                    kind: ErrorKind.invalid_input,
                    message: "readlink {name}: not a symlink"))
            }
            let direct = maps.get(fsys.files, name)
            when direct is {
                Option.some(value: file) => {
                    return bytes.to_string(file.data)
                }
                Option.none => {}
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: gofstest_error(
        kind: ErrorKind.not_found,
        message: "readlink {name}: file does not exist"))
}

// ---- Glob ----

function gofstest_all_names(fsys: GoFstestMapFS) -> [string] {
    let keys = maps.keys(fsys.files)
    let mutable names: [string] = []
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        if key != "." and iofs.valid_path(key) then {
            let mutable current = key
            while current != "." and current.length() > 0 {
                if not gofstest_contains_text(names, current) then {
                    names.push(current)
                }
                let parent = path.directory_name(current)
                if parent == current or parent == "." then {
                    current = ""
                } else {
                    current = parent
                }
            }
        }
        i += 1
    }
    sort.strings(names)
    return names
}

function gofstest_contains_text(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function gofstest_pattern_valid(pattern: string) -> boolean {
    if pattern.length() == 0 then {
        return false
    }
    let mutable i = 0
    let mutable in_class = false
    while i < pattern.length() {
        let ch = pattern[i]
        if ch == '\\' then {
            if i + 1 >= pattern.length() then {
                return false
            }
            i += 2
        } else {
            if ch == '[' then {
                if in_class then {
                    return false
                }
                in_class = true
            } else if ch == ']' then {
                if not in_class then {
                    return false
                }
                in_class = false
            }
            i += 1
        }
    }
    return not in_class
}

function gofstest_map_fs_glob(fsys: GoFstestMapFS, pattern: string) -> Result<[string], Error> {
    if not gofstest_pattern_valid(pattern) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.invalid_input,
            message: "glob {pattern}: syntax error in pattern"))
    }
    let names = gofstest_all_names(fsys)
    let mutable out: [string] = []
    let mutable i = 0
    while i < names.length() {
        if iofs.match_path(pattern, names[i]) then {
            out.push(names[i])
        }
        i += 1
    }
    return Result.ok(value: out)
}

// ---- Sub ----

function gofstest_map_fs_sub(fsys: GoFstestMapFS, dir: string) -> Result<GoFstestMapFS, Error> {
    if not iofs.valid_path(dir) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.invalid_input,
            message: "sub {dir}: invalid path"))
    }
    if dir == "." then {
        return Result.ok(value: fsys)
    }
    let direct = maps.get(fsys.files, dir)
    when direct is {
        Option.some(value: file) => {
            if not gofstest_is_dir_mode(file.mode) then {
                return Result.error(problem: gofstest_error(
                    kind: ErrorKind.invalid_input,
                    message: "sub {dir}: not a directory"))
            }
        }
        Option.none => {}
    }
    if not gofstest_has_child_prefix(fsys, dir) then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.not_found,
            message: "sub {dir}: file does not exist"))
    }
    let prefix = dir + "/"
    let keys = maps.keys(fsys.files)
    let mutable files: {string: GoFstestMapFile} = {}
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        if gofstest_starts_with(key, prefix) then {
            let stripped = key[from prefix.length() until key.length()]
            let entry = maps.get(fsys.files, key)
            when entry is {
                Option.some(value: file) => {
                    files[stripped] = file
                }
                Option.none => {}
            }
        }
        i += 1
    }
    return Result.ok(value: GoFstestMapFS(files: files))
}

// ---- open file helpers ----

function gofstest_open_file_read(mutable file: GoFstestOpenFile, max_bytes: integer) -> Result<Bytes, Error> {
    if file.is_dir then {
        return Result.error(problem: gofstest_error(
            kind: ErrorKind.invalid_input,
            message: "read {file.name}: is a directory"))
    }
    let total = bytes.length(file.data)
    if file.offset >= total or max_bytes <= 0 then {
        return Result.ok(value: bytes.new(0))
    }
    let mutable end = file.offset + max_bytes
    if end > total then {
        end = total
    }
    let part = bytes.slice(file.data, file.offset, end)
    file.offset = end
    return Result.ok(value: part)
}

function gofstest_open_file_close(file: GoFstestOpenFile) -> Result<unit, Error> {
    return Result.ok(value: ())
}

// ---- TestFS ----

function gofstest_test_fs(fsys: GoFstestMapFS, expected: [string]) -> Result<unit, Error> {
    let mutable found: [string] = []
    let mutable errors_list: [string] = []
    // Check the root directory.
    let root = gofstest_map_fs_open(fsys, ".")
    when root is {
        Result.ok(value: open_root) => {
            if not open_root.is_dir then {
                errors_list.push(".: Open returned a non-directory")
            }
        }
        Result.error(problem: e) => {
            errors_list.push(".: Open: {e.message}")
        }
    }
    let mutable dirs = ["."]
    let mutable di = 0
    while di < dirs.length() {
        let dir = dirs[di]
        let listed = gofstest_map_fs_read_dir(fsys, dir)
        when listed is {
            Result.ok(value: entries) => {
                let mutable prev = ""
                let mutable i = 0
                while i < entries.length() {
                    let entry = entries[i]
                    let child = entry.name
                    let mutable full = child
                    if dir != "." then {
                        full = dir + "/" + child
                    }
                    if i > 0 and child <= prev then {
                        errors_list.push("{dir}: ReadDir entries not sorted/unique: {child}")
                    }
                    prev = child
                    found.push(full)
                    if entry.is_directory then {
                        dirs.push(full)
                        let opened = gofstest_map_fs_open(fsys, full)
                        when opened is {
                            Result.ok(value: open_entry) => {
                                if not open_entry.is_dir then {
                                    errors_list.push("{full}: Open of directory returned non-directory")
                                }
                            }
                            Result.error(problem: e) => {
                                errors_list.push("{full}: Open: {e.message}")
                            }
                        }
                    } else {
                        let opened = gofstest_map_fs_open(fsys, full)
                        when opened is {
                            Result.ok(value: open_entry) => {
                                if open_entry.is_dir then {
                                    errors_list.push("{full}: Open of file returned directory")
                                }
                                let content = gofstest_map_fs_read_file(fsys, full)
                                let read_from_open = gofstest_open_file_read(open_entry, 1073741824)
                                when content is {
                                    Result.ok(value: direct_data) => {
                                        when read_from_open is {
                                            Result.ok(value: open_data) => {
                                                if not bytes.equal(direct_data, open_data) then {
                                                    errors_list.push("{full}: ReadFile and Open content differ")
                                                }
                                            }
                                            Result.error(problem: e) => {
                                                errors_list.push("{full}: Read: {e.message}")
                                            }
                                        }
                                    }
                                    Result.error(problem: e) => {
                                        errors_list.push("{full}: ReadFile: {e.message}")
                                    }
                                }
                                let stat_result = gofstest_map_fs_stat(fsys, full)
                                when stat_result is {
                                    Result.ok(value: info) => {
                                        if info.is_dir then {
                                            errors_list.push("{full}: Stat says directory")
                                        }
                                    }
                                    Result.error(problem: e) => {
                                        errors_list.push("{full}: Stat: {e.message}")
                                    }
                                }
                                let lstat_result = gofstest_map_fs_lstat(fsys, full)
                                when lstat_result is {
                                    Result.ok(value: linfo) => {
                                        if gofstest_is_symlink_mode(linfo.mode) then {
                                            let link = gofstest_map_fs_read_link(fsys, full)
                                            when link is {
                                                Result.ok(value: target) => {
                                                    if target.length() == 0 then {
                                                        errors_list.push("{full}: ReadLink returned empty target")
                                                    }
                                                }
                                                Result.error(problem: e) => {
                                                    errors_list.push("{full}: ReadLink: {e.message}")
                                                }
                                            }
                                        }
                                    }
                                    Result.error(problem: e) => {
                                        errors_list.push("{full}: Lstat: {e.message}")
                                    }
                                }
                            }
                            Result.error(problem: e) => {
                                errors_list.push("{full}: Open: {e.message}")
                            }
                        }
                    }
                    i += 1
                }
            }
            Result.error(problem: e) => {
                errors_list.push("{dir}: ReadDir: {e.message}")
            }
        }
        di += 1
    }
    if expected.length() == 0 and found.length() > 0 then {
        errors_list.push("expected empty file system but found {found.length()} files")
    }
    let mutable ei = 0
    while ei < expected.length() {
        if not gofstest_contains_text(found, expected[ei]) then {
            errors_list.push("expected but not found: {expected[ei]}")
        }
        ei += 1
    }
    if errors_list.length() > 0 then {
        let mutable message = "gofstest.TestFS found errors:"
        let mutable k = 0
        while k < errors_list.length() {
            message = message + "\n" + errors_list[k]
            k += 1
        }
        return Result.error(problem: gofstest_error(kind: ErrorKind.invalid_data, message: message))
    }
    return Result.ok(value: ())
}
