// LangArena: Compress::HuffEncode
// Each warm-up/measured iteration recomputes frequencies, rebuilds the
// Huffman tree, and adds the encoded byte count to the checksum.
import huffman

function main() -> integer {
    let n = 1000002
    hf_generate(n)
    let iterations = 200
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        hf_count_freq(n)
        hf_root = hf_build()
        hf_make_codes(hf_root, 0, 0)
        let sz = hf_encode(n)
        checksum = (checksum + sz) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
