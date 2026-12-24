// X standard library: std.process args/environ/preopens helpers (module zprocess2)

module zprocess2

import bytes
import errors
import exec_ext
import maps
import os
import process

record ZigProcArgIterator {
    args: [string],
    index: integer,
}

record ZigProcBlock {
    data: Bytes,
}

record ZigProcUserInfo {
    username: string,
    home: string,
}

record ZigProcPreopens {
    paths: [string],
}

record ZigProcResourceUsage {
    max_rss: integer,
}

function zprocess2_args_iterator_init(args: [string]) -> ZigProcArgIterator {
    return ZigProcArgIterator(args: args, index: 0)
}
function zprocess2_args_iterator_init_allocator() -> ZigProcArgIterator {
    return ZigProcArgIterator(args: os.arguments(), index: 0)
}
function zprocess2_args_iterator_init_take_ownership(args: [string]) -> ZigProcArgIterator {
    return ZigProcArgIterator(args: args, index: 0)
}
function zprocess2_args_iterator_next(iter: ZigProcArgIterator) -> (Option<string>, ZigProcArgIterator) {
    if iter.index < 0 or iter.index >= iter.args.length() then { return (Option.none, iter) }
    let value = iter.args[iter.index]
    return (Option.some(value: value), ZigProcArgIterator(args: iter.args, index: iter.index + 1))
}
function zprocess2_args_iterator_skip(iter: ZigProcArgIterator, count: integer) -> ZigProcArgIterator {
    let mutable mut_index = iter.index + count
    if mut_index < 0 then { mut_index = 0 }
    if mut_index > iter.args.length() then { mut_index = iter.args.length() }
    return ZigProcArgIterator(args: iter.args, index: mut_index)
}
function zprocess2_args_iterator_skip_one(iter: ZigProcArgIterator) -> ZigProcArgIterator {
    return zprocess2_args_iterator_skip(iter, 1)
}
function zprocess2_args_iterator_deinit(iter: ZigProcArgIterator) -> ZigProcArgIterator {
    return ZigProcArgIterator(args: [], index: 0)
}

function zprocess2_args_get(args: [string], index: integer) -> Option<string> {
    if index < 0 or index >= args.length() then { return Option.none }
    return Option.some(value: args[index])
}

function zprocess2_block_init(data: Bytes) -> ZigProcBlock { return ZigProcBlock(data: data) }
function zprocess2_block_empty() -> ZigProcBlock { return ZigProcBlock(data: bytes.new(0)) }
function zprocess2_block_is_empty(block: ZigProcBlock) -> boolean { return bytes.length(block.data) == 0 }
function zprocess2_block_deinit(block: ZigProcBlock) -> ZigProcBlock { return zprocess2_block_empty() }
function zprocess2_block_view(block: ZigProcBlock) -> Bytes { return block.data }

