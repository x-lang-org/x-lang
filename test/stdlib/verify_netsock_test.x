import bytes
import errors
import netsock
import testing

function append_u16_be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function ipv6_bytes(groups: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < 8 {
        append_u16_be(out, groups[i])
        i += 1
    }
    return out
}

function main() {
    let le16 = netsock.le16(0x1234)
    testing.equal(bytes.length(le16), 2)
    testing.equal(netsock.byte(le16, 0), 0x34)
    testing.equal(netsock.byte(le16, 1), 0x12)
    testing.equal(netsock.u16(le16, 0), 0x1234)
    testing.equal(netsock.be16(le16, 0), 0x3412)
    let le32 = netsock.le32(0x12345678)
    testing.equal(bytes.length(le32), 4)
    testing.equal(netsock.byte(le32, 0), 0x78)
    testing.equal(netsock.byte(le32, 1), 0x56)
    testing.equal(netsock.byte(le32, 2), 0x34)
    testing.equal(netsock.byte(le32, 3), 0x12)
    testing.equal(netsock.u32(le32, 0), 0x12345678)
    let le64 = netsock.le64(0x0102030405060708)
    testing.equal(bytes.length(le64), 8)
    testing.equal(netsock.byte(le64, 0), 8)
    testing.equal(netsock.byte(le64, 1), 7)
    testing.equal(netsock.byte(le64, 7), 1)
    let short = bytes.from_string("ab")
    testing.equal(netsock.u16(short, 0), 0x6261)
    testing.equal(netsock.u32(short, 0), 0x6261)
    testing.equal(netsock.be16(short, 0), 0x6162)
    testing.equal(netsock.u16(short, 5), 0)
    testing.equal(netsock.u32(short, -4), 0)
    testing.equal(netsock.byte(short, -1), 0)
    testing.equal(netsock.byte(short, 2), 0)
    testing.equal(netsock.hex16(0), "0")
    testing.equal(netsock.hex16(1), "1")
    testing.equal(netsock.hex16(0x0abc), "abc")
    testing.equal(netsock.hex16(0x10), "10")
    testing.equal(netsock.hex16(0xffff), "ffff")
    let ip4 = bytes.new()
    bytes.append(ip4, 9)
    bytes.append(ip4, 192)
    bytes.append(ip4, 168)
    bytes.append(ip4, 1)
    bytes.append(ip4, 1)
    testing.equal(netsock.format_ipv4(ip4, 1), "192.168.1.1")
    testing.equal(netsock.format_ipv4(bytes.new(), 0), "0.0.0.0")
    testing.is_true(netsock.is_ipv4_text("192.168.1.1"))
    testing.is_true(netsock.is_ipv4_text("0.0.0.0"))
    testing.is_false(netsock.is_ipv4_text(""))
    testing.is_false(netsock.is_ipv4_text("1.2.3"))
    testing.is_false(netsock.is_ipv4_text("1.2.3.4.5"))
    testing.is_false(netsock.is_ipv4_text("a.b.c.d"))
    testing.is_false(netsock.is_ipv4_text("1.2.3.4 "))
    testing.equal(netsock.format_ipv6(ipv6_bytes([0x2001, 0x0db8, 0, 0, 0, 0, 0, 1]), 0), "2001:db8::1")
    testing.equal(netsock.format_ipv6(ipv6_bytes([0, 0, 0, 0, 0, 0, 0, 0]), 0), "::")
    testing.equal(netsock.format_ipv6(ipv6_bytes([0, 0, 0, 0, 0, 0, 0, 1]), 0), "::1")
    testing.equal(netsock.format_ipv6(ipv6_bytes([1, 2, 3, 4, 5, 6, 7, 8]), 0), "1:2:3:4:5:6:7:8")
    testing.equal(netsock.format_ipv6(ipv6_bytes([0x2001, 0x0db8, 1, 2, 3, 4, 0, 0]), 0), "2001:db8:1:2:3:4::")
    testing.equal(netsock.format_ipv6(ipv6_bytes([0x2001, 0x0db8, 1, 2, 3, 4, 0, 5]), 0), "2001:db8:1:2:3:4:0:5")
    testing.equal(netsock.format_ipv6(ipv6_bytes([1, 0, 0, 1, 0, 0, 1, 1]), 0), "1::1:0:0:1:1")
    let e_io = netsock.error("io problem")
    testing.equal(e_io.message, "io problem")
    testing.is_true(errors.is_kind(Result.error(problem: e_io), ErrorKind.io_failure))
    let e_invalid = netsock.invalid("bad input")
    testing.equal(e_invalid.message, "bad input")
    testing.is_true(errors.is_kind(Result.error(problem: e_invalid), ErrorKind.invalid_input))
    let e_unsupported = netsock.unsupported("no support")
    testing.equal(e_unsupported.message, "no support")
    testing.is_true(errors.is_kind(Result.error(problem: e_unsupported), ErrorKind.unsupported))
    print("verify_netsock ok")
}
