import bytes
import crc64
import hash
import testing

function main() {
    testing.equal(crc64.ISO, 0)
    testing.equal(crc64.ECMA, 1)
    testing.equal(crc64.SIZE, 8)
    testing.equal(crc64.poly(crc64.ISO), -2882303761517117440)
    testing.equal(crc64.poly(crc64.ECMA), -3932672073523589310)
    testing.equal(crc64.poly(7), -2882303761517117440)
    let data = bytes.from_string("123456789")
    // CRC-64/ISO check value and CRC-64/ECMA-182 (XZ) check value.
    testing.equal(crc64.checksum(data, crc64.ISO), -5113460487230320639)
    testing.equal(crc64.checksum(data, crc64.ECMA), -7395533204333446662)
    testing.equal(crc64.checksum(data), -5113460487230320639)
    testing.equal(crc64.checksum(data, crc64.ECMA), hash.crc64(data))
    testing.equal(crc64.checksum(bytes.new()), 0)
    let first = bytes.from_string("1234")
    let second = bytes.from_string("56789")
    testing.equal(crc64.update(crc64.checksum(first, crc64.ISO), second, crc64.ISO), -5113460487230320639)
    testing.equal(crc64.update(crc64.checksum(first, crc64.ECMA), second, crc64.ECMA), -7395533204333446662)
    testing.equal(crc64.make_table(0xc96c5795d7870f42), 1)
    testing.equal(crc64.make_table(0xd800000000000000), 0)
    testing.equal(crc64.new(99), 99)
    print("verify_crc64 ok")
}
