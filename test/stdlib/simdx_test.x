import simdx
import testing

function main() {
    let iota = simdx.iota(4)
    testing.equal(iota.length(), 4)
    testing.equal(iota[0], 0)
    testing.equal(iota[3], 3)
    let repeated = simdx.repeat(7, 3)
    testing.equal(repeated.length(), 3)
    testing.equal(repeated[2], 7)
    when simdx.extract(iota, 2) is {
        Option.some(value: v) => { testing.equal(v, 2) }
        Option.none => { testing.fail("extract failed") }
    }
    when simdx.extract(iota, 9) is {
        Option.some(value: ignored) => { testing.fail("extract out of range") }
        Option.none => { }
    }
    let joined = simdx.join(iota, [4, 5])
    testing.equal(joined.length(), 6)
    testing.equal(joined[5], 5)
    let interlaced = simdx.interlace([1, 3], [2, 4])
    testing.equal(interlaced.length(), 4)
    testing.equal(interlaced[1], 2)
    let (even, odd) = simdx.deinterlace([10, 11, 12, 13])
    testing.equal(even[0], 10)
    testing.equal(even[1], 12)
    testing.equal(odd[1], 13)
    testing.equal(simdx.count_trues([true, false, true, true]), 3)
    when simdx.first_true([false, false, true, true]) is {
        Option.some(value: at) => { testing.equal(at, 2) }
        Option.none => { testing.fail("first_true failed") }
    }
    when simdx.last_true([true, false, true, false]) is {
        Option.some(value: at) => { testing.equal(at, 2) }
        Option.none => { testing.fail("last_true failed") }
    }
    testing.equal(simdx.count_elements_with_value([1, 2, 1, 1], 1), 3)
    when simdx.first_index_of_value([5, 6, 5], 5) is {
        Option.some(value: at) => { testing.equal(at, 0) }
        Option.none => { testing.fail("first index failed") }
    }
    when simdx.last_index_of_value([5, 6, 5], 5) is {
        Option.some(value: at) => { testing.equal(at, 2) }
        Option.none => { testing.fail("last index failed") }
    }
    let reversed = simdx.reverse_order([1, 2, 3])
    testing.equal(reversed[0], 3)
    testing.equal(reversed[2], 1)
    let rotl = simdx.rotate_elements_left([1, 2, 3, 4], 1)
    testing.equal(rotl[0], 2)
    testing.equal(rotl[3], 1)
    let rotr = simdx.rotate_elements_right([1, 2, 3, 4], 1)
    testing.equal(rotr[0], 4)
    testing.equal(rotr[1], 1)
    let shl = simdx.shift_elements_left([1, 2, 3], 1)
    testing.equal(shl[0], 2)
    testing.equal(shl[2], 0)
    let shr = simdx.shift_elements_right([1, 2, 3], 1)
    testing.equal(shr[0], 0)
    testing.equal(shr[1], 1)
    let scan = simdx.prefix_scan([1, 2, 3, 4])
    testing.equal(scan[0], 1)
    testing.equal(scan[3], 10)
    let prod = simdx.prefix_scan_with_func([2, 3, 4], function(a: integer, b: integer) -> integer { return a * b })
    testing.equal(prod[2], 24)
    let merged = simdx.merge_shift([1, 2, 3], [8, 9, 7], 1)
    testing.equal(merged[0], 9)
    testing.equal(merged[1], 7)
    testing.equal(merged[2], 3)
    testing.equal(simdx.suggest_vector_length(256, 4), 4)
    testing.equal(simdx.suggest_vector_length(2, 8), 2)
    print("simdx ok")
}
