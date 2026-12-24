import bytes
import net
import testing

function main() {
    let ip_result = net.parse_ip("192.168.1.10")
    when ip_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: ip) => {
            testing.equal(net.ip_string(ip), "192.168.1.10", "ip string")
            testing.is_true(net.ip_is_private(ip), "private ip")
            testing.is_false(net.ip_is_loopback(ip), "not loopback")
            testing.is_true(net.ip_is_global_unicast(ip), "private is global unicast in Go")
            testing.equal(net.ip_append_text(ip, "ip="), "ip=192.168.1.10", "append text")
            when net.ip_to4(ip) is {
                Option.some(value: v4) => { testing.is_true(net.ip_equal(ip, v4), "to4 equal") }
                Option.none => { testing.fail("to4 failed") }
            }
            when net.ip_default_mask(ip) is {
                Option.some(value: mask) => {
                    testing.equal(net.ip_mask_string(mask), "ffffff00", "default class C mask")
                    let size = net.ip_mask_size(mask)
                    let (ones, total) = size
                    testing.equal(ones, 24, "default mask ones")
                    testing.equal(total, 32, "default mask total")
                }
                Option.none => { testing.fail("default mask missing") }
            }
        }
    }
    let cidr_result = net.parse_cidr("192.168.1.0/24")
    when cidr_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: cidr) => {
            let ipnet = cidr.ipnet
            testing.equal(net.ipnet_network(ipnet), "192.168.1.0/24", "cidr network")
            testing.equal(net.ipnet_string(ipnet), "192.168.1.0/24", "cidr string")
            let inside = net.parse_ip("192.168.1.55")
            when inside is {
                Result.ok(value: inside_ip) => { testing.is_true(net.ipnet_contains(ipnet, inside_ip), "cidr contains") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let outside = net.parse_ip("192.168.2.1")
            when outside is {
                Result.ok(value: outside_ip) => { testing.is_false(net.ipnet_contains(ipnet, outside_ip), "cidr excludes") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
    }
    when net.cidr_mask(16, 32) is {
        Result.ok(value: m) => { testing.equal(net.ip_mask_string(m), "ffff0000", "cidr mask 16") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.cidr_mask(33, 32) is {
        Result.ok(value: m) => { testing.fail("bad cidr mask accepted") }
        Result.error(problem: e) => { }
    }
    let v4_loop = net.parse_ip("127.0.0.1")
    when v4_loop is {
        Result.ok(value: ip) => {
            testing.is_true(net.ip_is_loopback(ip), "loopback")
            testing.is_false(net.ip_is_multicast(ip), "not multicast")
            when net.ip_to16(ip) is {
                Option.some(value: mapped) => {
                    testing.equal(net.ip_string(mapped), "::ffff:127.0.0.1", "ipv4 mapped to16")
                    when net.ip_to4(mapped) is {
                        Option.some(value: back) => { testing.is_true(net.ip_equal(ip, back), "mapped back to4") }
                        Option.none => { testing.fail("mapped to4 failed") }
                    }
                }
                Option.none => { testing.fail("to16 failed") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let v6_result = net.parse_ip("ff02::1")
    when v6_result is {
        Result.ok(value: ip) => {
            testing.is_true(net.ip_is_multicast(ip), "ipv6 multicast")
            testing.is_true(net.ip_is_link_local_multicast(ip), "ipv6 link local multicast")
            testing.is_false(net.ip_is_interface_local_multicast(ip), "not interface local")
            testing.is_false(net.ip_is_global_unicast(ip), "multicast not global unicast")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let v6_loop_result = net.parse_ip("::1")
    when v6_loop_result is {
        Result.ok(value: ip) => {
            testing.is_true(net.ip_is_loopback(ip), "ipv6 loopback")
            testing.equal(net.ip_string(ip), "::1", "ipv6 string")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let join = net.join_host_port("::1", "443")
    testing.equal(join, "[::1]:443", "join ipv6 hostport")
    when net.split_host_port(join) is {
        Result.ok(value: pair) => {
            let (host, port) = pair
            testing.equal(host, "::1", "split ipv6 host")
            testing.equal(port, "443", "split ipv6 port")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.split_host_port("example.com:80") is {
        Result.ok(value: pair) => {
            let (host, port) = pair
            testing.equal(host, "example.com", "split host")
            testing.equal(port, "80", "split port")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.split_host_port("noport") is {
        Result.ok(value: pair) => { testing.fail("missing port accepted") }
        Result.error(problem: e) => { }
    }
    when net.resolve_tcp_addr("tcp", "127.0.0.1:8080") is {
        Result.ok(value: addr) => {
            testing.equal(net.tcp_addr_network(addr), "tcp", "tcp addr network")
            testing.equal(net.tcp_addr_string(addr), "127.0.0.1:8080", "tcp addr string")
            testing.equal(addr.port, 8080, "tcp addr port")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let resolver = net.default_resolver()
    when net.resolver_lookup_port(resolver, "tcp", "https") is {
        Result.ok(value: port) => { testing.equal(port, 443, "lookup port https") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.lookup_port("tcp", "http") is {
        Result.ok(value: port) => { testing.equal(port, 80, "lookup port http") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.lookup_host("localhost") is {
        Result.ok(value: hosts) => { testing.is_true(hosts.length() >= 1, "lookup localhost") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.parse_mac("AA:BB:CC:DD:EE:FF") is {
        Result.ok(value: hw) => { testing.equal(net.hardware_addr_string(hw), "aa:bb:cc:dd:ee:ff", "parse mac") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.parse_mac("not-a-mac") is {
        Result.ok(value: hw) => { testing.fail("bad mac accepted") }
        Result.error(problem: e) => { }
    }
    let addr_error = NetAddrError(addr: "1.2.3.4:5", err: "test")
    testing.equal(net.addr_error_error(addr_error), "address 1.2.3.4:5: test", "addr error")
    testing.is_false(net.addr_error_temporary(addr_error), "addr error temp")
    let dns_error = NetDNSError(name: "example.invalid", server: "127.0.0.1:53", is_timeout: false, is_temporary: false, is_not_found: true, err: "no such host", unwrap_err: "")
    testing.equal(net.dns_error_error(dns_error), "lookup example.invalid on 127.0.0.1:53: no such host", "dns error")
    testing.is_true(net.dns_error_timeout(dns_error) == false, "dns timeout false")
    testing.equal(net.flags_string(5), "up|loopback", "flags up loopback")
    // UDP loopback round trip.
    when net.listen_packet("udp4", "127.0.0.1:0") is {
        Result.error(problem: e) => { testing.fail("udp listen: " + e.message) }
        Result.ok(value: conn_value) => {
            let mutable conn = conn_value
            testing.is_true(conn.local.port > 0, "udp local port assigned")
            let self_addr = conn.local
            when net.udp_conn_write_to(conn, bytes.from_string("ping"), self_addr) is {
                Result.ok(value: n) => { testing.equal(n, 4, "udp write count") }
                Result.error(problem: e) => { testing.fail("udp write: " + e.message) }
            }
            when net.udp_conn_read_from(conn, 16) is {
                Result.ok(value: pair) => {
                    let (data, sender) = pair
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => { testing.equal(text, "ping", "udp roundtrip data") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.equal(sender.port, conn.local.port, "udp sender port")
                }
                Result.error(problem: e) => { testing.fail("udp read: " + e.message) }
            }
            when net.dial_udp("udp4", conn.local) is {
                Result.ok(value: peer_value) => {
                    let mutable peer = peer_value
                    when net.udp_conn_write(peer, bytes.from_string("pong")) is {
                        Result.ok(value: n) => { testing.equal(n, 4, "connected udp write") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when net.udp_conn_read_from(conn, 16) is {
                        Result.ok(value: pair) => {
                            let (data, sender) = pair
                            when bytes.to_string(data) is {
                                Result.ok(value: text) => { testing.equal(text, "pong", "connected udp data") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let peer_close = net.udp_conn_close(peer)
                }
                Result.error(problem: e) => { testing.fail("udp dial: " + e.message) }
            }
            let close_result = net.udp_conn_close(conn)
        }
    }
    // TCP listener creation and close.
    when net.listen("tcp4", "127.0.0.1:0") is {
        Result.error(problem: e) => { testing.fail("tcp listen: " + e.message) }
        Result.ok(value: listener_value) => {
            let mutable listener = listener_value
            let listening = net.tcp_listener_addr(listener)
            testing.is_true(listening.port > 0, "tcp listener port assigned")
            let closed = net.tcp_listener_close(listener)
        }
    }
    print("net ok")
}
