export function x_print_i64(value: integer) -> unit { printf("%lld", value) }
export function x_println_i64(value: integer) -> unit { printf("%lld\n", value) }
export function x_print_f64(value: float) -> unit { printf("%.17g", value) }
export function x_println_f64(value: float) -> unit { printf("%.17g\n", value) }

function libx_print_text(text: string) -> string {
    if (text as *()) == null { return "" }
    return text
}

export function x_print_str(text: string) -> unit { printf("%s", libx_print_text(text)) }
export function x_println_str(text: string) -> unit { printf("%s\n", libx_print_text(text)) }

export function x_print_bool(value: boolean) -> unit {
    x_print_str(if value { "true" } else { "false" })
}

export function x_println_bool(value: boolean) -> unit {
    x_println_str(if value { "true" } else { "false" })
}

external "c" function getchar() -> c_int
external "c" function putchar(byte: c_int) -> c_int

export function x_put_char(byte: integer) -> unit {
    putchar(byte as c_int)
}

export function x_read_line() -> *() {
    let mut byte = getchar() as integer
    if byte < 0 {
        return [1, 0] as *()
    }

    let mut capacity = 128
    let mut buffer = malloc(capacity)
    let mut length = 0
    let mut previous = 0
    while byte >= 0 && byte != 10 {
        if length + 1 >= capacity {
            capacity = capacity * 2
            buffer = realloc(buffer, capacity)
        }
        libx_write_byte(buffer, length, byte)
        length = length + 1
        previous = byte
        byte = getchar() as integer
    }
    if length > 0 && previous == 13 {
        length = length - 1
    }
    libx_write_byte(buffer, length, 0)
    return [0, buffer as integer] as *()
}
