import memory

external "c" function strtod(text: string, end: *()) -> float
external "c" function putchar(byte: c_int) -> c_int

class LibxFormatBuffer {
    public let mutable data: *()
    public let mutable length: integer
    public let mutable capacity: integer
}

function libx_format_append(buffer: LibxFormatBuffer, text: string) -> unit {
    let size = strlen(text)
    let required = buffer.length + size + 1
    if required > buffer.capacity {
        let mut capacity = buffer.capacity
        while capacity < required { capacity = capacity * 2 }
        let storage = realloc(buffer.data, capacity)
        if storage == null { x_libx_rc_out_of_memory(); return }
        buffer.data = storage
        buffer.capacity = capacity
    }
    memcpy(libx_offset(buffer.data, buffer.length), text as *(), size + 1)
    buffer.length = buffer.length + size
}

function libx_format_double(buffer: *(), value: float) -> unit {
    let magnitude = if value < 0.0 { -value } else { value }
    if magnitude < 1e18 && magnitude == ((magnitude as integer) as float) {
        snprintf(buffer, 64, "%.1f", value)
        return
    }
    for precision in 1..18 {
        snprintf(buffer, 64, "%.*g", precision as c_int, value)
        if strtod(buffer as string, null) == value { return }
    }
}

function libx_format_character(buffer: *(), codepoint: integer) -> unit {
    let code = codepoint & 0xFFFFFFFF
    let mut length = 1
    if code < 128 {
        libx_write_byte(buffer, 0, code)
    } else if code < 2048 {
        libx_write_byte(buffer, 0, 192 | (code >> 6))
        libx_write_byte(buffer, 1, 128 | (code & 63))
        length = 2
    } else if code < 65536 {
        libx_write_byte(buffer, 0, 224 | (code >> 12))
        libx_write_byte(buffer, 1, 128 | ((code >> 6) & 63))
        libx_write_byte(buffer, 2, 128 | (code & 63))
        length = 3
    } else {
        libx_write_byte(buffer, 0, 240 | (code >> 18))
        libx_write_byte(buffer, 1, 128 | ((code >> 12) & 63))
        libx_write_byte(buffer, 2, 128 | ((code >> 6) & 63))
        libx_write_byte(buffer, 3, 128 | (code & 63))
        length = 4
    }
    libx_write_byte(buffer, length, 0)
}

function libx_format_list_item(buffer: LibxFormatBuffer, pointer: *(), index: integer) -> unit {
    let list = pointer as LibxRustList
    let kind = libx_list_kind(pointer)
    let slot = libx_offset(list.data, index * libx_list_stride(kind))
    if kind == LIST_DYNAMIC {
        libx_format_into(buffer, slot)
        return
    }
    let storage: [integer; 2]
    let item = address_of(storage)
    let box = item as LibxBoxInteger
    box.value = (slot as LibxListIntegerSlot).value
    let tag = if kind == LIST_INTEGER { BOX_INT }
        else if kind == LIST_FLOAT { BOX_DOUBLE }
        else if kind == LIST_STRING { BOX_STRING }
        else { BOX_POINTER }
    box.tag = tag as c_int
    libx_format_into(buffer, item)
}

function libx_format_into(buffer: LibxFormatBuffer, value: *()) -> unit {
    if value == null { libx_format_append(buffer, "null"); return }
    let box = value as LibxBoxInteger
    let tag = box.tag as integer
    let scratch: [integer; 8]
    let tmp = address_of(scratch)
    if tag == BOX_INT {
        snprintf(tmp, 64, "%lld", box.value)
        libx_format_append(buffer, tmp as string)
    } else if tag == BOX_DOUBLE {
        libx_format_double(tmp, (value as LibxBoxFloat).value)
        libx_format_append(buffer, tmp as string)
    } else if tag == BOX_BOOL {
        libx_format_append(buffer, if box.value == 0 { "false" } else { "true" })
    } else if tag == BOX_CHAR {
        libx_format_character(tmp, box.value)
        libx_format_append(buffer, tmp as string)
    } else if tag == BOX_STRING {
        let text = (value as LibxBoxPointer).value
        if text != null { libx_format_append(buffer, text as string) }
    } else if tag == BOX_POINTER {
        snprintf(tmp, 64, "Pointer(0x%llx)", box.value)
        libx_format_append(buffer, tmp as string)
    } else if tag == BOX_LIST {
        let pointer = (value as LibxBoxPointer).value
        let list = pointer as LibxRustList
        libx_format_append(buffer, "[")
        for i in 0..list.length {
            if i != 0 { libx_format_append(buffer, ", ") }
            libx_format_list_item(buffer, pointer, i)
        }
        libx_format_append(buffer, "]")
    } else if tag == BOX_MAP {
        let map = (value as LibxBoxPointer).value as LibxRustMap
        libx_format_append(buffer, "{")
        for i in 0..map.length {
            if i != 0 { libx_format_append(buffer, ", ") }
            let entry = libx_map_entry(map, i)
            libx_format_into(buffer, entry)
            libx_format_append(buffer, ": ")
            libx_format_into(buffer, libx_offset(entry, 16))
        }
        libx_format_append(buffer, "}")
    } else if tag == BOX_UNIT {
        libx_format_append(buffer, "()")
    }
}

export function x_fmt_value(value: *()) -> string {
    let storage = calloc(32, 1)
    if storage == null { x_libx_rc_out_of_memory(); return "" }
    let buffer = LibxFormatBuffer(storage, 0, 32)
    libx_format_into(buffer, value)
    let text = buffer.data
    free(buffer as *())
    return text as string
}

export function x_to_str(value: *()) -> string {
    return x_fmt_value(value)
}

export function x_as_str(value: *()) -> string {
    if value == null { return "" }
    if ((value as LibxBoxInteger).tag as integer) == BOX_STRING {
        let text = (value as LibxBoxPointer).value
        return if text == null { "" } else { text as string }
    }
    return x_fmt_value(value)
}

export function x_print_inline(value: *()) -> unit {
    if value != null {
        let box = value as LibxBoxInteger
        let tag = box.tag as integer
        if tag == BOX_INT { printf("%lld", box.value); return }
        if tag == BOX_STRING { printf("%s", x_as_str(value)); return }
        if tag == BOX_BOOL { printf("%s", if box.value == 0 { "false" } else { "true" }); return }
        if tag == BOX_CHAR && (box.value & 0xFFFFFFFF) == 0 { putchar(0 as c_int); return }
    }
    let text = x_fmt_value(value)
    printf("%s", text)
    free(text as *())
}

export function x_print_newline() -> unit { putchar(10 as c_int) }

export function x_print(value: *()) -> unit {
    x_print_inline(value)
    x_print_newline()
}
