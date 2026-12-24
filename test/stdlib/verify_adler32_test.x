import adler32
import bytes
import testing

function main() {
    testing.equal(adler32.SIZE, 4)
    testing.equal(adler32.new(), 1)
    testing.equal(adler32.checksum(bytes.new()), 1)
    testing.equal(adler32.checksum(bytes.from_string("abc")), 38600999)
    testing.equal(adler32.checksum(bytes.from_string("Wikipedia")), 300286872)
    testing.equal(adler32.checksum(bytes.from_string("123456789")), 152961502)
    print("verify_adler32 ok")
}
