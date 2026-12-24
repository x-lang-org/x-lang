import testing
import zsimdalg

function main() {
    let idx = zsimdalg.vector_index_type(8)
    testing.equal(idx.bits, 3)
    testing.equal(idx.name, "u3")
    let cnt = zsimdalg.vector_count_type(8)
    testing.equal(cnt.bits, 4)
    testing.equal(cnt.name, "u4")
    print("zsimdalg ok")
}
