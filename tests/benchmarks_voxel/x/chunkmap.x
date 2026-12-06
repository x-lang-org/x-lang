// chunkmap Kernel — open-addressing hash map: 200k inserts and 2M lookups at
// 50% hit rate.
//
// Mirrors c/chunkmap.c: keys are 63-bit values with the high bit set (never
// EMPTY=0), the table has SLOTS entries with linear probing, and the
// checksum folds hit/miss counts plus five sampled slots.
import xlib.hash
import xlib.bench

const SLOTS = 1 << 20
const INSERTS = 200000
const LOOKUPS = 2000000
const EMPTY = 0

class ChunkMapState {
    public let mutable key: [integer]
    public let mutable vals: [integer]
    public let mutable insert_keys: [integer]
    public new() {
        this.key = [] as [integer]
        this.vals = [] as [integer]
        this.insert_keys = [] as [integer]
    }
}

function slot_of(key: integer) -> integer {
    key & (SLOTS - 1)
}

function run(m: ChunkMapState) -> integer {
    let key = m.key
    let vals = m.vals
    let inserts = m.insert_keys
    let mut i = 0
    while i < SLOTS {
        key[i] = EMPTY
        i = i + 1
    }
    let mut h = 0
    i = 0
    while i < INSERTS {
        let k = inserts[i]
        let mut slot = slot_of(k)
        while key[slot] != EMPTY and key[slot] != k {
            slot = (slot + 1) & (SLOTS - 1)
        }
        key[slot] = k
        vals[slot] = i
        i = i + 1
    }
    let mut hits = 0
    let mut misses = 0
    i = 0
    while i < LOOKUPS {
        let probe = if (i & 1) == 0 {
            inserts[(i >> 1) % INSERTS]
        } else {
            mix64(i ^ 0x10101) | (1 << 63)
        }
        let mut slot = slot_of(probe)
        let mut probes = 0
        let mut found = false
        while key[slot] != EMPTY and probes < SLOTS {
            if key[slot] == probe {
                found = true
                probes = SLOTS
            } else {
                slot = (slot + 1) & (SLOTS - 1)
                probes = probes + 1
            }
        }
        if found {
            hits = hits + 1
            if (hits & 4095) == 0 {
                h = hash_add(h, vals[slot])
            }
        } else {
            misses = misses + 1
        }
        i = i + 1
    }
    h = hash_add(h, (hits << 32) | misses)
    i = 0
    while i < 5 {
        h = hash_add(h, key[(i * (SLOTS / 5)) % SLOTS])
        i = i + 1
    }
    h
}

function main() -> integer {
    let m = ChunkMapState()
    let mut i = 0
    while i < SLOTS {
        m.key.push(0)
        m.vals.push(0)
        i = i + 1
    }
    i = 0
    while i < INSERTS {
        m.insert_keys.push(mix64(i ^ 0xa11ce) | (1 << 63))
        i = i + 1
    }
    let n = reps()
    let mut check = run(m)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(m)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("chunkmap", min_time(times), median_time(times), check)
    0
}
