import memory

external "c" function clock_gettime(clock_id: c_int, output: *()) -> c_int

class LibxTimespec {
    public let seconds: integer
    public let ns: integer
}

function libx_clock_now(clock_id: c_int) -> integer {
    let time = LibxTimespec(0, 0)
    let status = clock_gettime(clock_id, time as *()) as integer
    let ns = time.seconds * 1000000000 + time.ns
    free(time as *())
    if status != 0 { return 0 }
    return ns
}
