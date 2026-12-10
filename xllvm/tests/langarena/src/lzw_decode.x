// LangArena: Compress::LZWDecode
// Prepare encodes the buffer once; every warm-up/measured iteration decodes
// the encoded stream and adds the decoded size.  A byte-identical final
// decode adds 100000 once.
import lzw

function main() -> integer {
    let n = 1000007
    lz_generate(n)
    let encsz = lz_encode(n)
    let iterations = 1600
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        let dsz = lz_decode()
        checksum = (checksum + dsz) & 4294967295
        run = run + 1
    }
    let mutable eq = 1
    let mutable i = 0
    while i < n {
        if lz_dec[i] != lz_data[i] { eq = 0 }
        i = i + 1
    }
    if eq == 1 { checksum = (checksum + 100000) & 4294967295 }
    print_checksum(checksum)
    return 0
}
