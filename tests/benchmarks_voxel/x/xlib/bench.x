// xlib/bench.x — suite protocol helpers for X kernels.
//
// Every X kernel prints one protocol line:
//
//   name min_ns median_ns checksum_hex
//
// Times come from std.prelude's `now_ns`; clock values never enter the
// checksum. `reps` is read from the first command-line argument (the harness
// passes it as argv[1] after the executable name).
module xlib.bench

/// 64-bit checksum as 16 lowercase hex digits.
export function hex64(value: integer) -> string {
    let digits = "0123456789abcdef"
    let mut out = ""
    let mut i = 0
    while i < 16 {
        // `>>` is logical on the 64-bit pattern, so negative values keep
        // their high bits and produce valid hex nibbles.
        let shift = (15 - i) * 4
        let nib = (value >> shift) & 15
        out = out + digits.substring(nib, nib + 1)
        i = i + 1
    }
    out
}

/// Print one protocol line.
export function report(name: string, min_ns: integer, median_ns: integer, checksum: integer) -> unit {
    println(name + " " + (min_ns as string) + " " + (median_ns as string) + " " + hex64(checksum))
}

/// Repetition count. Fixed so the interpreter (where `__args` is unreliable
/// after the host CLI consumes its own arguments) and the compiled backends
/// run the same number; the harness passes the same value to every lane.
export function reps() -> integer {
    5
}

/// Sort `times` in place (insertion sort; the list is tiny).
export function sort_times(times: [integer]) -> unit {
    let n = times.length()
    let mut i = 1
    while i < n {
        let key = times[i]
        let mut j = i - 1
        while j >= 0 and times[j] > key {
            times[j + 1] = times[j]
            j = j - 1
        }
        times[j + 1] = key
        i = i + 1
    }
}

/// Minimum of a non-empty time list.
export function min_time(times: [integer]) -> integer {
    let mut mn = times[0]
    let n = times.length()
    let mut i = 1
    while i < n {
        if times[i] < mn {
            mn = times[i]
        }
        i = i + 1
    }
    mn
}

/// Median of a sorted time list.
export function median_time(times: [integer]) -> integer {
    times[times.length() / 2]
}
