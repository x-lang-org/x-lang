import memory

external "c" function fgetc(stream: *()) -> c_int

class LibxLinePointer {
    public let mutable value: *()
}

class LibxLineCapacity {
    public let mutable value: integer
}

export function x_getline(lineptr: *(), capacity: *(), stream: *()) -> integer {
    if lineptr == null || capacity == null || stream == null {
        return -1
    }
    let line = lineptr as LibxLinePointer
    let size = capacity as LibxLineCapacity
    if line.value == null || size.value == 0 {
        let buffer = realloc(line.value, 128)
        if buffer == null { return -1 }
        line.value = buffer
        size.value = 128
    }
    let mut length = 0
    let mut byte = fgetc(stream) as integer
    while byte >= 0 {
        if length + 1 >= size.value {
            let next_size = size.value * 2
            let next = realloc(line.value, next_size)
            if next == null { return -1 }
            line.value = next
            size.value = next_size
        }
        libx_write_byte(line.value, length, byte)
        length = length + 1
        if byte == 10 { break }
        byte = fgetc(stream) as integer
    }
    if length == 0 { return -1 }
    libx_write_byte(line.value, length, 0)
    return length
}
