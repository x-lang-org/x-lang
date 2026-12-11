import memory

external "c" function strlen(text: string) -> integer
external "c" function memcpy(dest: *(), source: *(), size: integer) -> *()
external "c" function x_alloc_bytes(size: integer) -> *()

export function x_ptr_to_str(pointer: *()) -> string {
    return pointer as string
}

export function x_str_char_at(text: string, index: integer) -> integer {
    if (text as *()) == null || index < 0 || index >= strlen(text) {
        return 0
    }
    return text[index] & 255
}

// This ABI rejects out-of-range endpoints and returns arena-owned storage.
export function x_substring(text: string, start: integer, end: integer) -> string {
    let size = if (text as *()) == null { 0 } else { strlen(text) }
    if start < 0 || end < start || end > size {
        return ""
    }
    let length = end - start
    let result = x_alloc_bytes(length + 1)
    if length > 0 {
        memcpy(result, libx_offset(text as *(), start), length)
    }
    libx_write_byte(result, length, 0)
    return result as string
}
