// anim Kernel — 1024 players sampling 3 clips of 8 tracks / 48 keys per frame.
//
// Mirrors c/anim.c: sorted key times, linear interpolation, a linear scan
// for the key interval and a monotonic blend of the sampled tracks. Only
// + - * / enters the input to the checksum, folded by float bit pattern.
//
// State is structure-of-arrays over flat [float]/[integer] lists: key times
// and values are laid out clip-major, players keep their clip/time/outputs
// by index, and the per-track string test is precomputed as a skip flag.
import xlib.hash
import xlib.bench
import std.array

const PLAYERS = 1024
const CLIPS = 3
const TRACKS = 8
const KEYS = 48
const FRAMES = 64
const KEYS_PER_CLIP = TRACKS * KEYS

class AnimState {
    public let mutable times: [float]
    public let mutable values: [float]
    public let mutable skip: [integer]
    public let mutable clip: [integer]
    public let mutable ptime: [float]
    public let mutable out: [float]
    public new() {
        this.times = [] as [float]
        this.values = [] as [float]
        this.skip = [] as [integer]
        this.clip = [] as [integer]
        this.ptime = [] as [float]
        this.out = [] as [float]
    }
}

// Linear scan for the key interval containing `time` (keys are sorted).
function sample(times: [float], values: [float], base: integer, time: float) -> float {
    // base addresses one track's KEYS entries inside the clip tables, so all
    // six probes are in range by construction.
    let mut t0 = 0.0
    let mut v0 = 0.0
    unsafe {
        t0 = x_list_get_double_unchecked(times, base)
        v0 = x_list_get_double_unchecked(values, base)
    }
    if time <= t0 {
        return v0
    }
    let mut k = 1
    let mut result = 0.0
    unsafe { result = x_list_get_double_unchecked(values, base + KEYS - 1) }
    let mut found = 0
    while k < KEYS and found == 0 {
        let mut tk = 0.0
        unsafe { tk = x_list_get_double_unchecked(times, base + k) }
        if time <= tk {
            let mut tk1 = 0.0
            let mut vk = 0.0
            let mut vk1 = 0.0
            unsafe {
                tk1 = x_list_get_double_unchecked(times, base + k - 1)
                vk = x_list_get_double_unchecked(values, base + k)
                vk1 = x_list_get_double_unchecked(values, base + k - 1)
            }
            let span = tk - tk1
            let mut u = 0.0
            if span > 0.0 {
                u = (time - tk1) / span
            }
            result = vk1 + (vk - vk1) * u
            found = 1
        } else {
            k = k + 1
        }
    }
    result
}

function restore(state: AnimState) -> unit {
    let ptime = state.ptime
    let mut p = 0
    while p < PLAYERS {
        ptime[p] = (mix64(p ^ 0xa9) & 255) as float * 0.125
        p = p + 1
    }
}

function run(state: AnimState) -> integer {
    let times = state.times
    let values = state.values
    let skip = state.skip
    let clip = state.clip
    let ptime = state.ptime
    let out = state.out
    restore(state)
    let mut h = 0
    let mut frame = 0
    while frame < FRAMES {
        let mut p = 0
        while p < PLAYERS {
            let c = clip[p]
            let tm = ptime[p]
            let ob = p * TRACKS
            let tb = c * KEYS_PER_CLIP
            let mut t = 0
            while t < TRACKS {
                let v = sample(times, values, tb + t * KEYS, tm)
                // Tracks whose target starts with 'x' are skipped.
                if skip[c * TRACKS + t] == 0 {
                    out[ob + t] = v * 0.5
                } else {
                    out[ob + t] = 0.0
                }
                t = t + 1
            }
            ptime[p] = tm + 0.025
            p = p + 1
        }
        p = 0
        while p < PLAYERS {
            let ob = p * TRACKS
            let mut t = 0
            while t < TRACKS {
                h = hash_add(h, float_bits64(out[ob + t]))
                t = t + 1
            }
            p = p + 64
        }
        h = hash_add(h, frame)
        frame = frame + 1
    }
    let mut fin = 0
    let mut q = 0
    while q < PLAYERS {
        fin = fin + (out[q * TRACKS] * 1024.0) as integer
        q = q + 1
    }
    hash_add(h, fin)
}

function main() -> integer {
    let state = AnimState()
    let mut c = 0
    while c < CLIPS {
        let mut t = 0
        while t < TRACKS {
            let target = "t${(t + c) % TRACKS}"
            if target[0] == 'x' {
                state.skip.push(1)
            } else {
                state.skip.push(0)
            }
            let mut k = 0
            while k < KEYS {
                state.times.push((k as float) * 0.5)
                state.values.push(((k * (t + 1) + c * 7) % 100) as float * 0.25)
                k = k + 1
            }
            t = t + 1
        }
        c = c + 1
    }
    let mut p = 0
    while p < PLAYERS {
        state.clip.push(p % CLIPS)
        state.ptime.push((mix64(p ^ 0xa9) & 255) as float * 0.125)
        let mut i = 0
        while i < TRACKS {
            state.out.push(0.0)
            i = i + 1
        }
        p = p + 1
    }
    let n = reps()
    let mut check = run(state)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(state)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("anim", min_time(times), median_time(times), check)
    0
}
