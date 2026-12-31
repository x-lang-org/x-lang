// X standard library: additional operating-system helpers (module osx)
//
// Complements the os module with environment expansion, platform user
// directories, rooted filesystem views (os.Root analogue), positional file
// I/O and error classification helpers.

module osx

import bytes
import context
import errorx
import errors
import filesystem
import iofs
import io
import os
import path
import signal
import strings
import time

constant OSX_SEEK_SET = 0
constant OSX_SEEK_CUR = 1
constant OSX_SEEK_END = 2

record Root {
    name: string,
    closed: [boolean],
}

function osx_dev_null() -> string {
    if os.is_windows() then {
        return "NUL"
    }
    return "/dev/null"
}

function osx_hostname() -> Result<string, Error> {
    let runtime_name = osx_hostname_runtime()
    when runtime_name is {
        Result.ok(value: name) => {
            if name.length() > 0 then {
                return Result.ok(value: name)
            }
        }
        Result.error(problem: ignored) => { }
    }
    when os.environment("COMPUTERNAME") is {
        Option.some(value: name) => {
            if name.length() > 0 then {
                return Result.ok(value: name)
            }
        }
        Option.none => { }
    }
    when os.environment("HOSTNAME") is {
        Option.some(value: name) => {
            if name.length() > 0 then {
                return Result.ok(value: name)
            }
        }
        Option.none => { }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "osx.hostname: host name is not available"))
}

function osx_user_home_dir() -> Result<string, Error> {
    when os.home_directory() is {
        Option.some(value: home) => {
            return Result.ok(value: home)
        }
        Option.none => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.not_found,
                message: "osx.user_home_dir: home directory is not set"))
        }
    }
}

