// Field order is the LLVM dynamic array ABI.
class LibxArray {
    public let mutable len: integer
    public let mutable cap: integer
    public let mutable esize: integer
    public let mutable data: *()
}

function libx_array_new(size: integer) -> LibxArray {
    let n = if size < 0 { 0 } else { size }
    let arr = LibxArray(n, n, 8, null)
    if n > 0 {
        arr.data = calloc(n, arr.esize)
    }
    return arr
}

export function x_array_new() -> *() {
    return libx_array_new(0) as *()
}

export function x_array_len(ptr: *()) -> integer {
    if ptr == null {
        return 0
    }
    return (ptr as LibxArray).len
}

function libx_array_grow(arr: LibxArray) -> unit {
    if arr.len == arr.cap {
        let new_cap = if arr.cap == 0 { 8 } else { arr.cap * 2 }
        arr.data = realloc(arr.data, new_cap * arr.esize)
        arr.cap = new_cap
    }
}

export function x_array_filled_i64(n: integer, value: integer) -> *() {
    let arr = libx_array_new(n)
    let items = (arr as *()) as [integer]
    for i in 0..arr.len {
        items[i] = value
    }
    return arr as *()
}

export function x_array_push_i64(ptr: *(), value: integer) -> unit {
    let arr = ptr as LibxArray
    libx_array_grow(arr)
    let items = ptr as [integer]
    items[arr.len] = value
    arr.len = arr.len + 1
}

export function x_array_filled_f64(n: integer, value: float) -> *() {
    let arr = libx_array_new(n)
    let items = (arr as *()) as [float]
    for i in 0..arr.len {
        items[i] = value
    }
    return arr as *()
}

export function x_array_push_f64(ptr: *(), value: float) -> unit {
    let arr = ptr as LibxArray
    libx_array_grow(arr)
    let items = ptr as [float]
    items[arr.len] = value
    arr.len = arr.len + 1
}

export function x_array_filled_ptr(n: integer, value: *()) -> *() {
    let arr = libx_array_new(n)
    let items = (arr as *()) as [*()]
    for i in 0..arr.len {
        items[i] = value
    }
    return arr as *()
}

export function x_array_push_ptr(ptr: *(), value: *()) -> unit {
    let arr = ptr as LibxArray
    libx_array_grow(arr)
    let items = ptr as [*()]
    items[arr.len] = value
    arr.len = arr.len + 1
}

export function x_list_get_int_unchecked(ptr: *(), index: integer) -> integer {
    if (ptr as LibxArray).data == null {
        return 0
    }
    return (ptr as [integer])[index]
}

export function x_list_set_int_unchecked(ptr: *(), index: integer, value: integer) -> unit {
    if (ptr as LibxArray).data != null {
        let items = ptr as [integer]
        items[index] = value
    }
}

export function x_list_get_double_unchecked(ptr: *(), index: integer) -> float {
    if (ptr as LibxArray).data == null {
        return 0.0
    }
    return (ptr as [float])[index]
}

export function x_list_set_double_unchecked(ptr: *(), index: integer, value: float) -> unit {
    if (ptr as LibxArray).data != null {
        let items = ptr as [float]
        items[index] = value
    }
}