function zprocess2_environ_map_init() -> {string: string} {
    let mutable mut_m: {string: string} = {}
    return mut_m
}
function zprocess2_environ_map_get_ptr(map: {string: string}, key: string) -> Option<string> {
    return maps.get(map, key)
}
function zprocess2_environ_map_clone(map: {string: string}) -> {string: string} {
    return maps.copy(map)
}
function zprocess2_environ_map_create_block(map: {string: string}) -> Bytes {
    let out = bytes.new()
    let ks = maps.keys(map)
    let mutable i = 0
    while i < ks.length() {
        let k = ks[i]
        let v = map[k]
        bytes.append_string(out, k)
        bytes.append(out, 61)
        bytes.append_string(out, v)
        bytes.append(out, 0)
        i = i + 1
    }
    return out
}
function zprocess2_environ_map_create_posix_block(map: {string: string}) -> Bytes {
    return zprocess2_environ_map_create_block(map)
}
function zprocess2_environ_map_create_windows_block(map: {string: string}) -> Bytes {
    return zprocess2_environ_map_create_block(map)
}
function zprocess2_environ_map_put_posix_block(map: {string: string}, data: Bytes) -> {string: string} {
    let mutable mut_out = maps.copy(map)
    when bytes.to_string(data) is {
        Result.ok(value: text) => {
            let parts = text.split("\x00")
            let mutable i = 0
            while i < parts.length() {
                let entry = parts[i]
                if entry.length() > 0 then {
                    let eq = entry.find("=")
                    when eq is {
                        Option.some(value: pos) => {
                            let key = entry[from 0 until pos]
                            let value = entry[from pos + 1 until entry.length()]
                            maps.set(mut_out, key, value)
                        }
                        Option.none => { }
                    }
                }
                i = i + 1
            }
        }
        Result.error(problem: ignored) => { }
    }
    return mut_out
}
function zprocess2_environ_map_put_windows_block(map: {string: string}, data: Bytes) -> {string: string} {
    return zprocess2_environ_map_put_posix_block(map, data)
}
function zprocess2_environ_map_put_all(map: {string: string}, other: {string: string}) -> {string: string} {
    return maps.merge(map, other)
}
function zprocess2_environ_validate_key(key: string) -> boolean {
    if key.length() == 0 then { return false }
    let mutable i = 0
    while i < key.length() {
        if (key[i] as integer) == 61 then { return false }
        i = i + 1
    }
    return true
}
function zprocess2_environ_map_validate_key_for_fetch(key: string) -> boolean {
    return zprocess2_environ_validate_key(key)
}
function zprocess2_environ_map_validate_key_for_put(key: string) -> boolean {
    return zprocess2_environ_validate_key(key)
}
function zprocess2_environ_get_alloc(names: [string]) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < names.length() {
        mut_out.push(os.environment_or(names[i], ""))
        i = i + 1
    }
    return mut_out
}
function zprocess2_environ_get_posix(name: string) -> Option<string> {
    return os.environment(name)
}
function zprocess2_environ_get_windows(name: string) -> Option<string> {
    return os.environment(name)
}

function zprocess2_child_get_max_rss(stats: ZigProcResourceUsage) -> integer { return stats.max_rss }

function zprocess2_preopens_init(paths: [string]) -> ZigProcPreopens {
    return ZigProcPreopens(paths: paths)
}
function zprocess2_preopens_get(preopens: ZigProcPreopens, index: integer) -> Option<string> {
    if index < 0 or index >= preopens.paths.length() then { return Option.none }
    return Option.some(value: preopens.paths[index])
}

function zprocess2_user_info_from_environment() -> ZigProcUserInfo {
    let username = os.environment_or("USERNAME", os.environment_or("USER", ""))
    let home = os.environment_or("HOME", os.environment_or("USERPROFILE", ""))
    return ZigProcUserInfo(username: username, home: home)
}
function zprocess2_posix_get_user_info() -> ZigProcUserInfo {
    return zprocess2_user_info_from_environment()
}
function zprocess2_get_user_info() -> ZigProcUserInfo {
    return zprocess2_user_info_from_environment()
}
function zprocess2_open_executable() -> Result<Bytes, Error> {
    return os.executable_path()
}

function zprocess2_spawn(program: string, arguments: [string]) -> Result<ProcessOutput, Error> {
    return process.run(program, arguments)
}
function zprocess2_replace(program: string, arguments: [string]) -> Result<ProcessOutput, Error> {
    return process.run(program, arguments)
}
function zprocess2_fatal(message: string) -> Result<unit, Error> {
    print(message)
    os.exit(1)
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: message))
}
function zprocess2_lock_memory() -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "process.lockMemory is not exposed by the X runtime"))
}
function zprocess2_unlock_memory() -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "process.unlockMemory is not exposed by the X runtime"))
}
function zprocess2_lock_memory_all() -> Result<unit, Error> { return zprocess2_lock_memory() }
function zprocess2_unlock_memory_all() -> Result<unit, Error> { return zprocess2_unlock_memory() }
function zprocess2_protect_memory(protection: string) -> Result<unit, Error> {
    if protection == "" then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "empty memory protection")) }
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "process.protectMemory is not exposed by the X runtime"))
}
function zprocess2_raise_file_descriptor_limit() -> Result<integer, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "process.raiseFileDescriptorLimit is not exposed by the X runtime"))
}
function zprocess2_get_base_address() -> integer { return 0 }
function zprocess2_total_system_memory() -> Result<integer, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "process.totalSystemMemory is not exposed by the X runtime"))
}