function osx_user_cache_dir() -> Result<string, Error> {
    if os.is_windows() then {
        when os.environment("LOCALAPPDATA") is {
            Option.some(value: value) => {
                if value.length() > 0 then {
                    return Result.ok(value: value)
                }
            }
            Option.none => { }
        }
    } else {
        when os.environment("XDG_CACHE_HOME") is {
            Option.some(value: value) => {
                if value.length() > 0 then {
                    return Result.ok(value: value)
                }
            }
            Option.none => { }
        }
    }
    let home = osx_user_home_dir()
    when home is {
        Result.ok(value: directory) => {
            if os.is_windows() then {
                return Result.ok(value: path.join([directory, "AppData", "Local"]))
            }
            if os.platform().name == "macos" then {
                return Result.ok(value: path.join([directory, "Library", "Caches"]))
            }
            return Result.ok(value: path.join([directory, ".cache"]))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_user_config_dir() -> Result<string, Error> {
    if os.is_windows() then {
        when os.environment("APPDATA") is {
            Option.some(value: value) => {
                if value.length() > 0 then {
                    return Result.ok(value: value)
                }
            }
            Option.none => { }
        }
    } else {
        when os.environment("XDG_CONFIG_HOME") is {
            Option.some(value: value) => {
                if value.length() > 0 then {
                    return Result.ok(value: value)
                }
            }
            Option.none => { }
        }
    }
    let home = osx_user_home_dir()
    when home is {
        Result.ok(value: directory) => {
            if os.is_windows() then {
                return Result.ok(value: path.join([directory, "AppData", "Roaming"]))
            }
            if os.platform().name == "macos" then {
                return Result.ok(value: path.join([directory, "Library", "Application Support"]))
            }
            return Result.ok(value: path.join([directory, ".config"]))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_expand(text: string, mapping: function(string) -> string) -> string {
    let length = text.length()
    let mutable out = ""
    let mutable index = 0
    while index < length {
        if text[index] != '$' then {
            out = out + text[from index until index + 1]
            index += 1
        } else {
            let mutable name = ""
            let mutable next = index + 1
            if next < length and text[next] == '{' then {
                next += 1
                let start = next
                let mutable closed = false
                while next < length and not closed {
                    if text[next] == '}' then {
                        closed = true
                    } else {
                        next += 1
                    }
                }
                if closed then {
                    name = text[from start until next]
                    next += 1
                } else {
                    out = out + "$"
                    next = index + 1
                }
            } else {
                let start = next
                while next < length and (osx_is_name_char(text[next])) {
                    next += 1
                }
                if next > start then {
                    name = text[from start until next]
                } else {
                    out = out + "$"
                    next = index + 1
                }
            }
            if name.length() > 0 then {
                out = out + mapping(name)
            }
            index = next
        }
    }
    return out
}

function osx_is_name_char(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95
}

function osx_expand_env(text: string) -> string {
    let lookup = function (name: string) -> string {
        return errors.option_or(os.environment(name), "")
    }
    return osx_expand(text, lookup)
}

function osx_is_not_exist(problem: Error) -> boolean {
    when problem.kind is {
        ErrorKind.not_found => { return true }
        ErrorKind.permission_denied => { return false }
        ErrorKind.already_exists => { return false }
        ErrorKind.invalid_input => { return false }
        ErrorKind.invalid_data => { return false }
        ErrorKind.out_of_range => { return false }
        ErrorKind.unsupported => { return false }
        ErrorKind.interrupted => { return false }
        ErrorKind.would_block => { return false }
        ErrorKind.io_failure => { return false }
        ErrorKind.invalid_state => { return false }
        ErrorKind.other => { return false }
    }
}

function osx_is_exist(problem: Error) -> boolean {
    when problem.kind is {
        ErrorKind.already_exists => { return true }
        ErrorKind.not_found => { return false }
        ErrorKind.permission_denied => { return false }
        ErrorKind.invalid_input => { return false }
        ErrorKind.invalid_data => { return false }
        ErrorKind.out_of_range => { return false }
        ErrorKind.unsupported => { return false }
        ErrorKind.interrupted => { return false }
        ErrorKind.would_block => { return false }
        ErrorKind.io_failure => { return false }
        ErrorKind.invalid_state => { return false }
        ErrorKind.other => { return false }
    }
}

function osx_is_permission(problem: Error) -> boolean {
    when problem.kind is {
        ErrorKind.permission_denied => { return true }
        ErrorKind.not_found => { return false }
        ErrorKind.already_exists => { return false }
        ErrorKind.invalid_input => { return false }
        ErrorKind.invalid_data => { return false }
        ErrorKind.out_of_range => { return false }
        ErrorKind.unsupported => { return false }
        ErrorKind.interrupted => { return false }
        ErrorKind.would_block => { return false }
        ErrorKind.io_failure => { return false }
        ErrorKind.invalid_state => { return false }
        ErrorKind.other => { return false }
    }
}

function osx_new_file(handle: integer) -> File {
    return File(handle: handle)
}

function osx_file_read_at(file: File, offset: integer, count: integer) -> Result<Bytes, Error> {
    if offset < 0 or count < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "osx.file_read_at: negative offset or count"))
    }
    let mutable saved = 0
    let told = filesystem.file_tell(file)
    when told is {
        Result.ok(value: position) => { saved = position }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let moved = filesystem.file_seek(file, offset, OSX_SEEK_SET)
    when moved is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    let data = io.read_exact(file.handle, count)
    let restored = filesystem.file_seek(file, saved, OSX_SEEK_SET)
    when restored is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    return data
}

function osx_file_write_at(file: File, offset: integer, data: Bytes) -> Result<integer, Error> {
    if offset < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "osx.file_write_at: negative offset"))
    }
    let mutable saved = 0
    let told = filesystem.file_tell(file)
    when told is {
        Result.ok(value: position) => { saved = position }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let moved = filesystem.file_seek(file, offset, OSX_SEEK_SET)
    when moved is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    let written = filesystem.file_write_all(file, data)
    let restored = filesystem.file_seek(file, saved, OSX_SEEK_SET)
    when restored is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    when written is {
        Result.ok(value: _) => {
            return Result.ok(value: bytes.length(data))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_truncate(target: string, size: integer) -> Result<unit, Error> {
    if size < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "osx.truncate: negative size"))
    }
    let existing = filesystem.read_bytes(target)
    when existing is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: data) => {
            let current = bytes.length(data)
            let mutable out = data
            if size < current then {
                out = bytes.slice(data, 0, size)
            } else {
                out = bytes.copy(data)
                let mutable index = current
                while index < size {
                    bytes.append(out, 0)
                    index += 1
                }
            }
            return filesystem.write_bytes(target, out)
        }
    }
}

