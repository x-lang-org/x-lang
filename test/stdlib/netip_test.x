import bytes
import netip
import testing

function expect_addr_parse(text: string) -> IpAddress {
    when netip.parse_addr(text) is {
        Result.ok(value: ip) => { return ip }
        Result.error(problem: e) => { testing.fail("parse_addr " + text + ": " + e.message) }
    }
    return IpAddress(text: "", family: IpFamily.ipv4)
}

function expect_bad_addr(text: string, label: string) {
    let result = netip.parse_addr(text)
    let mutable failed = false
    when result is {
        Result.error(problem: _) => { failed = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(failed, label)
}

function main() {
    let v4 = expect_addr_parse("192.168.1.10")
    testing.is_true(netip.addr_is_valid(v4), "v4 valid")
    testing.is_true(netip.addr_is4(v4), "v4 is4")
    testing.is_true(not netip.addr_is6(v4), "v4 not is6")
    testing.is_true(not netip.addr_is4_in6(v4), "v4 not 4in6")
    testing.equal(netip.addr_string(v4), "192.168.1.10", "v4 string")
    testing.equal(netip.addr_bit_length(v4), 32, "v4 bitlen")
    testing.equal(netip.addr_string_expanded(v4), "192.168.1.10", "v4 expanded")
    testing.equal(netip.addr_zone(v4), "", "v4 zone")
    testing.equal(bytes.length(netip.addr_as4(v4)), 4, "v4 as4 len")
    testing.equal(bytes.length(netip.addr_as16(v4)), 16, "v4 as16 len")
    testing.equal(_runtime_bytes_get(netip.addr_as16(v4), 10) & 255, 255, "v4 as16 ffff")
    testing.equal(bytes.length(netip.addr_as_slice(v4)), 4, "v4 slice len")
    testing.is_true(netip.addr_is_private(v4), "v4 private")
    testing.is_true(netip.addr_is_global_unicast(v4), "v4 global unicast")
    testing.is_true(not netip.addr_is_multicast(v4), "v4 not multicast")
    testing.is_true(not netip.addr_is_loopback(v4), "v4 not loopback")
    testing.is_true(not netip.addr_is_unspecified(v4), "v4 not unspecified")

    let v6 = expect_addr_parse("2001:DB8:0:0:0:0:0:1")
    testing.is_true(netip.addr_is6(v6), "v6 is6")
    testing.equal(netip.addr_string(v6), "2001:db8::1", "v6 compressed canonical")
    testing.equal(netip.addr_string_expanded(v6), "2001:0db8:0000:0000:0000:0000:0000:0001", "v6 expanded")
    testing.equal(netip.addr_bit_length(v6), 128, "v6 bitlen")
    testing.is_true(netip.addr_is_global_unicast(v6), "v6 global unicast")
    testing.equal(bytes.length(netip.addr_as16(v6)), 16, "v6 as16 len")
    testing.equal(_runtime_bytes_get(netip.addr_as16(v6), 0) & 255, 0x20, "v6 as16 first byte")
    testing.equal(bytes.length(netip.addr_as_slice(v6)), 16, "v6 slice len")

    let mapped = expect_addr_parse("::ffff:192.0.2.128")
    testing.is_true(netip.addr_is6(mapped), "mapped is6")
    testing.is_true(netip.addr_is4_in6(mapped), "mapped is4in6")
    testing.equal(netip.addr_string(mapped), "::ffff:192.0.2.128", "mapped string")
    testing.equal(netip.addr_string(netip.addr_unmap(mapped)), "192.0.2.128", "mapped unmap")
    testing.equal(_runtime_bytes_get(netip.addr_as4(mapped), 0) & 255, 192, "mapped as4")
    testing.equal(bytes.length(netip.addr_as_slice(mapped)), 16, "mapped slice len")

    let zoned = expect_addr_parse("fe80::1%eth0")
    testing.equal(netip.addr_zone(zoned), "eth0", "zone")
    testing.equal(netip.addr_string(zoned), "fe80::1%eth0", "zoned string")
    testing.equal(netip.addr_string_expanded(zoned), "fe80:0000:0000:0000:0000:0000:0000:0001%eth0", "zoned expanded")
    testing.is_true(netip.addr_is_link_local_unicast(zoned), "link local unicast")
    let rezoned = netip.addr_with_zone(zoned, "en0")
    testing.equal(netip.addr_zone(rezoned), "en0", "with zone")
    testing.equal(netip.addr_zone(netip.addr_with_zone(v4, "x")), "", "with zone ignored for v4")

    testing.is_true(netip.addr_is_loopback(expect_addr_parse("127.0.0.1")), "v4 loopback")
    testing.is_true(netip.addr_is_loopback(expect_addr_parse("::1")), "v6 loopback")
    testing.is_true(netip.addr_is_unspecified(expect_addr_parse("0.0.0.0")), "v4 unspecified")
    testing.is_true(netip.addr_is_unspecified(expect_addr_parse("::")), "v6 unspecified")
    testing.is_true(netip.addr_is_private(expect_addr_parse("10.1.2.3")), "10 private")
    testing.is_true(netip.addr_is_private(expect_addr_parse("172.16.5.4")), "172.16 private")
    testing.is_true(not netip.addr_is_private(expect_addr_parse("172.32.5.4")), "172.32 not private")
    testing.is_true(netip.addr_is_private(expect_addr_parse("192.168.0.1")), "192.168 private")
    testing.is_true(netip.addr_is_private(expect_addr_parse("fc00::1")), "fc00 private")
    testing.is_true(netip.addr_is_multicast(expect_addr_parse("224.0.0.1")), "v4 multicast")
    testing.is_true(netip.addr_is_link_local_multicast(expect_addr_parse("224.0.0.1")), "v4 link local multicast")
    testing.is_true(netip.addr_is_multicast(expect_addr_parse("ff02::1")), "v6 multicast")
    testing.is_true(netip.addr_is_link_local_multicast(expect_addr_parse("ff02::1")), "v6 link local multicast")
    testing.is_true(netip.addr_is_interface_local_multicast(expect_addr_parse("ff01::1")), "v6 interface local multicast")

    // Ordering and arithmetic.
    let a = expect_addr_parse("192.168.1.10")
    let b = expect_addr_parse("192.168.1.11")
    testing.equal(netip.addr_compare(a, b), -1, "compare less")
    testing.equal(netip.addr_compare(b, a), 1, "compare greater")
    testing.equal(netip.addr_compare(a, a), 0, "compare equal")
    testing.is_true(netip.addr_less(a, b), "less")
    testing.is_true(netip.addr_less(expect_addr_parse("1.2.3.4"), expect_addr_parse("::1")), "v4 sorts before v6")
    testing.equal(netip.addr_string(netip.addr_next(a)), "192.168.1.11", "next v4")
    testing.equal(netip.addr_string(netip.addr_prev(a)), "192.168.1.9", "prev v4")
    testing.is_true(not netip.addr_is_valid(netip.addr_next(expect_addr_parse("255.255.255.255"))), "next v4 overflow invalid")
    testing.is_true(not netip.addr_is_valid(netip.addr_prev(expect_addr_parse("0.0.0.0"))), "prev v4 underflow invalid")
    testing.equal(netip.addr_string(netip.addr_next(expect_addr_parse("::"))), "::1", "next v6")
    testing.equal(netip.addr_string(netip.addr_prev(expect_addr_parse("::1"))), "::", "prev v6")
    testing.equal(netip.addr_string(netip.addr_next(expect_addr_parse("192.168.0.255"))), "192.168.1.0", "next v4 carry")

    // Constructors.
    testing.equal(netip.addr_string(netip.addr_from4(netip_bytes([10, 0, 0, 5]))), "10.0.0.5", "addr_from4")
    let sixteen = netip_bytes([0x20, 0x01, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
    testing.equal(netip.addr_string(netip.addr_from16(sixteen)), "2001::1", "addr_from16")
    testing.equal(netip.addr_string(netip.addr_from_slice(netip_bytes([1, 2, 3, 4]))), "1.2.3.4", "addr_from_slice v4")
    testing.is_true(netip.addr_is_valid(netip.addr_from_slice(netip_bytes([1, 2, 3, 4]))), "addr_from_slice valid")
    testing.is_true(not netip.addr_is_valid(netip.addr_from_slice(netip_bytes([1, 2, 3]))), "addr_from_slice invalid len")
    testing.equal(netip.addr_string(netip.ipv4_unspecified()), "0.0.0.0", "ipv4 unspecified const")
    testing.equal(netip.addr_string(netip.ipv6_unspecified()), "::", "ipv6 unspecified const")
    testing.equal(netip.addr_string(netip.ipv6_loopback()), "::1", "ipv6 loopback const")
    testing.equal(netip.addr_string(netip.ipv6_link_local_all_nodes()), "ff02::1", "link local all nodes")
    testing.equal(netip.addr_string(netip.ipv6_link_local_all_routers()), "ff02::2", "link local all routers")

    // Parse failures.
    expect_bad_addr("1.2.3", "bad short v4")
    expect_bad_addr("1.2.3.256", "bad range v4")
    expect_bad_addr("01.2.3.4", "bad leading zero v4")
    expect_bad_addr("2001::db8::1", "double compression invalid")
    expect_bad_addr("1:2:3:4:5:6:7:8:9", "too many groups")
    expect_bad_addr("1:2:3:4:5:6:7", "too few groups")
    expect_bad_addr("fe80::1%", "empty zone invalid")
    expect_bad_addr("", "empty invalid")
    expect_bad_addr("1.2.3.4%eth0", "v4 zone invalid")

    // Text and binary marshaling for Addr.
    let mb = netip.addr_marshal_binary(v4)
    when mb is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 4, "v4 binary len")
            when netip.addr_unmarshal_binary(data) is {
                Result.ok(value: decoded) => { testing.equal(netip.addr_string(decoded), "192.168.1.10", "v4 binary roundtrip") }
                Result.error(problem: e) => { testing.fail("v4 binary decode: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when netip.addr_marshal_binary(zoned) is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 16 + 4, "zoned binary len")
            when netip.addr_unmarshal_binary(data) is {
                Result.ok(value: decoded) => { testing.equal(netip.addr_string(decoded), "fe80::1%eth0", "zoned binary roundtrip") }
                Result.error(problem: e) => { testing.fail("zoned binary decode: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when netip.addr_marshal_binary(IpAddress(text: "", family: IpFamily.ipv4)) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0, "invalid binary empty") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when netip.addr_unmarshal_binary(netip_bytes([1, 2, 3])) is {
        Result.ok(value: _) => { testing.fail("bad binary len accepted") }
        Result.error(problem: _) => { }
    }
    when netip.addr_marshal_text(v6) is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 11, "v6 text len")
            when netip.addr_unmarshal_text(data) is {
                Result.ok(value: decoded) => { testing.equal(netip.addr_string(decoded), "2001:db8::1", "text roundtrip") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when netip.addr_marshal_text(IpAddress(text: "", family: IpFamily.ipv4)) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0, "invalid marshal text empty") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let appended = netip.addr_append_to(v4, bytes.from_string("ip="))
    testing.equal(netip_bytes_to_text_check(appended), "ip=192.168.1.10", "append_to")
    when netip.addr_append_text(v4, bytes.from_string("x:")) is {
        Result.ok(value: data) => { testing.equal(netip_bytes_to_text_check(data), "x:192.168.1.10", "append_text") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when netip.addr_append_binary(v4, bytes.from_string("ab")) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 6, "append_binary len") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Prefix behavior.
    when netip.parse_prefix("192.168.1.5/24") is {
        Result.error(problem: e) => { testing.fail("parse prefix: " + e.message) }
        Result.ok(value: prefix) => {
            testing.is_true(netip.prefix_is_valid(prefix), "prefix valid")
            testing.equal(netip.prefix_bits(prefix), 24, "prefix bits")
            testing.equal(netip.addr_string(netip.prefix_addr(prefix)), "192.168.1.5", "prefix addr keeps host bits")
            testing.equal(netip.prefix_string(prefix), "192.168.1.5/24", "prefix string")
            let masked = netip.prefix_masked(prefix)
            testing.equal(netip.prefix_string(masked), "192.168.1.0/24", "prefix masked")
            testing.is_true(netip.prefix_contains(prefix, expect_addr_parse("192.168.1.200")), "prefix contains")
            testing.is_true(not netip.prefix_contains(prefix, expect_addr_parse("192.168.2.1")), "prefix not contains")
            testing.is_true(not netip.prefix_contains(prefix, expect_addr_parse("2001:db8::1")), "prefix family mismatch")
            testing.is_true(not netip.prefix_contains(prefix, expect_addr_parse("fe80::1%eth0")), "prefix zoned not contained")
            testing.is_true(not netip.prefix_is_single_ip(prefix), "prefix not single")
            when netip.parse_prefix("192.168.2.0/24") is {
                Result.ok(value: other) => {
                    testing.is_true(not netip.prefix_overlaps(prefix, other), "prefixes disjoint")
                    testing.equal(netip.prefix_compare(prefix, other), -1, "prefix compare")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when netip.parse_prefix("192.168.1.128/25") is {
                Result.ok(value: inner) => {
                    testing.is_true(netip.prefix_overlaps(prefix, inner), "prefixes overlap")
                    testing.is_true(netip.prefix_contains(prefix, expect_addr_parse("192.168.1.200")), "narrow contains")
                    testing.is_true(not netip.prefix_contains(inner, expect_addr_parse("192.168.1.1")), "narrow excludes")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when netip.prefix_marshal_text(prefix) is {
                Result.ok(value: data) => {
                    testing.equal(netip_bytes_to_text_check(data), "192.168.1.5/24", "prefix marshal text")
                    when netip.prefix_unmarshal_text(data) is {
                        Result.ok(value: decoded) => { testing.equal(netip.prefix_string(decoded), "192.168.1.5/24", "prefix text roundtrip") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when netip.prefix_marshal_binary(prefix) is {
                Result.ok(value: data) => {
                    testing.equal(bytes.length(data), 5, "prefix binary len")
                    testing.equal(_runtime_bytes_get(data, 4) & 255, 24, "prefix binary bits byte")
                    when netip.prefix_unmarshal_binary(data) is {
                        Result.ok(value: decoded) => { testing.equal(netip.prefix_string(decoded), "192.168.1.5/24", "prefix binary roundtrip") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
    }
    when netip.parse_prefix("2001:db8::/32") is {
        Result.ok(value: prefix) => {
            testing.equal(netip.prefix_string(prefix), "2001:db8::/32", "v6 prefix string")
            testing.equal(netip.prefix_string(netip.prefix_masked(prefix)), "2001:db8::/32", "v6 prefix masked")
            testing.is_true(netip.prefix_contains(prefix, expect_addr_parse("2001:db8:1234::1")), "v6 prefix contains")
            testing.equal(netip.prefix_string(netip.prefix_from(expect_addr_parse("10.0.0.1"), 32)), "10.0.0.1/32", "prefix_from single")
            testing.is_true(netip.prefix_is_single_ip(netip.prefix_from(expect_addr_parse("10.0.0.1"), 32)), "single ip prefix")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_prefix = netip.prefix_from(expect_addr_parse("10.0.0.1"), 33)
    testing.is_true(not netip.prefix_is_valid(bad_prefix), "prefix_from out of range invalid")
    testing.equal(netip.prefix_bits(bad_prefix), -1, "prefix_from invalid bits -1")
    when netip.parse_prefix("192.168.1.0/33") is {
        Result.ok(value: _) => { testing.fail("bad prefix bits accepted") }
        Result.error(problem: _) => { }
    }
    when netip.parse_prefix("fe80::1%eth0/64") is {
        Result.ok(value: _) => { testing.fail("zoned prefix accepted") }
        Result.error(problem: _) => { }
    }
    let p_bad = netip.addr_prefix(expect_addr_parse("10.0.0.1"), 40)
    when p_bad is {
        Result.ok(value: _) => { testing.fail("addr_prefix accepted >32") }
        Result.error(problem: _) => { }
    }

    // AddrPort behavior (SocketAddress).
    when netip.parse_addr_port("192.0.2.1:443") is {
        Result.error(problem: e) => { testing.fail("parse addrport: " + e.message) }
        Result.ok(value: ap) => {
            testing.is_true(netip.addr_port_is_valid(ap), "addrport valid")
            testing.equal(netip.addr_port_port(ap), 443, "addrport port")
            testing.equal(netip.addr_string(netip.addr_port_addr(ap)), "192.0.2.1", "addrport addr")
            testing.equal(netip.addr_port_string(ap), "192.0.2.1:443", "addrport string")
            testing.equal(netip_bytes_to_text_check(netip.addr_port_append_to(ap, bytes.from_string(">"))), ">192.0.2.1:443", "addrport append_to")
            when netip.addr_port_marshal_text(ap) is {
                Result.ok(value: data) => {
                    testing.equal(netip_bytes_to_text_check(data), "192.0.2.1:443", "addrport marshal text")
                    when netip.addr_port_unmarshal_text(data) is {
                        Result.ok(value: decoded) => { testing.equal(decoded.port, 443, "addrport text port") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when netip.addr_port_marshal_binary(ap) is {
                Result.ok(value: data) => {
                    testing.equal(bytes.length(data), 6, "addrport binary len")
                    testing.equal(_runtime_bytes_get(data, 4) & 255, 0xbb, "addrport port low byte")
                    testing.equal(_runtime_bytes_get(data, 5) & 255, 0x01, "addrport port high byte")
                    when netip.addr_port_unmarshal_binary(data) is {
                        Result.ok(value: decoded) => {
                            testing.equal(netip.addr_port_port(decoded), 443, "addrport binary port")
                            testing.equal(netip.addr_string(decoded.ip), "192.0.2.1", "addrport binary addr")
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
    }
    when netip.parse_addr_port("[2001:db8::1]:8443") is {
        Result.ok(value: ap) => {
            testing.equal(netip.addr_port_string(ap), "[2001:db8::1]:8443", "v6 addrport string")
            testing.equal(ap.port, 8443, "v6 addrport port")
            when netip.addr_port_marshal_binary(ap) is {
                Result.ok(value: data) => {
                    testing.equal(bytes.length(data), 18, "v6 addrport binary len")
                    when netip.addr_port_unmarshal_binary(data) is {
                        Result.ok(value: decoded) => { testing.equal(netip.addr_port_string(decoded), "[2001:db8::1]:8443", "v6 addrport binary roundtrip") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when netip.parse_addr_port("[fe80::1%eth0]:80") is {
        Result.ok(value: ap) => {
            testing.equal(netip.addr_port_string(ap), "[fe80::1%eth0]:80", "zoned addrport string")
            when netip.addr_port_marshal_binary(ap) is {
                Result.ok(value: data) => {
                    when netip.addr_port_unmarshal_binary(data) is {
                        Result.ok(value: decoded) => { testing.equal(netip.addr_port_string(decoded), "[fe80::1%eth0]:80", "zoned addrport binary roundtrip") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_ap1 = netip.parse_addr_port("192.0.2.1")
    let mutable bad_ap1_failed = false
    when bad_ap1 is {
        Result.error(problem: _) => { bad_ap1_failed = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_ap1_failed, "addrport missing port rejected")
    let bad_ap2 = netip.parse_addr_port("192.0.2.1:70000")
    let mutable bad_ap2_failed = false
    when bad_ap2 is {
        Result.error(problem: _) => { bad_ap2_failed = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_ap2_failed, "addrport bad port rejected")
    let ap_a = netip.addr_port_from(expect_addr_parse("1.2.3.4"), 80)
    let ap_b = netip.addr_port_from(expect_addr_parse("1.2.3.4"), 81)
    testing.equal(netip.addr_port_compare(ap_a, ap_b), -1, "addrport compare port")
    testing.equal(netip.addr_port_compare(ap_a, ap_a), 0, "addrport compare equal")
    let mu = netip.must_parse_addr("10.0.0.1")
    testing.equal(netip.addr_string(mu), "10.0.0.1", "must_parse_addr")
    let mp = netip.must_parse_prefix("10.0.0.0/8")
    testing.equal(netip.prefix_string(mp), "10.0.0.0/8", "must_parse_prefix")
    let map = netip.must_parse_addr_port("10.0.0.1:25")
    testing.equal(map.port, 25, "must_parse_addr_port")
    print("netip ok")
}

function netip_bytes(items: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < items.length() {
        bytes.append(out, items[i])
        i += 1
    }
    return out
}

function netip_bytes_to_text_check(data: Bytes) -> string {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return ""
}
