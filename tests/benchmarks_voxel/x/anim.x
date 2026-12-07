// anim Kernel — 1024 players sampling 3 clips of 8 tracks / 48 keys per frame.
//
// Mirrors c/anim.c: sorted key times, linear interpolation, a linear scan
// for the key interval and a monotonic blend of the sampled tracks. Only
// + - * / enters the input to the checksum, folded by float bit pattern.
import xlib.hash
import xlib.bench

const PLAYERS = 1024
const CLIPS = 3
const TRACKS = 8
const KEYS = 48
const FRAMES = 64

class Track {
    public let mutable target: string
    public let mutable times: [float]
    public let mutable values: [float]
    public new(name: string) {
        this.target = name
        this.times = [] as [float]
        this.values = [] as [float]
    }
}

class Clip {
    public let mutable tracks: [Track]
    public new() {
        this.tracks = [] as [Track]
    }
}

class Player {
    public let mutable clip: integer
    public let mutable time: float
    public let mutable out: [float]
    public new() {
        this.clip = 0
        this.time = 0.0
        this.out = [] as [float]
    }
}

class AnimState {
    public let mutable clips: [Clip]
    public let mutable players: [Player]
    public new() {
        this.clips = [] as [Clip]
        this.players = [] as [Player]
    }
}

// Linear scan for the key interval containing `time` (keys are sorted).
function sample_track(tr: Track, time: float) -> float {
    let times = tr.times
    let values = tr.values
    if times.length() == 0 { 0.0 } else {
        if time <= times[0] { values[0] } else {
            let mut k = 1
            let mut result = values[values.length() - 1]
            let mut found = 0
            while k < times.length() and found == 0 {
                if time <= times[k] {
                    let span = times[k] - times[k - 1]
                    let mut u = 0.0
                    if span > 0.0 { u = (time - times[k - 1]) / span }
                    result = values[k - 1] + (values[k] - values[k - 1]) * u
                    found = 1
                } else {
                    k = k + 1
                }
            }
            result
        }
    }
}

// Blend every track of the clip into the player's outputs.
function evaluate(state: AnimState, p: Player) -> unit {
    let cl = state.clips[p.clip]
    // Blend straight into the player's output buffer: skipped tracks are
    // zeroed, exactly like the freshly allocated buffer before.
    let out = p.out
    let mut t = 0
    while t < TRACKS {
        let tr = cl.tracks[t]
        let v = sample_track(tr, p.time)
        // Tracks whose target starts with 'x' are skipped.
        if tr.target[0] != 'x' {
            out[t] = v * 0.5
        } else {
            out[t] = 0.0
        }
        t = t + 1
    }
}

function restore(state: AnimState) -> unit {
    let mut p = 0
    while p < PLAYERS {
        state.players[p].time = (mix64(p ^ 0xa9) & 255) as float * 0.125
        p = p + 1
    }
}

function run(state: AnimState) -> integer {
    restore(state)
    let mut h = 0
    let mut frame = 0
    while frame < FRAMES {
        let mut p = 0
        while p < PLAYERS {
            let pl = state.players[p]
            evaluate(state, pl)
            pl.time = pl.time + 0.025
            p = p + 1
        }
        p = 0
        while p < PLAYERS {
            let out = state.players[p].out
            let mut t = 0
            while t < TRACKS {
                h = hash_add(h, float_bits64(out[t]))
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
        fin = fin + (state.players[q].out[0] * 1024.0) as integer
        q = q + 1
    }
    hash_add(h, fin)
}

function main() -> integer {
    let state = AnimState()
    let mut c = 0
    while c < CLIPS {
        let cl = Clip()
        let mut t = 0
        while t < TRACKS {
            let tr = Track("t${(t + c) % TRACKS}")
            let mut k = 0
            while k < KEYS {
                tr.times.push((k as float) * 0.5)
                tr.values.push(((k * (t + 1) + c * 7) % 100) as float * 0.25)
                k = k + 1
            }
            cl.tracks.push(tr)
            t = t + 1
        }
        state.clips.push(cl)
        c = c + 1
    }
    let mut p = 0
    while p < PLAYERS {
        let pl = Player()
        pl.clip = p % CLIPS
        pl.time = (mix64(p ^ 0xa9) & 255) as float * 0.125
        let mut i = 0
        while i < TRACKS {
            pl.out.push(0.0)
            i = i + 1
        }
        state.players.push(pl)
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
