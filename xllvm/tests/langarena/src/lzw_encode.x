// LangArena: Compress::LZWEncode
// Each warm-up/measured iteration LZW-encodes the buffer with a fresh
// dictionary and adds the encoded byte count to the checksum.
import lzw

function main() -> integer {
    let n = 200006
    lz_generate(n)
    let iterations = 85
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        let sz = lz_encode(n)
        checksum = (checksum + sz) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
