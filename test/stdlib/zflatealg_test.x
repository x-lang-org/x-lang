import testing
import bytes
import zflatealg

function main() {
    let w0 = zflatealg.bitwriter_new()
    let w1 = zflatealg.write_bits(w0, 5, 3)
    let w2 = zflatealg.write_bits(w1, 31, 5)
    testing.equal(w2.buffered_n, 0)
    testing.equal(bytes.length(w2.data), 1)
    when bytes.get(w2.data, 0) is {
        Option.some(value: b) => { testing.equal(b, 253) }
        Option.none => { testing.fail("missing byte") }
    }
    let wf = zflatealg.bitwriter_new()
    let w3 = zflatealg.write_bits(wf, 5, 3)
    let w4 = zflatealg.byte_align(w3)
    testing.equal(bytes.length(w4.data), 1)
    testing.equal(w4.buffered_n, 0)
    testing.equal(zflatealg.block_header_int(true, 1), 3)
    testing.equal(zflatealg.dynamic_int(true, 2, 1, 2, 3), 5 + 8 + 512 + 24576)
    testing.equal(zflatealg.packed_container_val(false, 0), "gzip")
    testing.equal(zflatealg.packed_container_val(true, 1), "raw")
    testing.is_true(zflatealg.node_smaller(1, 2, 2, 2))
    testing.equal(zflatealg.optional_u15_int(12, true), 32780)
    print("zflatealg ok")
}
