let mutable libx_arguments: *()

export function x_runtime_init(count: integer, args: *()) -> unit {
    libx_arguments = LibxArray(count, count, 8, args) as *()
}

export function x_argument_count() -> integer {
    return x_array_len(libx_arguments)
}

export function x_argument(index: integer) -> string {
    if index < 0 || index >= x_argument_count() {
        return ""
    }
    if (libx_arguments as LibxArray).data == null {
        return ""
    }
    let args = libx_arguments as [string]
    return args[index]
}
