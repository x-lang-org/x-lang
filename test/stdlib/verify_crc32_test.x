import bytes
import crc32
import testing

function main() {
    testing.equal(crc32.IEEE, 0)
    testing.equal(crc32.CASTAGNOLI, 1)
    testing.equal(crc32.KOOPMAN, 2)
    testing.equal(crc32.SIZE, 4)
    testing.equal(crc32.IEEE_TABLE, 0)
    testing.equal(crc32.CASTAGNOLI_TABLE, 1)
    testing.equal(crc32.KOOPMAN_TABLE, 2)
    let data = bytes.from_string("123456789")
    testing.equal(crc32.checksum(data), 3421780262)
    testing.equal(crc32.checksum(data, crc32.CASTAGNOLI), 3808858755)
    testing.equal(crc32.checksum(data, crc32.KOOPMAN), 759025838)
    testing.equal(crc32.checksum(data, 99), 3421780262)
    testing.equal(crc32.checksum(bytes.new()), 0)
    testing.equal(crc32.checksum_ieee(data), 3421780262)
    let first = bytes.from_string("1234")
    let second = bytes.from_string("56789")
    testing.equal(crc32.update(crc32.checksum(first), second), 3421780262)
    testing.equal(crc32.update(crc32.checksum(first, crc32.CASTAGNOLI), second, crc32.CASTAGNOLI), 3808858755)
    testing.equal(crc32.update(crc32.checksum(first, crc32.KOOPMAN), second, crc32.KOOPMAN), 759025838)
    testing.equal(crc32.make_table(0x82f63b78), 1)
    testing.equal(crc32.make_table(0xeb31d82e), 2)
    testing.equal(crc32.make_table(0xedb88320), 0)
    testing.equal(crc32.make_table(12345), 0)
    testing.equal(crc32.new(42), 42)
    testing.equal(crc32.new(42, crc32.CASTAGNOLI), 42)
    testing.equal(crc32.new_ieee(), 0)
    print("verify_crc32 ok")
}
