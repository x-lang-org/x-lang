import memory

external "c" function memcpy(dest: *(), source: *(), size: integer) -> *()

const LIST_DYNAMIC = 0
const LIST_INTEGER = 1
const LIST_FLOAT = 2
const LIST_STRING = 3
const LIST_POINTER = 4

// Data, length and capacity are 64-bit fields. The kind occupies byte 24.
class LibxRustList {
    public let mutable data: *()
    public let mutable length: integer
    public let mutable capacity: integer
}

class LibxListIntegerSlot { public let mutable value: integer }
class LibxListFloatSlot { public let mutable value: float }
class LibxListPointerSlot { public let mutable value: *() }

function libx_list_header(value: *()) -> *() {
    if value == null { return null }
    if ((value as LibxBoxInteger).tag as integer) != BOX_LIST { return null }
    return (value as LibxBoxPointer).value
}

function libx_list_kind(header: *()) -> integer {
    return (libx_offset(header, 24) as string)[0] & 255
}

function libx_list_stride(kind: integer) -> integer {
    return if kind == LIST_DYNAMIC { 16 } else { 8 }
}

function libx_list_allocate(kind: integer) -> *() {
    let value = x_libx_value_alloc(BOX_LIST as c_int)
    let header = x_alloc_bytes(32)
    let list = header as LibxRustList
    list.data = malloc(16 * libx_list_stride(kind))
    list.length = 0
    list.capacity = if list.data == null { 0 } else { 16 }
    libx_write_byte(header, 24, kind)
    let box = value as LibxBoxPointer
    box.value = header
    return value
}

export function x_list_new_kind(kind: integer) -> *() {
    return libx_list_allocate(if kind < 0 || kind > LIST_POINTER { LIST_DYNAMIC } else { kind })
}

export function x_list_new() -> *() {
    return libx_list_allocate(LIST_DYNAMIC)
}

export function x_list_len(value: *()) -> integer {
    let pointer = libx_list_header(value)
    if pointer == null { return 0 }
    return (pointer as LibxRustList).length
}

export function x_list_get(value: *(), index: integer) -> *() {
    let pointer = libx_list_header(value)
    if pointer == null { return x_from_int(0) }
    let list = pointer as LibxRustList
    if index < 0 || index >= list.length { return x_from_int(0) }
    let kind = libx_list_kind(pointer)
    let slot = libx_offset(list.data, index * libx_list_stride(kind))
    if kind == LIST_INTEGER { return x_from_int((slot as LibxListIntegerSlot).value) }
    if kind == LIST_FLOAT { return x_from_double((slot as LibxListFloatSlot).value) }
    if kind == LIST_STRING { return x_from_str((slot as LibxListPointerSlot).value as string) }
    if kind == LIST_POINTER { return x_from_ptr((slot as LibxListPointerSlot).value) }
    let copy = x_alloc_bytes(16)
    memcpy(copy, slot, 16)
    return copy
}

function libx_list_raw_slot(pointer: *(), index: integer) -> *() {
    return libx_offset((pointer as LibxRustList).data, index * 8)
}

export function x_list_get_int_unchecked(value: *(), index: integer) -> integer {
    let pointer = libx_list_header(value)
    if pointer == null { return 0 }
    return (libx_list_raw_slot(pointer, index) as LibxListIntegerSlot).value
}

export function x_list_get_double_unchecked(value: *(), index: integer) -> float {
    let pointer = libx_list_header(value)
    if pointer == null { return 0.0 }
    return (libx_list_raw_slot(pointer, index) as LibxListFloatSlot).value
}

export function x_list_set_int_unchecked(value: *(), index: integer, item: integer) -> unit {
    let pointer = libx_list_header(value)
    if pointer == null { return }
    let slot = libx_list_raw_slot(pointer, index) as LibxListIntegerSlot
    slot.value = item
}

export function x_list_set_double_unchecked(value: *(), index: integer, item: float) -> unit {
    let pointer = libx_list_header(value)
    if pointer == null { return }
    let slot = libx_list_raw_slot(pointer, index) as LibxListFloatSlot
    slot.value = item
}

// C push operations share the same backing-storage growth while they migrate.
export function x_list_reserve(pointer: *(), extra: integer) -> unit {
    let list = pointer as LibxRustList
    if extra > 9223372036854775807 - list.length { x_libx_rc_out_of_memory(); return }
    let required = list.length + extra
    if required <= list.capacity { return }
    let kind = libx_list_kind(pointer)
    let stride = libx_list_stride(kind)
    let maximum = 9223372036854775807 / stride
    if required > maximum { x_libx_rc_out_of_memory(); return }
    let mut capacity = if list.capacity == 0 { 4 } else { list.capacity }
    while capacity < required {
        capacity = if capacity > maximum / 2 { required } else { capacity * 2 }
    }
    let data = realloc(list.data, capacity * stride)
    if data == null { x_libx_rc_out_of_memory(); return }
    list.data = data
    list.capacity = capacity
}