function osx_open_root(directory: string) -> Result<Root, Error> {
    let metadata = filesystem.metadata(directory)
    when metadata is {
        Result.ok(value: info) => {
            if not info.is_directory then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "osx.open_root: not a directory: " + directory))
            }
            let mutable closed_state: [boolean] = [false]
            return Result.ok(value: Root(name: directory, closed: closed_state))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_name(root: Root) -> string {
    return root.name
}

// Closes the rooted filesystem view.  The second close is an explicit
// invalid_state error (mirroring os.Root.Close), and every operation on a
// closed root fails with invalid_state instead of silently succeeding.
function osx_root_close(root: Root) -> Result<unit, Error> {
    let mutable state = root.closed
    if state[0] then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "osx.root_close: root is already closed"))
    }
    state[0] = true
    return Result.ok(value: ())
}

function osx_root_is_closed(root: Root) -> boolean {
    let state = root.closed
    return state[0]
}

function osx_root_ensure_open(root: Root, op: string) -> Result<unit, Error> {
    if osx_root_is_closed(root) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "osx." + op + ": root is closed"))
    }
    return Result.ok(value: ())
}

function osx_root_path(root: Root, name: string) -> Result<string, Error> {
    when osx_root_ensure_open(root, "root_path") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if not iofs.valid_path(name) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "osx.root: invalid path " + name))
    }
    if name == "." then {
        return Result.ok(value: root.name)
    }
    return Result.ok(value: path.join([root.name, name]))
}

