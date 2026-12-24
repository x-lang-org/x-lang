import hashx
import bytes
import testing

function main() {
    testing.equal(hashx.murmur2_32(bytes.from_string("")), 0xedd39288)
    testing.equal(hashx.murmur2_32(bytes.from_string("hello")), 0xc4fffffd)
    testing.equal(hashx.murmur2_32(bytes.from_string("abcdefghijklmnopqrstuvwxyz0123456789")), 0xcbbe0adc)
    testing.equal(hashx.murmur3_32(bytes.from_string("")), 0x24e76f9f)
    testing.equal(hashx.murmur3_32(bytes.from_string("hello")), 0xfb2ab005)
    testing.equal(hashx.murmur3_32(bytes.from_string("abcdefghijklmnopqrstuvwxyz0123456789")), 0x714f1db6)
    testing.equal(hashx.murmur2_uint32(0x12345678), 0xfafd90f7)
    testing.equal(hashx.murmur2_uint64(0x1234567812345678), 0x0bf181cd)
    testing.equal(hashx.murmur3_uint32(0x12345678), 0x44404e52)
    testing.equal(hashx.murmur3_uint64(0x1234567812345678), 0xca0d5b70)
    print("hashx ok")
}
