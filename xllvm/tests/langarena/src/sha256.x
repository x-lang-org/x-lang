// LangArena: Hash::SHA256 (port of the LangArena C reference, MIT).
// This is LangArena's 8-lane toy digest, not FIPS SHA-256: the reference
// file is buffer_hash.c and every operation is uint32 wrapping.
import helper

let sha_size = 1100000
let sha_data = array_filled_int(1100000, 0)
let sha_hash = array_filled_int(8, 0)

function sha_reset() -> unit {
    sha_hash[0] = 1779033703
    sha_hash[1] = 3144134277
    sha_hash[2] = 1013904242
    sha_hash[3] = 2773480762
    sha_hash[4] = 1359893119
    sha_hash[5] = 2600822924
    sha_hash[6] = 528734635
    sha_hash[7] = 1541459225
    return
}

function sha_digest(size: integer) -> integer {
    sha_reset()
    let mutable i = 0
    while i < size {
        let idx = i % 8
        let mutable hash = sha_hash[idx]
        let mut1 = ((hash << 5) + hash) & 4294967295
        hash = (mut1 + sha_data[i]) & 4294967295
        let mut2 = (hash + ((hash << 10) & 4294967295)) & 4294967295
        sha_hash[idx] = (mut2 ^ (hash >> 6)) & 4294967295
        i = i + 1
    }
    let h0 = sha_hash[0]
    let b0 = (h0 >> 24) & 255
    let b1 = (h0 >> 16) & 255
    let b2 = (h0 >> 8) & 255
    let b3 = h0 & 255
    return (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) & 4294967295
}

function sha_run() -> integer {
    let ch = helper_next_int(256)
    let idx = helper_next_int(sha_size)
    sha_data[idx] = ch
    return sha_digest(sha_size)
}

function main() -> integer {
    helper_reset()
    let mutable i = 0
    while i < sha_size {
        sha_data[i] = helper_next_int(256)
        i = i + 1
    }
    let iterations = 1200
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        if run == warmup { helper_reset() }
        checksum = (checksum + sha_run()) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
