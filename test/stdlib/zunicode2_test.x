import testing
import bytes
import zunicode2

function main() {
    let b = zunicode2.wtf8_encode(0x1f600)
    testing.equal(bytes.length(b), 4)
    let (cp, next) = zunicode2.wtf8_decode(b, 0)
    testing.equal(cp, 0x1f600)
    testing.equal(next, 4)
    let units = bytes.new()
    bytes.append(units, 0x3d)
    bytes.append(units, 0xd8)
    bytes.append(units, 0x00)
    bytes.append(units, 0xde)
    let w = zunicode2.wtf16_le_to_wtf8(units)
    testing.equal(bytes.length(w), 4)
    testing.is_true(zunicode2.wtf8_validate_slice(w))
    let back = zunicode2.wtf8_to_wtf16_le(w)
    testing.equal(bytes.length(back), 4)
    print("zunicode2 ok")
}
