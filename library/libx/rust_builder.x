import memory

class LibxRustBuilder {
    public let mutable data: *()
    public let mutable length: integer
    public let mutable capacity: integer
}

function libx_builder_length(text: string) -> integer {
    return if (text as *()) == null { 0 } else { strlen(text) }
}

export function x_str_concat(left: string, right: string) -> string {
    let a = libx_builder_length(left)
    let b = libx_builder_length(right)
    let data = x_alloc_bytes(a + b + 1)
    if a > 0 { memcpy(data, left as *(), a) }
    if b > 0 { memcpy(libx_offset(data, a), right as *(), b) }
    libx_write_byte(data, a + b, 0)
    return data as string
}

export function x_sb_from(text: string) -> *() {
    let count = libx_builder_length(text)
    let capacity = count + 8
    let pointer = x_alloc_bytes(24 + capacity)
    let b = pointer as LibxRustBuilder
    b.data = libx_offset(pointer, 24)
    b.length = count
    b.capacity = capacity
    if count > 0 { memcpy(b.data, text as *(), count) }
    libx_write_byte(b.data, count, 0)
    return pointer
}

export function x_sb_new() -> *() { return x_sb_from("") }

function libx_builder_reserve(b: LibxRustBuilder, count: integer) -> unit {
    let required = b.length + count + 1
    if required <= b.capacity { return }
    let mut capacity = b.capacity
    while capacity < required { capacity = capacity * 2 }
    let data = x_alloc_bytes(capacity)
    memcpy(data, b.data, b.length)
    libx_write_byte(data, b.length, 0)
    b.data = data
    b.capacity = capacity
}

export function x_sb_append(handle: *(), text: string) -> unit {
    if handle == null || (text as *()) == null || text[0] == 0 { return }
    let b = handle as LibxRustBuilder
    let count = if text[1] == 0 { 1 } else { strlen(text) }
    libx_builder_reserve(b, count)
    memcpy(libx_offset(b.data, b.length), text as *(), count)
    b.length = b.length + count
    libx_write_byte(b.data, b.length, 0)
}

export function x_sb_finish(handle: *()) -> string {
    if handle == null { return "" }
    return (handle as LibxRustBuilder).data as string
}

export function x_sb_reset(handle: *()) -> unit {
    if handle == null { return }
    let b = handle as LibxRustBuilder
    b.length = 0
    libx_write_byte(b.data, 0, 0)
}

export function x_sb_len(handle: *()) -> integer {
    if handle == null { return 0 }
    return (handle as LibxRustBuilder).length
}

export function x_sb_snapshot(handle: *()) -> string {
    if handle == null { return "" }
    let b = handle as LibxRustBuilder
    let data = x_alloc_bytes(b.length + 1)
    memcpy(data, b.data, b.length + 1)
    return data as string
}

export function x_sb_set(handle: *(), text: string) -> unit {
    if handle == null { return }
    let b = handle as LibxRustBuilder
    let count = libx_builder_length(text)
    if count + 1 > b.capacity {
        b.capacity = count + 8
        b.data = x_alloc_bytes(b.capacity)
    }
    if count > 0 { memcpy(b.data, text as *(), count) }
    libx_write_byte(b.data, count, 0)
    b.length = count
}
