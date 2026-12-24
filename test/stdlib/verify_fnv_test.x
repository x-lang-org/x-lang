import bytes
import fnv
import testing

function expect128(value: Fnv128, hi: integer, lo: integer) {
    testing.equal(value.hi, hi)
    testing.equal(value.lo, lo)
}

function main() {
    testing.equal(fnv.OFFSET_32, 2166136261)
    testing.equal(fnv.PRIME_32, 16777619)
    testing.equal(fnv.OFFSET_64, -3750763034362895579)
    testing.equal(fnv.PRIME_64, 1099511628211)
    testing.equal(fnv.new_32(), 2166136261)
    testing.equal(fnv.new_32a(), 2166136261)
    testing.equal(fnv.new_64(), -3750763034362895579)
    testing.equal(fnv.new_64a(), -3750763034362895579)
    expect128(fnv.new_128(), 7809847782465536322, 7113472399480571277)
    expect128(fnv.new_128a(), 7809847782465536322, 7113472399480571277)
    let empty = bytes.new()
    testing.equal(fnv.hash32(empty), 2166136261)
    testing.equal(fnv.hash32a(empty), 2166136261)
    testing.equal(fnv.hash64(empty), -3750763034362895579)
    testing.equal(fnv.hash64a(empty), -3750763034362895579)
    expect128(fnv.hash128(empty), 7809847782465536322, 7113472399480571277)
    expect128(fnv.hash128a(empty), 7809847782465536322, 7113472399480571277)
    let digits = bytes.from_string("123456789")
    testing.equal(fnv.hash32(digits), 605325334)
    testing.equal(fnv.hash32a(digits), 3146166556)
    testing.equal(fnv.hash64(digits), -6399619235874007338)
    testing.equal(fnv.hash64a(digits), 492395637191921148)
    expect128(fnv.hash128(digits), -8364824482266500337, -3164852196916584346)
    expect128(fnv.hash128a(digits), -2725448942161173416, 6760788222696084740)
    let a = bytes.from_string("a")
    testing.equal(fnv.write(fnv.OFFSET_32, a, 32, true), 3826002220)
    testing.equal(fnv.write(fnv.OFFSET_32, a, 32, false), 84696446)
    testing.equal(fnv.write(fnv.OFFSET_64, a, 64, true), -5808556873153909620)
    testing.equal(fnv.write(fnv.OFFSET_64, a, 64, false), -5808590958014384194)
    expect128(fnv.hash128(a), -3303166674574078801, 8687772917524206622)
    expect128(fnv.hash128a(a), -3303166672980243281, 8687772917524236644)
    print("verify_fnv ok")
}
