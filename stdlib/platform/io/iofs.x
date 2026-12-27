// X standard library: filesystem helper operations (module iofs)
//
// Path-based counterparts to the Go io/fs package: path validation, pattern
// globbing, rooted sub-filesystems and compact metadata formatting.  The
// operating-system filesystem module exposes the underlying primitives; this
// module implements the portable policy layer.

module iofs

import errorx
import errors
import filesystem
import path
import strings
import time

record SubFS {
    base: string,
    dir: string,
}

record DirFS {
    root: string,
}

function iofs_valid_path(name: string) -> boolean {
    if name.length() == 0 then {
        return false
    }
    if name == "." then {
        return true
    }
    if strings.starts_with(name, "/") or strings.ends_with(name, "/") then {
        return false
    }
    let parts = strings.split(name, "/")
    let mutable index = 0
    while index < parts.length() {
        let part = parts[index]
        if part.length() == 0 or part == "." or part == ".." then {
            return false
        }
        index += 1
    }
    return true
}

function iofs_meta_char(ch: character) -> boolean {
    return ch == '*' or ch == '?' or ch == '['
}

function iofs_has_meta(pattern: string) -> boolean {
    let mutable index = 0
    while index < pattern.length() {
        if iofs_meta_char(pattern[index]) then {
            return true
        }
        index += 1
    }
    return false
}

function iofs_normalize_slashes(text: string) -> string {
    return strings.replace(text, "\\", "/")
}

function iofs_glob_root(pattern: string) -> string {
    let parts = strings.split(pattern, "/")
    let mutable root = ""
    let mutable absolute = false
    let mutable index = 0
    let mutable stop = false
    while index < parts.length() - 1 and not stop {
        let part = parts[index]
        if iofs_has_meta(part) then {
            stop = true
        } else {
            if part.length() == 0 then {
                if index == 0 then {
                    absolute = true
                }
            } else if root.length() == 0 then {
                root = part
            } else {
                root = root + "/" + part
            }
            index += 1
        }
    }
    if absolute then {
        if root.length() == 0 then {
            return "/"
        }
        return "/" + root
    }
    if root.length() == 0 then {
        return "."
    }
    return root
}

function iofs_match_path(pattern: string, candidate: string) -> boolean {
    return path.match_style(pattern, candidate, false)
}

function iofs_glob(pattern: string) -> Result<[string], Error> {
    let mutable out: [string] = []
    if pattern.length() == 0 then {
        return Result.ok(value: out)
    }
    if not iofs_has_meta(pattern) then {
        if filesystem.exists(pattern) then {
            out.push(pattern)
        }
        return Result.ok(value: out)
    }
    let root = iofs_glob_root(pattern)
    let walked = filesystem.walk(root)
    when walked is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: paths) => {
            let mutable root_slash = root
            if not strings.ends_with(root, "/") then {
                root_slash = root + "/"
            }
            let mutable index = 0
            while index < paths.length() {
                let candidate = iofs_normalize_slashes(paths[index])
                let member = strings.starts_with(candidate, root_slash)
                if member and iofs_match_path(pattern, candidate) then {
                    out.push(candidate)
                }
                index += 1
            }
        }
    }
    filesystem.sort_strings(out)
    return Result.ok(value: out)
}

function iofs_format_file_info(info: FileInfo) -> string {
    let mutable kind = "-"
    if info.is_directory then {
        kind = "d"
    }
    return kind + " size=" + string(info.size)
}

function iofs_format_dir_entry(entry: DirEntry) -> string {
    let mutable suffix = ""
    if entry.is_directory then {
        suffix = "/"
    }
    return entry.name + suffix
}

function iofs_file_info_to_dir_entry(info: FileInfo, name: string) -> DirEntry {
    return DirEntry(
        name: name,
        is_file: info.is_file,
        is_directory: info.is_directory)
}

function iofs_resolve(base: string, name: string) -> Result<string, Error> {
    if not iofs_valid_path(name) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iofs: invalid path " + name))
    }
    if name == "." then {
        return Result.ok(value: base)
    }
    return Result.ok(value: path.join([base, name]))
}

function iofs_sub(base: string, dir: string) -> Result<SubFS, Error> {
    if dir.length() > 0 and not iofs_valid_path(dir) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iofs.sub: invalid directory " + dir))
    }
    let mutable resolved = base
    if dir.length() > 0 and dir != "." then {
        resolved = path.join([base, dir])
    }
    return Result.ok(value: SubFS(base: base, dir: dir))
}

function iofs_sub_path(sub: SubFS, name: string) -> Result<string, Error> {
    let base = path.join([sub.base, sub.dir])
    return iofs_resolve(base, name)
}

