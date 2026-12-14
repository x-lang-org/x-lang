module std.internal.sync

function runtime_rand() -> uint64 {
    return GoRand()
}

function runtime_semacquire_mutex(s: &uint32, lifo: boolean, skipframes: integer) {
    GoSemacquireMutex(s, lifo, skipframes)
}

function runtime_semrelease(s: &uint32, handoff: boolean, skipframes: integer) {
    GoSemrelease(s, handoff, skipframes)
}

function runtime_can_spin(i: integer) -> boolean {
    return GoCanSpin(i)
}

function runtime_do_spin() {
    GoDoSpin()
}

function runtime_nanotime() -> int64 {
    return GoNanotime()
}

function throw(s: string) {
    GoThrow(s)
}

function fatal(s: string) {
    GoFatal(s)
}
