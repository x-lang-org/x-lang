import testing
import zigcompressapi
import bytes
function main() {
    let h = zigcompressapi.container_header(1)
    testing.equal(bytes.length(h), 10)
    let z = zigcompressapi.container_header(2)
    testing.equal(bytes.length(z), 2)
    testing.equal(zigcompressapi.container_size(1), 18)
    let state = zigcompressapi.hasher_init(2)
    zigcompressapi.hasher_update(state, bytes.from_string("hello"))
    let out = bytes.new(0)
    zigcompressapi.hasher_write_footer(state, out)
    testing.equal(bytes.length(out), 4)
    let state2 = zigcompressapi.hasher_init(1)
    zigcompressapi.hasher_update(state2, bytes.from_string("hello"))
    let out2 = bytes.new(0)
    zigcompressapi.hasher_write_footer(state2, out2)
    testing.equal(bytes.length(out2), 8)
    let block = bytes.new(0)
    bytes.append_byte_times(block, 0, 512)
    testing.equal(zigcompressapi.tar_chksum(block), 256)
    print("zigcompressapi probe ok")
}
