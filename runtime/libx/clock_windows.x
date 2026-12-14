import memory

external "c" function QueryPerformanceCounter(counter: *()) -> c_int
external "c" function QueryPerformanceFrequency(frequency: *()) -> c_int

class LibxClockWord {
    public let value: integer
}

export function x_now_ns() -> integer {
    let counter = LibxClockWord(0)
    let frequency = LibxClockWord(0)
    let have_counter = QueryPerformanceCounter(counter as *()) as integer
    let have_frequency = QueryPerformanceFrequency(frequency as *()) as integer
    let ticks = counter.value
    let rate = frequency.value
    free(counter as *())
    free(frequency as *())
    if have_counter == 0 || have_frequency == 0 || rate <= 0 {
        return 0
    }
    return (((ticks as float) * 1000000000.0) / (rate as float)) as integer
}
