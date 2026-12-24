// X standard library compatibility layer: Go embed (module goembed)
//
// embed.FS is a read-only in-memory filesystem of files captured at build
// time in Go.  Here GoEmbedFS is built explicitly from GoEmbedEntry records
// (files and optional directory markers).  Open/ReadFile/ReadDir validate
// names and enforce the same slash-separated, no-dot-segment rules as
// fs.ValidPath; directories are implied by file paths and listed sorted like
// fs.ReadDir.  Open returns a GoEmbedFile with offset-based Read/Stat/Close
// helpers mirroring the fs.File methods used by embed.FS.

module goembed

import bytes
import errors
import filesystem
import iofs
import lists
import sort
import strings

record GoEmbedEntry {
    name: string,
    data: Bytes,
    is_dir: boolean,
}

record GoEmbedFS {
    entries: [GoEmbedEntry],
}

record GoEmbedFile {
    name: string,
    data: Bytes,
    is_dir: boolean,
    offset: integer,
}

function goembed_entry(name: string, data: Bytes) -> GoEmbedEntry {
    return GoEmbedEntry(name: name, data: data, is_dir: false)
}

function goembed_dir(name: string) -> GoEmbedEntry {
    return GoEmbedEntry(name: name, data: bytes.new(0), is_dir: true)
}

function goembed_new(entries: [GoEmbedEntry]) -> GoEmbedFS {
    let mutable checked: [GoEmbedEntry] = []
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        if not iofs.valid_path(entry.name) or entry.name == "." then {
            _runtime_fail("goembed: invalid entry name: {entry.name}")
        }
        checked.push(entry)
        i += 1
    }
    return GoEmbedFS(entries: checked)
}

function goembed_error(kind: ErrorKind, message: string) -> Error {
    return errors.new(kind: kind, message: message)
}

function goembed_is_implied_dir(embed: GoEmbedFS, name: string) -> boolean {
    let prefix = name + "/"
    let mutable i = 0
    while i < embed.entries.length() {
        if strings.starts_with(embed.entries[i].name, prefix) then {
            return true
        }
        i += 1
    }
    return false
}

function goembed_find(embed: GoEmbedFS, name: string) -> Option<GoEmbedEntry> {
    let mutable i = 0
    while i < embed.entries.length() {
        if embed.entries[i].name == name then {
            return Option.some(value: embed.entries[i])
        }
        i += 1
    }
    return Option.none
}

function goembed_base_name(name: string) -> string {
    let slash = strings.last_index(name, "/")
    when slash is {
        Option.some(value: index) => {
            return name[from index + 1 until name.length()]
        }
        Option.none => {
            return name
        }
    }
}

function goembed_parent_name(name: string) -> string {
    let slash = strings.last_index(name, "/")
    when slash is {
        Option.some(value: index) => {
            return name[from 0 until index]
        }
        Option.none => {
            return ""
        }
    }
}

function goembed_fs_open(embed: GoEmbedFS, name: string) -> Result<GoEmbedFile, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: goembed_error(
            kind: ErrorKind.invalid_input,
            message: "goembed: invalid path {name}"))
    }
    if name == "." then {
        return Result.ok(value: GoEmbedFile(name: ".", data: bytes.new(0), is_dir: true, offset: 0))
    }
    let found = goembed_find(embed, name)
    when found is {
        Option.some(value: entry) => {
            if entry.is_dir then {
                return Result.ok(value: GoEmbedFile(name: entry.name, data: bytes.new(0), is_dir: true, offset: 0))
            }
            let copy = bytes.copy(entry.data)
            return Result.ok(value: GoEmbedFile(name: entry.name, data: copy, is_dir: false, offset: 0))
        }
        Option.none => {
            if goembed_is_implied_dir(embed, name) then {
                return Result.ok(value: GoEmbedFile(name: name, data: bytes.new(0), is_dir: true, offset: 0))
            }
            return Result.error(problem: goembed_error(
                kind: ErrorKind.not_found,
                message: "goembed: file does not exist: {name}"))
        }
    }
}

