// LangArena: Compress::ArithEncode
// Each warm-up/measured iteration recomputes frequencies and range-encodes
// the buffer, adding the encoded byte count to the checksum.
import arith

function main() -> integer {
    let n = 100004
    ar_generate(n)
    let iterations = 500
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        ar_count_freq(n)
        let sz = ar_encode(n)
        checksum = (checksum + sz) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
