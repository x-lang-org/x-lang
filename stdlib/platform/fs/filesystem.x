// X standard library: files, directories and filesystem metadata (module
// filesystem)
//
// Values are UTF-8 paths; the runtime converts paths to UTF-16 on Windows.
// File content operations are byte-exact and never add a BOM or translate
// line endings.  Memory is GC-managed, while open File handles are explicit
// operating-system resources and must be closed.

module filesystem

import bytes
import errors
import io
import os
import path
import time

record File {
    handle: integer,
}

record FileInfo {
    size: integer,
    is_file: boolean,
    is_directory: boolean,
    modified: Instant,
    name_text: string,
    mode_value: integer,
    sys_value: integer,
}

record DirEntry {
    name: string,
    is_file: boolean,
    is_directory: boolean,
}

function filesystem_open(path: string, read: boolean = true, write: boolean = false, append: boolean = false, create: boolean = false, truncate: boolean = false) -> Result<File, Error> {
    if not read and not write and not append and not truncate and not create then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "filesystem.open: specify read or write access"))
    }
    if create and not write and not append and not truncate then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "filesystem.open: create requires write, append or truncate"))
    }
    if truncate and not write then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "filesystem.open: truncate requires write access"))
    }
    let mutable mode = "r"
    if append then {
        if read then {
            mode = "a+"
        } else {
            mode = "a"
        }
    } else if write then {
        if truncate then {
            if read then {
                mode = "w+"
            } else {
                mode = "w"
            }
        } else if create and not filesystem_exists(path) then {
            if read then {
                mode = "w+"
            } else {
                mode = "w"
            }
        } else {
            mode = "r+"
        }
    }
    let (status, payload) = _runtime_fs_open(path, mode)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: File(handle: payload))
}

function filesystem_file_read(file: File, max_bytes: integer) -> Result<Bytes, Error> {
    return io.read(file.handle, max_bytes)
}

function filesystem_file_write(file: File, data: Bytes) -> Result<integer, Error> {
    return io.write(file.handle, data)
}

function filesystem_file_write_all(file: File, data: Bytes) -> Result<unit, Error> {
    return io.write_all(file.handle, data)
}

function filesystem_file_write_text(file: File, text: string) -> Result<unit, Error> {
    return io.write_all(file.handle, bytes.from_string(text))
}

function filesystem_file_flush(file: File) -> Result<unit, Error> {
    return io.flush(file.handle)
}

function filesystem_file_close(file: File) -> Result<unit, Error> {
    return io.close(file.handle)
}

function filesystem_file_is_closed(file: File) -> boolean {
    return io.is_closed(file.handle)
}

function filesystem_file_read_all(file: File) -> Result<Bytes, Error> {
    return io.read_all(file.handle)
}

