import errors
import network
import netaddr
import testing

function main() {
    let v4 = netaddr.ipv4_new(192, 168, 1, 10)
    when v4 is {
        Result.ok(value: addr) => {
            testing.equal(network.ip_text(addr), "192.168.1.10")
            testing.is_true(netaddr.ipv4_is_private(addr))
            testing.is_false(netaddr.ipv4_is_global(addr))
            let octets = netaddr.ipv4_octets(addr)
            testing.equal(octets[0], 192)
            testing.equal(octets[3], 10)
            let bits = netaddr.ipv4_to_bits(addr)
            let back = netaddr.ipv4_from_bits(bits)
            when back is {
                Result.ok(value: other) => { testing.is_true(network.ip_equal(addr, other)) }
                Result.error(problem: e) => { testing.fail("from_bits failed") }
            }
            let mapped = netaddr.ipv4_to_ipv6_mapped(addr)
            when mapped is {
                Result.ok(value: v6) => {
                    testing.is_true(netaddr.ipv6_is_ipv4_mapped(v6))
                    let segs = netaddr.ipv6_segments(v6)
                    testing.equal(segs.length(), 8)
                    testing.equal(segs[7], 0x010a)
                    let back4 = netaddr.ipv6_to_ipv4_mapped(v6)
                    when back4 is {
                        Result.ok(value: v4b) => { testing.is_true(network.ip_equal(addr, v4b)) }
                        Result.error(problem: e) => { testing.fail("to_ipv4_mapped failed") }
                    }
                }
                Result.error(problem: e) => { testing.fail("mapped failed") }
            }
            let socket = netaddr.socket_new(addr, 8080)
            when socket is {
                Result.ok(value: sa) => {
                    testing.equal(netaddr.socket_port(sa), 8080)
                    testing.is_true(netaddr.socket_is_ipv4(sa))
                    let parsed = netaddr.socket_parse_ascii("192.168.1.10:8080")
                    when parsed is {
                        Result.ok(value: sa2) => { testing.equal(netaddr.socket_port(sa2), 8080) }
                        Result.error(problem: e) => { testing.fail("parse socket failed") }
                    }
                }
                Result.error(problem: e) => { testing.fail("socket failed") }
            }
        }
        Result.error(problem: e) => { testing.fail("ipv4_new failed") }
    }
    let v6 = netaddr.ipv6_new(0x2001, 0xdb8, 0, 0, 0, 0, 0, 1)
    when v6 is {
        Result.ok(value: addr) => {
            testing.is_true(netaddr.ipv6_is_documentation(addr))
            testing.is_true(netaddr.ip_is_v6(addr))
            testing.equal(netaddr.ip_octets(addr).length(), 16)
        }
        Result.error(problem: e) => { testing.fail("ipv6_new failed") }
    }
    let local = netaddr.ipv6_new(0, 0, 0, 0, 0, 0, 0, 1)
    when local is {
        Result.ok(value: addr) => {
            testing.is_true(netaddr.ipv6_is_loopback(addr))
            testing.is_true(netaddr.ip_is_global(addr) == false)
        }
        Result.error(problem: e) => { testing.fail("loopback failed") }
    }
    let parsed_socket = netaddr.socket_parse_ascii("[::1]:443")
    when parsed_socket is {
        Result.ok(value: sa) => {
            testing.equal(netaddr.socket_port(sa), 443)
            testing.is_true(netaddr.socket_is_ipv6(sa))
        }
        Result.error(problem: e) => { testing.fail("v6 socket parse failed") }
    }
}
