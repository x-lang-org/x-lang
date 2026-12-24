// X standard library compatibility layer: Zig compression helpers (module zigcompressapi)
//
// Deflate container header/footer metadata and checksums (matching Zig's
// std.compress.flate.Container) plus tar header checksum helpers built on
// X's existing flate/tar/zip/checksum modules.

module zigcompressapi

import bytes
import hash
import crc32
import errors
import strings

// Container codes: 0 = raw, 1 = gzip, 2 = zlib.
function zigcompressapi_container_kind(container: [integer]) -> integer {
    if container.length() == 0 then { return 0 }
    return container[0]
}

function zigcompressapi_container_header_size(container: integer) -> integer {
    if container == 1 then { return 10 }
    if container == 2 then { return 2 }
    return 0
}

function zigcompressapi_container_footer_size(container: integer) -> integer {
    if container == 1 then { return 8 }
    if container == 2 then { return 4 }
    return 0
}

function zigcompressapi_container_size(container: integer) -> integer {
    return zigcompressapi_container_header_size(container) + zigcompressapi_container_footer_size(container)
}

function zigcompressapi_container_header(container: integer) -> Bytes {
    if container == 1 then {
        return bytes_from_ints([31, 139, 8, 0, 0, 0, 0, 0, 0, 3])
    }
    if container == 2 then {
        return bytes_from_ints([120, 156])
    }
    return bytes.new(0)
}

function bytes_from_ints(values: [integer]) -> Bytes {
    let out = bytes.new(values.length())
    bytes_append_ints(out, values)
    return out
}

function zigcompressapi_hasher_init(container: integer) -> [integer] {
    let mutable checksum = 0
    if container == 2 then { checksum = 1 }
    return [container, checksum, 0]
}

function zigcompressapi_byte(data: Bytes, index: integer) -> integer {
    let mutable result = 0
    let item = bytes_get(data, index)
    when item is {
        Option.some(value: v) => { result = v }
        Option.none => { result = 0 }
    }
    return result
}

function zigcompressapi_hasher_update(mutable state: [integer], data: Bytes) {
    if state.length() < 3 then { return }
    let container = state[0]
    if container == 1 then {
        state[1] = crc32_update(state[1], data)
        state[2] = (state[2] + bytes.length(data)) & 4294967295
        return
    }
    if container == 2 then {
        let mutable a = state[1] & 65535
        let mutable b = (state[1] >> 16) & 65535
        let mutable i = 0
        while i < bytes.length(data) {
            let value = zigcompressapi_byte(data, i)
            a = (a + value) % 65521
            b = (b + a) % 65521
            i = i + 1
        }
        state[1] = (b << 16) | a
        state[2] = (state[2] + bytes.length(data)) & 4294967295
    }
}

function zigcompressapi_append_u32_le(out: Bytes, value: integer) {
    bytes_append(out, value & 255)
    bytes_append(out, (value >> 8) & 255)
    bytes_append(out, (value >> 16) & 255)
    bytes_append(out, (value >> 24) & 255)
}

function zigcompressapi_append_u32_be(out: Bytes, value: integer) {
    bytes_append(out, (value >> 24) & 255)
    bytes_append(out, (value >> 16) & 255)
    bytes_append(out, (value >> 8) & 255)
    bytes_append(out, value & 255)
}

function zigcompressapi_hasher_write_footer(state: [integer], out: Bytes) {
    if state.length() < 3 then { return }
    let container = state[0]
    if container == 1 then {
        zigcompressapi_append_u32_le(out, state[1])
        zigcompressapi_append_u32_le(out, state[2])
    } else if container == 2 then {
        zigcompressapi_append_u32_be(out, state[1])
    }
}

function zigcompressapi_container_hasher_init(container: integer) -> [integer] {
    return zigcompressapi_hasher_init(container)
}

function zigcompressapi_tar_chksum(block: Bytes) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < bytes.length(block) {
        let value = zigcompressapi_byte(block, i)
        if i >= 148 and i < 156 then {
            total = total + 32
        } else {
            total = total + value
        }
        i = i + 1
    }
    return total
}

function zigcompressapi_tar_set_root(root: string) -> string {
    let trimmed = strings_trim_end_set(root, "/\\")
    return trimmed
}

function zigcompressapi_zip_need_zip64(entries: integer, size: integer) -> boolean {
    return entries >= 65535 or size >= 4294967295
}