export function x_list_new_filled_int(size: integer, value: integer) -> *() {
    let count = if size < 0 { 0 } else { size }
    let boxed = x_list_new_kind(LIST_INTEGER)
    let pointer = libx_list_header(boxed)
    x_list_reserve(pointer, count)
    for i in 0..count {
        let slot = libx_list_raw_slot(pointer, i) as LibxListIntegerSlot
        slot.value = value
    }
    let list = pointer as LibxRustList
    list.length = count
    return boxed
}

export function x_list_new_filled_double(size: integer, value: float) -> *() {
    let count = if size < 0 { 0 } else { size }
    let boxed = x_list_new_kind(LIST_FLOAT)
    let pointer = libx_list_header(boxed)
    x_list_reserve(pointer, count)
    for i in 0..count {
        let slot = libx_list_raw_slot(pointer, i) as LibxListFloatSlot
        slot.value = value
    }
    let list = pointer as LibxRustList
    list.length = count
    return boxed
}


function libx_list_store(pointer: *(), index: integer, value: *()) -> unit {
    let list = pointer as LibxRustList
    let kind = libx_list_kind(pointer)
    let raw = libx_offset(list.data, index * libx_list_stride(kind))
    if kind == LIST_INTEGER {
        let slot = raw as LibxListIntegerSlot
        slot.value = x_as_int(value)
    } else if kind == LIST_FLOAT {
        let slot = raw as LibxListFloatSlot
        slot.value = x_as_double(value)
    } else if kind == LIST_STRING {
        let slot = raw as LibxListPointerSlot
        slot.value = x_as_str(value) as *()
    } else if kind == LIST_POINTER {
        let slot = raw as LibxListPointerSlot
        slot.value = x_as_ptr(value)
    } else {
        memcpy(raw, value, 16)
    }
}

export function x_list_push(boxed: *(), item: *()) -> unit {
    let pointer = libx_list_header(boxed)
    if pointer == null || item == null { return }
    // The source can be an interior slot invalidated by realloc.
    let copy: [integer; 2]
    let stable = address_of(copy)
    memcpy(stable, item, 16)
    let list = pointer as LibxRustList
    x_list_reserve(pointer, 1)
    libx_list_store(pointer, list.length, stable)
    list.length = list.length + 1
}

function libx_map_integer_key(index: integer) -> *() {
    let text = x_alloc_bytes(32)
    snprintf(text, 32, "%lld", index)
    return x_from_str(text as string)
}

export function x_list_set(boxed: *(), index: integer, item: *()) -> unit {
    if boxed == null || item == null { return }
    if ((boxed as LibxBoxInteger).tag as integer) == BOX_MAP {
        x_map_put(boxed, libx_map_integer_key(index), item)
        return
    }
    let pointer = libx_list_header(boxed)
    if pointer == null { return }
    let list = pointer as LibxRustList
    if index < 0 || index >= list.length { return }
    let copy: [integer; 2]
    let stable = address_of(copy)
    memcpy(stable, item, 16)
    libx_list_store(pointer, index, stable)
}

export function x_list_push_int(list: *(), value: integer) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_INT as c_int
    let item = pointer as LibxBoxInteger
    item.value = value
    x_list_push(list, pointer)
}

export function x_list_set_int(list: *(), index: integer, value: integer) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_INT as c_int
    let item = pointer as LibxBoxInteger
    item.value = value
    x_list_set(list, index, pointer)
}

export function x_list_push_double(list: *(), value: float) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_DOUBLE as c_int
    let item = pointer as LibxBoxFloat
    item.value = value
    x_list_push(list, pointer)
}

export function x_list_set_double(list: *(), index: integer, value: float) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_DOUBLE as c_int
    let item = pointer as LibxBoxFloat
    item.value = value
    x_list_set(list, index, pointer)
}

export function x_list_push_str(list: *(), value: string) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_STRING as c_int
    let item = pointer as LibxBoxPointer
    item.value = if (value as *()) == null { "" as *() } else { value as *() }
    x_list_push(list, pointer)
}

export function x_list_set_str(list: *(), index: integer, value: string) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_STRING as c_int
    let item = pointer as LibxBoxPointer
    item.value = if (value as *()) == null { "" as *() } else { value as *() }
    x_list_set(list, index, pointer)
}

