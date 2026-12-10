// LangArena: Hash::CRC32 (port of the LangArena C reference, MIT).
// The buffer is generated once before warm-up; each run mutates one byte
// from the RNG, computes CRC32 over the whole buffer and accumulates it.
import helper

let crc_size = 1200000
let crc_data = array_filled_int(1200000, 0)

function crc32_digest(size: integer) -> integer {
    let mutable crc = 4294967295
    let mutable i = 0
    while i < size {
        crc = (crc ^ crc_data[i]) & 4294967295
        let mutable j = 0
        while j < 8 {
            if (crc & 1) == 1 {
                crc = ((crc >> 1) ^ 3988292384) & 4294967295
            } else {
                crc = crc >> 1
            }
            j = j + 1
        }
        i = i + 1
    }
    return (crc ^ 4294967295) & 4294967295
}

function crc_run() -> integer {
    let ch = helper_next_int(256)
    let idx = helper_next_int(crc_size)
    crc_data[idx] = ch
    return crc32_digest(crc_size)
}

function main() -> integer {
    helper_reset()
    let mutable i = 0
    while i < crc_size {
        crc_data[i] = helper_next_int(256)
        i = i + 1
    }
    let iterations = 98
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        if run == warmup { helper_reset() }
        checksum = (checksum + crc_run()) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
