// platform.socket acceptance test.
//
// The bridge is only exercised through the public `socket.*` wrappers, exactly
// as `std.net` will use it: start Winsock, bind a listening TCP socket on
// 127.0.0.1:0 (so the port is host-chosen), dial it, accept, round-trip five
// bytes, write-shutdown, and close.  Nothing here depends on the chosen port,
// so the expected output is stable.
//
// The test is linked with `-lws2_32`; run_stdlib.py adds it for `socket_*`
// stems the same way Go links the library explicitly on Windows.

import std.platform.socket
import std.platform.c
import std.strconv

function ok(rc: integer) -> string {
    if rc == 0 { return "ok" }
    return "err"
}

function yes(cond: boolean) -> string {
    if cond { return "yes" }
    return "no"
}

function main() -> integer {
    println("startup " + ok(socket.startup()))

    let srv = socket.tcp()
    let addr = c.calloc(1, 16)
    socket.set_addr(addr, 0x7F000001, 0)
    println("bind " + ok(socket.bind(srv, addr)))
    println("listen " + ok(socket.listen(srv, 4)))
    let port = socket.bound_port(srv)
    println("bound-port " + yes(port > 0))

    let cli = socket.tcp()
    let target = c.calloc(1, 16)
    socket.set_addr(target, 0x7F000001, port)
    println("connect " + ok(socket.connect(cli, target)))

    let conn = socket.accept(srv)
    println("accept " + yes((conn as integer) != 0))
    println("peer-port " + yes(socket.peer_port(conn) > 0))

    let out = c.calloc(1, 64)
    c.memcpy(out, "hello" as *(), 5)
    println("send " + strconv.itoa(socket.send(cli, out, 5)))

    let in_ = c.calloc(1, 64)
    let n = socket.recv(conn, in_, 63)
    println("recv " + strconv.itoa(n) + " [" + ((in_ as *()) as string) + "]")

    println("shutdown " + ok(socket.shutdown_write(conn)))
    let tail = c.calloc(1, 64)
    println("eof " + strconv.itoa(socket.recv(cli, tail, 63)))

    socket.close(conn)
    socket.close(cli)
    socket.close(srv)
    c.free(addr)
    c.free(target)
    c.free(out)
    c.free(in_)
    c.free(tail)

    // Addressing helpers.
    let a = c.calloc(1, 16)
    socket.set_addr(a, 0xC0A80107, 8080)
    println("addr-ip " + strconv.itoa(socket.addr_ip(a)))
    println("addr-port " + strconv.itoa(socket.addr_port(a)))
    println("ip-string " + socket.ip_string(0x7F000001))
    println("parse-ip " + strconv.itoa(socket.parse_ip("192.168.1.7")))
    println("parse-bad " + strconv.itoa(socket.parse_ip("not.an.ip")))
    println("htons " + strconv.itoa(socket.to_network_short(258)))
    println("ntohs " + strconv.itoa(socket.from_network_short(0x0201)))
    c.free(a)

    println("cleanup " + ok(socket.cleanup()))
    return 0
}