function osx_root_open(root: Root, name: string, read: boolean = true) -> Result<File, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.open(resolved, read: read)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_create(root: Root, name: string) -> Result<File, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.open(resolved, read: false, write: true, create: true, truncate: true)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_open_file(root: Root, name: string, read: boolean, write: boolean, create: boolean, truncate: boolean) -> Result<File, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.open(resolved, read: read, write: write, create: create, truncate: truncate)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_mkdir(root: Root, name: string) -> Result<unit, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.create_directory(resolved)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_mkdir_all(root: Root, name: string) -> Result<unit, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.create_directories(resolved)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_remove(root: Root, name: string) -> Result<unit, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.remove_file(resolved)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_remove_all(root: Root, name: string) -> Result<unit, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.remove_all(resolved)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_rename(root: Root, old_name: string, new_name: string) -> Result<unit, Error> {
    let source = osx_root_path(root, old_name)
    let destination = osx_root_path(root, new_name)
    when source is {
        Result.ok(value: from_path) => {
            when destination is {
                Result.ok(value: to_path) => {
                    return filesystem.rename(from_path, to_path)
                }
                Result.error(problem: e) => {
                    return Result.error(problem: e)
                }
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_stat(root: Root, name: string) -> Result<FileInfo, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.metadata(resolved)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_lstat(root: Root, name: string) -> Result<FileInfo, Error> {
    return osx_root_stat(root, name)
}

function osx_root_read_file(root: Root, name: string) -> Result<Bytes, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.read_bytes(resolved)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_write_file(root: Root, name: string, data: Bytes) -> Result<unit, Error> {
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return filesystem.write_bytes(resolved, data)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_open_root(root: Root, name: string) -> Result<Root, Error> {
    when osx_root_ensure_open(root, "root_open_root") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let target = osx_root_path(root, name)
    when target is {
        Result.ok(value: resolved) => {
            return osx_open_root(resolved)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_fs(root: Root) -> Result<DirFS, Error> {
    when osx_root_ensure_open(root, "root_fs") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: iofs.dir_fs(root.name))
}

function osx_root_fs_unchecked(root: Root) -> DirFS {
    return iofs.dir_fs(root.name)
}

function osx_symlink(target: string, link_path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_symlink(target, link_path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function osx_readlink(link_path: string) -> Result<string, Error> {
    let (status, payload) = _runtime_fs_readlink(link_path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function osx_link(existing: string, new_path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_hard_link(existing, new_path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function osx_lstat(target: string) -> Result<FileInfo, Error> {
    let (status, payload) = _runtime_fs_lstat(target)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (size, is_file, is_directory, modified_ns, is_symlink) = payload
    return Result.ok(value: FileInfo(
        size: size,
        is_file: is_file,
        is_directory: is_directory,
        modified: time.instant_from_unix_nanoseconds(modified_ns),
        name_text: target,
        mode_value: 0,
        sys_value: 0))
}

function osx_chmod(target: string, mode: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_chmod(target, mode)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function osx_utime(target: string, atime_ns: integer, mtime_ns: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_utime(target, atime_ns, mtime_ns)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function osx_chtimes(target: string, atime: DateTime, mtime: DateTime) -> Result<unit, Error> {
    let atime_ns = time.datetime_to_unix_nanoseconds(atime)
    when atime_ns is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: a_ns) => {
            let mtime_ns = time.datetime_to_unix_nanoseconds(mtime)
            when mtime_ns is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: m_ns) => {
                    return osx_utime(target, a_ns, m_ns)
                }
            }
        }
    }
}

function osx_canonicalize(target: string) -> Result<string, Error> {
    let (status, payload) = _runtime_fs_canonicalize(target)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function osx_absolute(target: string) -> Result<string, Error> {
    let (status, payload) = _runtime_fs_absolute(target)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function osx_environ() -> Result<[string], Error> {
    let (status, payload) = _runtime_os_environ()
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function osx_clearenv() -> Result<unit, Error> {
    let entries = osx_environ()
    when entries is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: values) => {
            let mutable index = 0
            while index < values.length() {
                let entry = values[index]
                let mutable eq = -1
                let mutable pos = 0
                while pos < entry.length() and eq < 0 {
                    if entry[pos] == '=' then { eq = pos }
                    pos += 1
                }
                if eq > 0 then {
                    let name = entry[from 0 until eq]
                    when os.remove_environment(name) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: ignored) => { }
                    }
                }
                index += 1
            }
            return Result.ok(value: ())
        }
    }
}

function osx_hostname_runtime() -> Result<string, Error> {
    let (status, payload) = _runtime_os_hostname()
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function osx_page_size() -> integer {
    return _runtime_os_page_size()
}

function osx_parent_process_id() -> integer {
    return _runtime_os_parent_process_id()
}

function osx_user_id() -> integer {
    return _runtime_os_user_id()
}

function osx_effective_user_id() -> integer {
    return _runtime_os_effective_user_id()
}

function osx_group_id() -> integer {
    return _runtime_os_group_id()
}

function osx_effective_group_id() -> integer {
    return _runtime_os_effective_group_id()
}

function osx_groups() -> [integer] {
    return _runtime_os_groups()
}

function osx_temp_token() -> string {
    let pid = os.process_id()
    let nanos = time.monotonic().nanoseconds
    return string(pid) + string(nanos % 1000000000)
}

function osx_temp_name(pattern: string) -> string {
    let token = osx_temp_token()
    let mutable star = -1
    let mutable index = 0
    while index < pattern.length() {
        if pattern[index] == '*' then { star = index }
        index += 1
    }
    if star < 0 then {
        return pattern + token
    }
    return pattern[from 0 until star] + token + pattern[from star + 1 until pattern.length()]
}

function osx_mkdir_temp(directory: string, pattern: string) -> Result<string, Error> {
    let mutable base = directory
    if base.length() == 0 then {
        let temp = os.temporary_directory()
        when temp is {
            Result.ok(value: value) => { base = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable attempt = 0
    while attempt < 100 {
        let candidate = path.join([base, osx_temp_name(pattern)])
        if not filesystem.exists(candidate) then {
            let created = filesystem.create_directory(candidate)
            when created is {
                Result.ok(value: _) => { return Result.ok(value: candidate) }
                Result.error(problem: e) => {
                    if not filesystem.exists(candidate) then {
                        return Result.error(problem: e)
                    }
                }
            }
        }
        attempt += 1
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.already_exists,
        message: "osx.mkdir_temp: cannot create a unique temporary directory"))
}

function osx_create_temp(directory: string, pattern: string) -> Result<File, Error> {
    let mutable base = directory
    if base.length() == 0 then {
        let temp = os.temporary_directory()
        when temp is {
            Result.ok(value: value) => { base = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable attempt = 0
    while attempt < 100 {
        let candidate = path.join([base, osx_temp_name(pattern)])
        if not filesystem.exists(candidate) then {
            let opened = filesystem.open(candidate, read: false, write: true, create: true, truncate: true)
            when opened is {
                Result.ok(value: file) => { return Result.ok(value: file) }
                Result.error(problem: e) => {
                    if not filesystem.exists(candidate) then {
                        return Result.error(problem: e)
                    }
                }
            }
        }
        attempt += 1
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.already_exists,
        message: "osx.create_temp: cannot create a unique temporary file"))
}

function osx_copy_fs(target_directory: string, source: DirFS) -> Result<unit, Error> {
    let created = filesystem.create_directories(target_directory)
    when created is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let walked = filesystem.walk(source.root)
    when walked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: paths) => {
            let mutable index = 0
            while index < paths.length() {
                let entry_path = paths[index]
                let rel = path.relative(source.root, entry_path)
                when rel is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: relative_path) => {
                        let destination = path.join([target_directory, relative_path])
                        let info = filesystem.metadata(entry_path)
                        when info is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: metadata) => {
                                if metadata.is_directory then {
                                    let made = filesystem.create_directories(destination)
                                    when made is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: _) => { }
                                    }
                                } else {
                                    let data = filesystem.read_bytes(entry_path)
                                    when data is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: content) => {
                                            let written = filesystem.write_bytes(destination, content)
                                            when written is {
                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                                Result.ok(value: _) => { }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                index += 1
            }
        }
    }
    return Result.ok(value: ())
}

// File mode bits mirroring Go's os/io/fs FileMode constants.
constant OSX_MODE_DIR = 2147483648
constant OSX_MODE_APPEND = 1073741824
constant OSX_MODE_EXCLUSIVE = 536870912
constant OSX_MODE_TEMPORARY = 268435456
constant OSX_MODE_SYMLINK = 134217728
constant OSX_MODE_DEVICE = 67108864
constant OSX_MODE_NAMED_PIPE = 33554432
constant OSX_MODE_SOCKET = 16777216
constant OSX_MODE_SETUID = 8388608
constant OSX_MODE_SETGID = 4194304
constant OSX_MODE_CHAR_DEVICE = 2097152
constant OSX_MODE_STICKY = 1048576
constant OSX_MODE_IRREGULAR = 524288
constant OSX_MODE_PERM = 511
constant OSX_MODE_TYPE = 2401763328

// Open flags mirroring Go's os.O_* constants on Windows.
constant OSX_O_RDONLY = 0
constant OSX_O_WRONLY = 1
constant OSX_O_RDWR = 2
constant OSX_O_CREATE = 64
constant OSX_O_EXCL = 128
constant OSX_O_TRUNC = 512
constant OSX_O_APPEND = 1024
constant OSX_O_SYNC = 4096

record LinkError {
    op: string,
    old_path: string,
    new_path: string,
    err: Error,
}

record SyscallError {
    syscall_name: string,
    err: Error,
}

function osx_link_error_new(op: string, old_path: string, new_path: string, problem: Error) -> LinkError {
    return LinkError(op: op, old_path: old_path, new_path: new_path, err: problem)
}

function osx_link_error_error(problem: LinkError) -> string {
    return problem.op + " " + problem.old_path + " " + problem.new_path + ": " + problem.err.message
}

function osx_link_error_unwrap(problem: LinkError) -> Error {
    return problem.err
}

function osx_syscall_error_new(syscall_name: string, problem: Error) -> SyscallError {
    return SyscallError(syscall_name: syscall_name, err: problem)
}

function osx_syscall_error_error(problem: SyscallError) -> string {
    return problem.syscall_name + ": " + problem.err.message
}

function osx_syscall_error_unwrap(problem: SyscallError) -> Error {
    return problem.err
}

function osx_new_syscall_error(syscall_name: string, problem: Error) -> Error {
    return errors.new(
        kind: problem.kind,
        message: syscall_name + ": " + problem.message,
        code: problem.code)
}

function osx_open_in_root(directory: string, name: string) -> Result<File, Error> {
    let opened = osx_open_root(directory)
    when opened is {
        Result.ok(value: root) => {
            let file = osx_root_open(root, name)
            osx_root_close(root)
            return file
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function osx_root_chmod(root: Root, name: string, mode: integer) -> Result<unit, Error> {
    let full = osx_root_path(root, name)
    when full is {
        Result.ok(value: target) => { return osx_chmod(target, mode) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function osx_root_chtimes(root: Root, name: string, atime: DateTime, mtime: DateTime) -> Result<unit, Error> {
    let full = osx_root_path(root, name)
    when full is {
        Result.ok(value: target) => { return osx_chtimes(target, atime, mtime) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function osx_root_link(root: Root, old_name: string, new_name: string) -> Result<unit, Error> {
    let old_full = osx_root_path(root, old_name)
    when old_full is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: old_target) => {
            let new_full = osx_root_path(root, new_name)
            when new_full is {
                Result.ok(value: new_target) => { return osx_link(old_target, new_target) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

function osx_root_symlink(root: Root, old_name: string, new_name: string) -> Result<unit, Error> {
    let new_full = osx_root_path(root, new_name)
    when new_full is {
        Result.ok(value: new_target) => { return osx_symlink(old_name, new_target) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function osx_root_readlink(root: Root, name: string) -> Result<string, Error> {
    let full = osx_root_path(root, name)
    when full is {
        Result.ok(value: target) => { return osx_readlink(target) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function osx_signal_string(sig: Signal) -> string {
    when sig is {
        Signal.interrupt => { return "interrupt" }
        Signal.terminate => { return "terminated" }
        Signal.abort_process => { return "aborted" }
        Signal.floating_point_error => { return "floating point exception" }
        Signal.illegal_instruction => { return "illegal instruction" }
        Signal.segmentation_violation => { return "segmentation fault" }
    }
}

function osx_signal_signal(sig: Signal) {
    return ()
}

function osx_syscall_error_timeout(problem: SyscallError) -> boolean {
    return errorx.is_timeout(problem.err)
}

// Go's os.Chown/Lchown report an explicit unsupported-platform error on
// Windows; X has no ownership-changing runtime primitive, so these wrappers
// return a real Error instead of silently succeeding.
function osx_chown(target: string, uid: integer, gid: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "chown " + target + ": not supported on this platform"))
}

function osx_lchown(target: string, uid: integer, gid: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "lchown " + target + ": not supported on this platform"))
}

function osx_file_chown(file: File, uid: integer, gid: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "file.chown: not supported on this platform"))
}

function osx_root_chown(root: Root, name: string, uid: integer, gid: integer) -> Result<unit, Error> {
    let full = osx_root_path(root, name)
    when full is {
        Result.ok(value: target) => { return osx_chown(target, uid, gid) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function osx_root_lchown(root: Root, name: string, uid: integer, gid: integer) -> Result<unit, Error> {
    let full = osx_root_path(root, name)
    when full is {
        Result.ok(value: target) => { return osx_lchown(target, uid, gid) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

record ProcAttr {
    dir: string,
    env: [string],
    files: [integer],
    sys: any,
}

// ---- File method metadata (handle-only File; path-based where available) ----

// os.File.Stat on an arbitrary handle: X's filesystem.File carries only the
// OS handle; _runtime_fs_metadata needs a path, so there is no handle-based
// fstat primitive.  The closest honest capability is a size query through the
// runtime IO layer when the handle is seekable; otherwise return unsupported.
function osx_file_stat(file: File) -> Result<FileInfo, Error> {
    let _ = file
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "os: File.Stat on open handle requires a runtime fstat primitive"))
}

function osx_file_chmod(file: File, mode: integer) -> Result<unit, Error> {
    let _ = file
    let _ = mode
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "os: File.Chmod on open handle requires a runtime fchmod primitive"))
}

function osx_file_chdir(file: File) -> Result<unit, Error> {
    let _ = file
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "os: File.Chdir on open handle requires a runtime fchdir primitive"))
}

function osx_file_truncate(file: File, size: integer) -> Result<unit, Error> {
    let _ = file
    let _ = size
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "os: File.Truncate on open handle requires a runtime ftruncate primitive"))
}

function osx_file_read_dir(file: File, count: integer = -1) -> Result<[FileInfo], Error> {
    let _ = file
    let _ = count
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "os: File.ReadDir on open handle requires a runtime directory-handle primitive"))
}

function osx_file_readdir(file: File, count: integer = -1) -> Result<[FileInfo], Error> {
    return osx_file_read_dir(file, count)
}

function osx_file_readdirnames(file: File, count: integer = -1) -> Result<[string], Error> {
    let listed = osx_file_read_dir(file, count)
    when listed is {
        Result.ok(value: infos) => {
            let mutable names: [string] = []
            let mutable i = 0
            while i < infos.length() {
                names.push(infos[i].name)
                i += 1
            }
            return Result.ok(value: names)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function osx_file_name(file: File) -> string {
    let _ = file
    return ""
}

function osx_file_set_deadline(file: File, deadline: Instant) -> Result<unit, Error> {
    let _ = file
    let _ = deadline
    return Result.error(problem: errorx.os_err_no_deadline())
}

function osx_file_set_read_deadline(file: File, deadline: Instant) -> Result<unit, Error> {
    let _ = file
    let _ = deadline
    return Result.error(problem: errorx.os_err_no_deadline())
}

function osx_file_set_write_deadline(file: File, deadline: Instant) -> Result<unit, Error> {
    let _ = file
    let _ = deadline
    return Result.error(problem: errorx.os_err_no_deadline())
}

function osx_file_syscall_conn(file: File) -> Result<integer, Error> {
    let _ = file
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "os: File.SyscallConn requires a runtime raw-connection primitive"))
}

// os.FindProcess on Windows: handles are process-specific, so only the
// current process can be resolved without a runtime process-open primitive.
record FoundProcess {
    pid: integer,
    available: boolean,
}

function osx_find_process(pid: integer) -> (FoundProcess, Error) {
    if pid == os.process_id() then {
        return (FoundProcess(pid: pid, available: true), errors.new(kind: ErrorKind.other, message: ""))
    }
    return (FoundProcess(pid: pid, available: false), errors.new(
        kind: ErrorKind.unsupported,
        message: "os: FindProcess requires a runtime process-open primitive"))
}

// SameFile compares two FileInfo values by size and modification time; X's
// FileInfo has no file identity (device/inode or file index) fields.
function osx_same_file(first: FileInfo, second: FileInfo) -> boolean {
    return first.size == second.size and first.is_directory == second.is_directory and first.is_file == second.is_file and time.datetime_equal(first.modified, second.modified)
}

function osx_process_state_system_time(status: ProcessStatus) -> Duration {
    let _ = status
    return time.nanoseconds(0)
}

function osx_process_state_user_time(status: ProcessStatus) -> Duration {
    let _ = status
    return time.nanoseconds(0)
}

function osx_process_state_sys_usage(status: ProcessStatus) -> ProcessStatus {
    return status
}

// ---- os/signal capability helpers (polling signal module) ----

record SignalHandlerState {
    enabled: boolean,
    watched: [integer],
}

constant OSX_SIGNAL_STATE = SignalHandlerState(enabled: false, watched: [])

function osx_signal_state_store(mutable state: SignalHandlerState, enabled: boolean, watched: [integer]) {
    state.enabled = enabled
    state.watched = watched
}

function osx_signal_ignored(sig: Signal) -> boolean {
    let code = signal.code(sig)
    let mutable found = false
    let watched = OSX_SIGNAL_STATE.watched
    let mutable i = 0
    while i < watched.length() {
        if watched[i] == code then { found = true }
        i += 1
    }
    return found
}

function osx_signal_stop() {
    let state = OSX_SIGNAL_STATE
    let mutable watched: [integer] = []
    osx_signal_state_store(state, false, watched)
}

function osx_notify_context(ctx: Context, signals: [Signal]) -> Context {
    let state = OSX_SIGNAL_STATE
    let mutable codes: [integer] = []
    let mutable i = 0
    while i < signals.length() {
        let code = signal.code(signals[i])
        codes.push(code)
        let _ = signal.watch(signals[i])
        i += 1
    }
    osx_signal_state_store(state, true, codes)
    // No asynchronous callback is available; callers poll signal.take while
    // the returned context is alive.
    return ctx
}