function goembed_fs_read_file(embed: GoEmbedFS, name: string) -> Result<Bytes, Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: goembed_error(
            kind: ErrorKind.invalid_input,
            message: "goembed: invalid path {name}"))
    }
    let found = goembed_find(embed, name)
    when found is {
        Option.some(value: entry) => {
            if entry.is_dir then {
                return Result.error(problem: goembed_error(
                    kind: ErrorKind.invalid_input,
                    message: "goembed: is a directory: {name}"))
            }
            return Result.ok(value: bytes.copy(entry.data))
        }
        Option.none => {
            if name != "." and goembed_is_implied_dir(embed, name) then {
                return Result.error(problem: goembed_error(
                    kind: ErrorKind.invalid_input,
                    message: "goembed: is a directory: {name}"))
            }
            return Result.error(problem: goembed_error(
                kind: ErrorKind.not_found,
                message: "goembed: file does not exist: {name}"))
        }
    }
}

function goembed_fs_read_dir(embed: GoEmbedFS, name: string) -> Result<[DirEntry], Error> {
    if not iofs.valid_path(name) then {
        return Result.error(problem: goembed_error(
            kind: ErrorKind.invalid_input,
            message: "goembed: invalid path {name}"))
    }
    let mutable child_names: [string] = []
    let mutable child_is_dir: [boolean] = []
    let mutable i = 0
    while i < embed.entries.length() {
        let entry = embed.entries[i]
        let parent = goembed_parent_name(entry.name)
        if (parent == "" and name == ".") or parent == name then {
            let child = goembed_base_name(entry.name)
            if not lists.contains(child_names, child) then {
                child_names.push(child)
                child_is_dir.push(entry.is_dir)
            }
        }
        i += 1
    }
    if name != "." and not goembed_is_implied_dir(embed, name) then {
        let direct = goembed_find(embed, name)
        when direct is {
            Option.some(value: entry) => {
                if not entry.is_dir then {
                    return Result.error(problem: goembed_error(
                        kind: ErrorKind.invalid_input,
                        message: "goembed: not a directory: {name}"))
                }
            }
            Option.none => {
                return Result.error(problem: goembed_error(
                    kind: ErrorKind.not_found,
                    message: "goembed: file does not exist: {name}"))
            }
        }
    }
    // Add implicit directories that only exist through deeper files.
    let mutable prefix = name + "/"
    if name == "." then {
        prefix = ""
    }
    let mutable j = 0
    while j < embed.entries.length() {
        let full = embed.entries[j].name
        if strings.starts_with(full, prefix) then {
            let rest = full[from prefix.length() until full.length()]
            if strings.contains(rest, "/") then {
                let slash = strings.find(rest, "/")
                when slash is {
                    Option.some(value: index) => {
                        let child = rest[from 0 until index]
                        if not lists.contains(child_names, child) then {
                            child_names.push(child)
                            child_is_dir.push(true)
                        }
                    }
                    Option.none => {}
                }
            }
        }
        j += 1
    }
    let mutable si = 1
    while si < child_names.length() {
        let saved_name = child_names[si]
        let saved_dir = child_is_dir[si]
        let mutable sj = si
        while sj > 0 and saved_name < child_names[sj - 1] {
            child_names[sj] = child_names[sj - 1]
            child_is_dir[sj] = child_is_dir[sj - 1]
            sj -= 1
        }
        child_names[sj] = saved_name
        child_is_dir[sj] = saved_dir
        si += 1
    }
    let mutable out: [DirEntry] = []
    let mutable k = 0
    while k < child_names.length() {
        let child = child_names[k]
        let mutable child_path = name + "/" + child
        if name == "." then {
            child_path = child
        }
        let is_dir = child_is_dir[k] or goembed_is_implied_dir(embed, child_path)
        out.push(DirEntry(name: child, is_file: not is_dir, is_directory: is_dir))
        k += 1
    }
    return Result.ok(value: out)
}

function goembed_file_read(mutable file: GoEmbedFile, max_bytes: integer) -> Result<Bytes, Error> {
    if file.is_dir then {
        return Result.error(problem: goembed_error(
            kind: ErrorKind.invalid_input,
            message: "goembed: is a directory: {file.name}"))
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

function goembed_file_close(file: GoEmbedFile) -> Result<unit, Error> {
    return Result.ok(value: ())
}
