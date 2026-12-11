// The Rust toolchains use a 32-bit tag and an 8-byte payload at offset 8.
const BOX_INT = 0
const BOX_DOUBLE = 1
const BOX_BOOL = 2
const BOX_CHAR = 3
const BOX_STRING = 4
const BOX_POINTER = 5
const BOX_LIST = 6
const BOX_MAP = 7

class LibxBoxInteger {
    public let mutable tag: c_int
    public let mutable value: integer
}

class LibxBoxFloat {
    public let tag: c_int
    public let mutable value: float
}

class LibxBoxPointer {
    public let tag: c_int
    public let mutable value: *()
}

// C collection code still uses this allocator while migrating.
export function x_libx_value_alloc(tag: c_int) -> *() {
    let pointer = x_alloc_bytes(16)
    let box = pointer as LibxBoxInteger
    box.tag = tag
    return pointer
}

function libx_box_integer(tag: integer, value: integer) -> *() {
    let pointer = x_libx_value_alloc(tag as c_int)
    let box = pointer as LibxBoxInteger
    box.value = value
    return pointer
}

export function x_from_int(value: integer) -> *() { return libx_box_integer(BOX_INT, value) }
export function x_from_char(value: integer) -> *() { return libx_box_integer(BOX_CHAR, value) }

export function x_from_bool(value: integer) -> *() {
    return libx_box_integer(BOX_BOOL, if value == 0 { 0 } else { 1 })
}

export function x_from_double(value: float) -> *() {
    let pointer = x_libx_value_alloc(BOX_DOUBLE as c_int)
    let box = pointer as LibxBoxFloat
    box.value = value
    return pointer
}

export function x_from_ptr(value: *()) -> *() {
    let pointer = x_libx_value_alloc(BOX_POINTER as c_int)
    let box = pointer as LibxBoxPointer
    box.value = value
    return pointer
}

export function x_from_str(value: string) -> *() {
    let pointer = x_libx_value_alloc(BOX_STRING as c_int)
    let box = pointer as LibxBoxPointer
    box.value = if (value as *()) == null { "" as *() } else { value as *() }
    return pointer
}

export function x_from_ptr_owned(value: *()) -> *() {
    // Field 1 is the only owned pointer.
    let pointer = xrt_alloc_fields(16, 4 as c_int, 2, 0 as c_int)
    let tag = pointer as LibxBoxInteger
    tag.tag = BOX_POINTER as c_int
    let box = pointer as LibxBoxPointer
    box.value = value
    return pointer
}

export function x_as_int(pointer: *()) -> integer {
    if pointer == null { return 0 }
    let box = pointer as LibxBoxInteger
    let tag = box.tag as integer
    if tag == BOX_INT || tag == BOX_CHAR || tag == BOX_BOOL { return box.value }
    if tag == BOX_DOUBLE { return (pointer as LibxBoxFloat).value as integer }
    return 0
}

export function x_as_double(pointer: *()) -> float {
    if pointer == null { return 0.0 }
    let box = pointer as LibxBoxInteger
    let tag = box.tag as integer
    if tag == BOX_DOUBLE { return (pointer as LibxBoxFloat).value }
    if tag == BOX_INT { return box.value as float }
    return 0.0
}

export function x_as_bool(pointer: *()) -> integer {
    if pointer == null { return 0 }
    let box = pointer as LibxBoxInteger
    let tag = box.tag as integer
    if tag == BOX_INT || tag == BOX_BOOL || tag == BOX_CHAR {
        return if box.value == 0 { 0 } else { 1 }
    }
    if tag == BOX_DOUBLE {
        return if (pointer as LibxBoxFloat).value == 0.0 { 0 } else { 1 }
    }
    if tag == BOX_STRING {
        let payload = (pointer as LibxBoxPointer).value
        return if payload != null && (payload as string)[0] != 0 { 1 } else { 0 }
    }
    if tag == BOX_POINTER || tag == BOX_LIST || tag == BOX_MAP {
        return if (pointer as LibxBoxPointer).value == null { 0 } else { 1 }
    }
    return 0
}

export function x_as_ptr(pointer: *()) -> *() {
    if pointer != null && ((pointer as LibxBoxInteger).tag as integer) == BOX_POINTER {
        return (pointer as LibxBoxPointer).value
    }
    return pointer
}
