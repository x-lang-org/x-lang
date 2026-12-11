import clock_posix

export function x_now_ns() -> integer {
    return libx_clock_now(6 as c_int)
}
