external "c" function free(pointer: *()) -> unit
external "c" function calloc(count: integer, size: integer) -> *()
external "c" function realloc(data: *(), size: integer) -> *()
external "c" function malloc(size: integer) -> *()
external "c" function memset(dest: *(), byte: c_int, count: integer) -> *()

function libx_offset(buffer: *(), offset: integer) -> *() {
    return ((buffer as integer) + offset) as *()
}

function libx_write_byte(buffer: *(), index: integer, byte: integer) -> unit {
    memset(libx_offset(buffer, index), byte as c_int, 1)
}