export function x_list_push_ptr(list: *(), value: integer) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_POINTER as c_int
    let item = pointer as LibxBoxPointer
    item.value = value as *()
    x_list_push(list, pointer)
}

export function x_list_set_ptr(list: *(), index: integer, value: integer) -> unit {
    let storage: [integer; 2]
    let pointer = address_of(storage)
    let tagged = pointer as LibxBoxInteger
    tagged.tag = BOX_POINTER as c_int
    let item = pointer as LibxBoxPointer
    item.value = value as *()
    x_list_set(list, index, pointer)
}

function libx_string_index(text: string, index: integer) -> integer {
    if (text as *()) == null || index < 0 || index >= strlen(text) { return -1 }
    return text[index] & 255
}

export function __index__(value: *(), index: integer) -> *() {
    if value == null { return x_from_int(0) }
    let tag = (value as LibxBoxInteger).tag as integer
    if tag == BOX_LIST { return x_list_get(value, index) }
    if tag == BOX_MAP { return x_map_get(value, libx_map_integer_key(index)) }
    if tag == BOX_STRING {
        let byte = libx_string_index((value as LibxBoxPointer).value as string, index)
        return if byte < 0 { x_from_str("") } else { x_from_char(byte) }
    }
    return x_from_int(0)
}

export function x_list_get_int(value: *(), index: integer) -> integer {
    if value == null { return 0 }
    let tag = (value as LibxBoxInteger).tag as integer
    if tag == BOX_MAP { return x_as_int(x_map_get(value, libx_map_integer_key(index))) }
    if tag == BOX_STRING {
        let byte = libx_string_index((value as LibxBoxPointer).value as string, index)
        return if byte < 0 { 0 } else { byte }
    }
    if tag != BOX_LIST { return 0 }
    let pointer = (value as LibxBoxPointer).value
    let list = pointer as LibxRustList
    if index < 0 || index >= list.length { return 0 }
    let kind = libx_list_kind(pointer)
    let slot = libx_offset(list.data, index * libx_list_stride(kind))
    if kind == LIST_INTEGER { return (slot as LibxListIntegerSlot).value }
    if kind == LIST_FLOAT { return (slot as LibxListFloatSlot).value as integer }
    if kind == LIST_DYNAMIC { return x_as_int(slot) }
    return 0
}

export function x_list_get_double(value: *(), index: integer) -> float {
    if value == null { return 0.0 }
    let tag = (value as LibxBoxInteger).tag as integer
    if tag == BOX_MAP { return x_as_double(x_map_get(value, libx_map_integer_key(index))) }
    if tag != BOX_LIST { return 0.0 }
    let pointer = (value as LibxBoxPointer).value
    let list = pointer as LibxRustList
    if index < 0 || index >= list.length { return 0.0 }
    let kind = libx_list_kind(pointer)
    let slot = libx_offset(list.data, index * libx_list_stride(kind))
    if kind == LIST_INTEGER { return (slot as LibxListIntegerSlot).value as float }
    if kind == LIST_FLOAT { return (slot as LibxListFloatSlot).value }
    if kind == LIST_DYNAMIC { return x_as_double(slot) }
    return 0.0
}

export function x_list_get_str(value: *(), index: integer) -> string {
    let pointer = libx_list_header(value)
    if pointer == null { return "" }
    let list = pointer as LibxRustList
    if index < 0 || index >= list.length { return "" }
    let kind = libx_list_kind(pointer)
    let slot = libx_offset(list.data, index * libx_list_stride(kind))
    if kind == LIST_DYNAMIC { return x_as_str(slot) }
    if kind == LIST_STRING {
        let text = (slot as LibxListPointerSlot).value
        return if text == null { "" } else { text as string }
    }
    let scratch: [integer; 2]
    let boxed = address_of(scratch) as LibxBoxInteger
    boxed.tag = (if kind == LIST_INTEGER { BOX_INT } else if kind == LIST_FLOAT { BOX_DOUBLE } else { BOX_POINTER }) as c_int
    boxed.value = (slot as LibxListIntegerSlot).value
    return x_as_str(address_of(scratch))
}

export function x_list_get_ptr(value: *(), index: integer) -> integer {
    let pointer = libx_list_header(value)
    if pointer == null { return 0 }
    let list = pointer as LibxRustList
    if index < 0 || index >= list.length { return 0 }
    let kind = libx_list_kind(pointer)
    let slot = libx_offset(list.data, index * libx_list_stride(kind))
    if kind == LIST_POINTER { return (slot as LibxListIntegerSlot).value }
    if kind == LIST_DYNAMIC && ((slot as LibxBoxInteger).tag as integer) == BOX_POINTER {
        return (slot as LibxBoxInteger).value
    }
    return 0
}
