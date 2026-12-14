external "c" function strtod(text: string, end: *()) -> float

export function x_string_length(text: string) -> integer {
    if (text as *()) == null {
        return 0
    }
    return strlen(text)
}

export function x_atof(text: string) -> float {
    if (text as *()) == null {
        return 0.0
    }
    return strtod(text, null)
}

external "c" function memcpy(dest: *(), source: *(), size: integer) -> *()

export function x_str_eq(a: string, b: string) -> integer {
    let size = x_string_length(a)
    if size != x_string_length(b) {
        return 0
    }
    for i in 0..size {
        if a[i] != b[i] {
            return 0
        }
    }
    return 1
}

export function x_str_concat(a: string, b: string) -> string {
    let left = x_string_length(a)
    let right = x_string_length(b)
    let dest = calloc(left + right + 1, 1)
    if left > 0 {
        memcpy(dest, a as *(), left)
    }
    if right > 0 {
        memcpy(libx_offset(dest, left), b as *(), right)
    }
    return dest as string
}

export function x_substring(text: string, start: integer, end: integer) -> string {
    let size = x_string_length(text)
    let lower = if start < 0 { 0 } else { if start > size { size } else { start } }
    let upper = if end < lower { lower } else { if end > size { size } else { end } }
    let length = upper - lower
    let dest = calloc(length + 1, 1)
    if length > 0 {
        memcpy(dest, libx_offset(text as *(), lower), length)
    }
    return dest as string
}

external "c" function strtoll(text: string, end: *(), base: c_int) -> integer

export function x_atoi(text: string) -> integer {
    if (text as *()) == null {
        return 0
    }
    return strtoll(text, null, 10 as c_int)
}

export function x_atof_range(ptr: *(), start: integer, end: integer) -> float {
    if ptr == null || start < 0 {
        return 0.0
    }
    let arr = ptr as LibxArray
    let limit = if end < arr.len { end } else { arr.len }
    if arr.data == null || limit <= start {
        return 0.0
    }
    let size = if limit - start < 63 { limit - start } else { 63 }
    let buffer = calloc(size + 1, 1)
    let items = ptr as [integer]
    for i in 0..size {
        libx_write_byte(buffer, i, items[start + i])
    }
    let value = x_atof(buffer as string)
    free(buffer)
    return value
}

export function x_to_string_i64(value: integer) -> string {
    let buffer = malloc(32)
    snprintf(buffer, 32, "%lld", value)
    return buffer as string
}

export function x_to_string_f64(value: float) -> string {
    let buffer = malloc(64)
    snprintf(buffer, 64, "%.17g", value)
    return buffer as string
}

export function x_to_string_bool(value: boolean) -> string {
    return x_str_concat(if value { "true" } else { "false" }, "")
}

export function x_to_string_u32(value: integer) -> string {
    let buffer = malloc(32)
    snprintf(buffer, 32, "%llu", value & 0xFFFFFFFF)
    return buffer as string
}

export function x_format_f64(value: float, digits: integer) -> string {
    let buffer = malloc(128)
    snprintf(buffer, 128, "%.*f", digits as c_int, value)
    return buffer as string
}
