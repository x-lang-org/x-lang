import bytes
import hash
import testing

function main() {
    let data = bytes.from_string("123456789")
    testing.equal(hash.crc32(data), 3421780262)
    testing.equal(hash.crc32c(data), 3808858755)
    testing.equal(hash.crc32_koopman(data), 759025838)
    let first = bytes.from_string("1234")
    let second = bytes.from_string("56789")
    testing.equal(hash.crc32_update(hash.crc32(first), second), 3421780262)
    testing.equal(hash.crc32c_update(hash.crc32c(first), second), 3808858755)
    print("hash extras ok")
}