function filesystem_file_read_all_text(file: File) -> Result<string, Error> {
    let all = filesystem_file_read_all(file)
    when all is {
        Result.ok(value: data) => {
            return bytes.to_string(data)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function filesystem_file_read_line(file: File) -> Result<Option<string>, Error> {
    return io.read_line(file.handle)
}

function filesystem_file_size(file: File) -> Result<integer, Error> {
    let saved = filesystem_file_tell(file)
    when saved is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: position) => {
            let ended = filesystem_file_seek(file, 0, 2)
            when ended is {
                Result.error(problem: e) => {
                    return Result.error(problem: e)
                }
                Result.ok(value: size) => {
                    let restored = filesystem_file_seek(file, position, 0)
                    when restored is {
                        Result.error(problem: e) => {
                            return Result.error(problem: e)
                        }
                        Result.ok(value: ignored) => {
                            return Result.ok(value: size)
                        }
                    }
                }
            }
        }
    }
}

function filesystem_file_read_bytes(file: File, count: integer) -> Result<Bytes, Error> {
    return io.read_exact(file.handle, count)
}

function filesystem_file_seek_start(file: File, offset: integer) -> Result<integer, Error> {
    return filesystem_file_seek(file, offset, 0)
}

function filesystem_file_seek_end(file: File, offset: integer) -> Result<integer, Error> {
    return filesystem_file_seek(file, offset, 2)
}

function filesystem_read_bytes(path: string) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_fs_read_all(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function filesystem_read_text(path: string) -> Result<string, Error> {
    let data = filesystem_read_bytes(path)
    when data is {
        Result.ok(value: content) => {
            return bytes.to_string(content)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function filesystem_write_bytes(path: string, data: Bytes) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_write_all(path, data, false)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_write_text(path: string, text: string) -> Result<unit, Error> {
    return filesystem_write_bytes(path, bytes.from_string(text))
}

function filesystem_append_text(path: string, text: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_write_all(path, bytes.from_string(text), true)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_append_bytes(path: string, data: Bytes) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_write_all(path, data, true)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_create_empty_file(path: string) -> Result<unit, Error> {
    return filesystem_write_bytes(path, bytes.new())
}

function filesystem_exists(path: string) -> boolean {
    when filesystem_metadata(path) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function filesystem_metadata(path: string) -> Result<FileInfo, Error> {
    let (status, payload) = _runtime_fs_metadata(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (size, is_file, is_directory, modified_ns) = payload
    return Result.ok(value: FileInfo(
        size: size,
        is_file: is_file,
        is_directory: is_directory,
        modified: time.instant_from_unix_nanoseconds(modified_ns),
        name_text: path,
        mode_value: 0,
        sys_value: 0))
}

function filesystem_is_file(path: string) -> boolean {
    let info = filesystem_metadata(path)
    when info is {
        Result.ok(value: metadata) => { return metadata.is_file }
        Result.error(problem: e) => { return false }
    }
}

function filesystem_is_directory(path: string) -> boolean {
    let info = filesystem_metadata(path)
    when info is {
        Result.ok(value: metadata) => { return metadata.is_directory }
        Result.error(problem: e) => { return false }
    }
}

function filesystem_list_directory(path: string) -> Result<[DirEntry], Error> {
    let (status, payload) = _runtime_fs_list_directory(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let mutable entries: [DirEntry] = []
    let mutable index = 0
    while index < payload.length() {
        let (name, is_file, is_directory) = payload[index]
        entries.push(DirEntry(name: name, is_file: is_file, is_directory: is_directory))
        index += 1
    }
    return Result.ok(value: entries)
}

function filesystem_create_directory(path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_create_directory(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_create_directories(path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_create_directories(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_remove_file(path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_remove_file(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_remove_directory(path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_remove_directory(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_rename(old_path: string, new_path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_fs_rename(old_path, new_path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_copy(source: string, destination: string) -> Result<unit, Error> {
    let content = filesystem_read_bytes(source)
    when content is {
        Result.ok(value: data) => {
            return filesystem_write_bytes(destination, data)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function filesystem_sort_strings(mutable items: [string]) {
    let count = items.length()
    let mutable index = 1
    while index < count {
        let value = items[index]
        let mutable cursor = index
        while cursor > 0 and value < items[cursor - 1] {
            items[cursor] = items[cursor - 1]
            cursor -= 1
        }
        items[cursor] = value
        index += 1
    }
}

function filesystem_remove_all(target: string) -> Result<unit, Error> {
    let info = filesystem_metadata(target)
    when info is {
        Result.error(problem: e) => {
            if errors.is_kind(info, ErrorKind.not_found) then {
                return Result.ok(value: ())
            }
            return Result.error(problem: e)
        }
        Result.ok(value: metadata) => {
            if metadata.is_directory then {
                let listed = filesystem_list_directory(target)
                when listed is {
                    Result.error(problem: e) => {
                        return Result.error(problem: e)
                    }
                    Result.ok(value: entries) => {
                        let mutable index = 0
                        while index < entries.length() {
                            let child = path.join([target, entries[index].name])
                            let removed = filesystem_remove_all(child)
                            when removed is {
                                Result.ok(value: ignored) => { }
                                Result.error(problem: e) => {
                                    return Result.error(problem: e)
                                }
                            }
                            index += 1
                        }
                        return filesystem_remove_directory(target)
                    }
                }
            }
            return filesystem_remove_file(target)
        }
    }
}

function filesystem_walk(root: string) -> Result<[string], Error> {
    let listed = filesystem_list_directory(root)
    when listed is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: entries) => {
            let mutable out: [string] = []
            let mutable index = 0
            while index < entries.length() {
                let child = path.join([root, entries[index].name])
                out.push(child)
                if entries[index].is_directory then {
                    let nested = filesystem_walk(child)
                    when nested is {
                        Result.error(problem: e) => {
                            return Result.error(problem: e)
                        }
                        Result.ok(value: inner) => {
                            let mutable inner_index = 0
                            while inner_index < inner.length() {
                                out.push(inner[inner_index])
                                inner_index += 1
                            }
                        }
                    }
                }
                index += 1
            }
            filesystem_sort_strings(out)
            return Result.ok(value: out)
        }
    }
}

function filesystem_is_empty_directory(value: string) -> Result<boolean, Error> {
    let listed = filesystem_list_directory(value)
    when listed is {
        Result.ok(value: entries) => {
            return Result.ok(value: entries.length() == 0)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function filesystem_absolute_path(value: string) -> Result<string, Error> {
    if path.is_absolute(value) then {
        return Result.ok(value: path.clean(value))
    }
    let current = os.current_directory()
    when current is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: directory) => {
            return Result.ok(value: path.clean(path.join([directory, value])))
        }
    }
}

function filesystem_temporary_file() -> Result<string, Error> {
    let base = os.temporary_directory()
    when base is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: directory) => {
            let identifier = "x-tmp-" + string(os.process_id()) + "-" + string(time.monotonic().nanoseconds)
            let full_path = path.join([directory, identifier])
            let created = filesystem_write_bytes(full_path, bytes.new())
            when created is {
                Result.ok(value: ignored) => { return Result.ok(value: full_path) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

function filesystem_temporary_directory() -> Result<string, Error> {
    let base = os.temporary_directory()
    when base is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: directory) => {
            let identifier = "x-tmpdir-" + string(os.process_id()) + "-" + string(time.monotonic().nanoseconds)
            let full_path = path.join([directory, identifier])
            let created = filesystem_create_directory(full_path)
            when created is {
                Result.ok(value: ignored) => { return Result.ok(value: full_path) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

function filesystem_file_seek(file: File, offset: integer, whence: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_seek(file.handle, offset, whence)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function filesystem_file_tell(file: File) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_tell(file.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function filesystem_file_rewind(file: File) -> Result<unit, Error> {
    let result = filesystem_file_seek(file, 0, 0)
    when result is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function filesystem_file_eof(file: File) -> boolean {
    return _runtime_io_eof(file.handle)
}

function filesystem_file_error(file: File) -> boolean {
    return _runtime_io_error(file.handle)
}

function filesystem_file_clear_error(file: File) -> Result<unit, Error> {
    let (status, payload) = _runtime_io_clear_error(file.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_file_ungetc(file: File, byte: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_io_ungetc(file.handle, byte)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filesystem_file_info_name(info: FileInfo) -> string {
    return info.name_text
}

function filesystem_file_info_mode(info: FileInfo) -> integer {
    if info.mode_value != 0 then { return info.mode_value }
    if info.is_directory then { return 2147483648 }
    return 0
}

function filesystem_file_info_sys(info: FileInfo) -> integer {
    return info.sys_value
}

function filesystem_dir_entry_info(entry: DirEntry) -> FileInfo {
    let mutable mode = 0
    if entry.is_directory then { mode = 2147483648 }
    return FileInfo(
        size: 0,
        is_file: entry.is_file,
        is_directory: entry.is_directory,
        modified: time.instant_from_unix_nanoseconds(0),
        name_text: entry.name,
        mode_value: mode,
        sys_value: 0)
}