function iofs_sub_open(sub: SubFS, name: string, read: boolean = true, write: boolean = false, create: boolean = false, truncate: boolean = false) -> Result<File, Error> {
    let resolved = iofs_sub_path(sub, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.open(target, read: read, write: write, create: create, truncate: truncate)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_sub_read_file(sub: SubFS, name: string) -> Result<Bytes, Error> {
    let resolved = iofs_sub_path(sub, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.read_bytes(target)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_sub_read_dir(sub: SubFS, name: string) -> Result<[DirEntry], Error> {
    let resolved = iofs_sub_path(sub, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.list_directory(target)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_sub_stat(sub: SubFS, name: string) -> Result<FileInfo, Error> {
    let resolved = iofs_sub_path(sub, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.metadata(target)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_dir_fs(root: string) -> DirFS {
    return DirFS(root: root)
}

function iofs_dir_fs_path(fs: DirFS, name: string) -> Result<string, Error> {
    return iofs_resolve(fs.root, name)
}

function iofs_dir_fs_open(fs: DirFS, name: string, read: boolean = true, write: boolean = false, create: boolean = false, truncate: boolean = false) -> Result<File, Error> {
    let resolved = iofs_dir_fs_path(fs, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.open(target, read: read, write: write, create: create, truncate: truncate)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_dir_fs_read_file(fs: DirFS, name: string) -> Result<Bytes, Error> {
    let resolved = iofs_dir_fs_path(fs, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.read_bytes(target)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_dir_fs_read_dir(fs: DirFS, name: string) -> Result<[DirEntry], Error> {
    let resolved = iofs_dir_fs_path(fs, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.list_directory(target)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_dir_fs_stat(fs: DirFS, name: string) -> Result<FileInfo, Error> {
    let resolved = iofs_dir_fs_path(fs, name)
    when resolved is {
        Result.ok(value: target) => {
            return filesystem.metadata(target)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iofs_localize(value: string) -> Result<string, Error> {
    if not iofs_valid_path(value) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iofs.localize: invalid slash-separated path " + value))
    }
    return Result.ok(value: path.from_slash(value))
}

// PathError mirrors io/fs.PathError: an operation, path and underlying error.
record PathError {
    op: string,
    path: string,
    err: Error,
}

function iofs_path_error_new(op: string, path: string, problem: Error) -> PathError {
    return PathError(op: op, path: path, err: problem)
}

function iofs_path_error_error(problem: PathError) -> string {
    return problem.op + " " + problem.path + ": " + problem.err.message
}

function iofs_path_error_unwrap(problem: PathError) -> Error {
    return problem.err
}

// FileMode predicates over the integer mode bits shared with osx.OSX_MODE_*.
function iofs_file_mode_is_dir(mode: integer) -> boolean {
    return (mode & 2147483648) != 0
}

function iofs_file_mode_is_regular(mode: integer) -> boolean {
    return (mode & 2401763328) == 0
}

function iofs_file_mode_perm(mode: integer) -> integer {
    return mode & 511
}

function iofs_file_mode_type(mode: integer) -> integer {
    return mode & 2401763328
}

function iofs_file_mode_string(mode: integer) -> string {
    let mutable out = new_string_builder()
    let flags = "dalTLDpSugct?"
    let mutable has_any = false
    let mutable i = 0
    while i < 13 {
        if (mode & (1 << (31 - i))) != 0 then {
            out.append_char(flags[i])
            has_any = true
        }
        i += 1
    }
    if not has_any then {
        out.append_char('-')
    }
    let rwx = "rwxrwxrwx"
    let mutable j = 0
    while j < 9 {
        if (mode & (1 << (8 - j))) != 0 then {
            out.append_char(rwx[j])
        } else {
            out.append_char('-')
        }
        j += 1
    }
    return out.to_string()
}

function iofs_dir_entry_type(entry: DirEntry) -> integer {
    if entry.is_directory then {
        return 2147483648
    }
    if entry.is_file then {
        return 0
    }
    return 0
}

function iofs_path_error_timeout(problem: PathError) -> boolean {
    return errorx.is_timeout(problem.err)
}

function iofs_file_info_name(info: FileInfo) -> string {
    return info.name_text
}

function iofs_file_info_mode(info: FileInfo) -> integer {
    if info.mode_value != 0 then { return info.mode_value }
    if info.is_directory then { return 2147483648 }
    return 0
}

function iofs_file_info_sys(info: FileInfo) -> integer {
    return info.sys_value
}

function iofs_dir_entry_info(entry: DirEntry) -> (FileInfo, Error) {
    let mutable mode = 0
    if entry.is_directory then { mode = 2147483648 }
    return (FileInfo(
        size: 0,
        is_file: entry.is_file,
        is_directory: entry.is_directory,
        modified: time.instant_from_unix_nanoseconds(0),
        name_text: entry.name,
        mode_value: mode,
        sys_value: 0), errors.new(kind: ErrorKind.other, message: ""))
}

function iofs_dir_entry_info_from(entry: DirEntry, info: FileInfo) -> FileInfo {
    return FileInfo(
        size: info.size,
        is_file: info.is_file,
        is_directory: info.is_directory,
        modified: info.modified,
        name_text: entry.name,
        mode_value: info.mode_value,
        sys_value: info.sys_value)
}
