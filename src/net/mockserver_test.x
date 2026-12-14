// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/mockserver_test.go
module net

import context
import errors
import fmt
import internal.testenv
import log
import os
import path.filepath
import runtime
import strconv
import sync
import testing
import time

// test_unix_addr uses os.MkdirTemp to get a name that is unique.
function test_unix_addr(t: testing::TB) -> string {
    let (d, err) = os::mkdir_temp("", "")
    if err != nil {
        t.fatal(err)
    }
    t.cleanup(function() {
        {
            let err = os::remove_all(d)
            if err != nil {
                t.error(err)
            }
        }
    })
    return filepath::join(d, "sock")
}

function new_local_listener(t: testing::TB, network: string, lc_opt: [&ListenConfig]...) -> Listener {
    let mutable lc: &ListenConfig = nil
    when lc_opt.length() is {
        0 => {
            lc = &ListenConfig {}
        }
        1 => {
            lc = lc_opt[0]
        }
        _ => {
            t.helper()
            t.fatal("too many ListenConfigs passed to newLocalListener: want 0 or 1")
        }
    }
    let listen = function(net: string, addr: string) -> Listener {
        let (ln, err) = lc.listen(context::background(), net, addr)
        if err != nil {
            t.helper()
            t.fatal(err)
        }
        return ln
    }
    when network is {
        "tcp" => {
            if supports_i_pv4() {
                return listen("tcp4", "127.0.0.1:0")
            }
            if supports_i_pv6() {
                return listen("tcp6", "[::1]:0")
            }
        }
        "tcp4" => {
            if supports_i_pv4() {
                return listen("tcp4", "127.0.0.1:0")
            }
        }
        "tcp6" => {
            if supports_i_pv6() {
                return listen("tcp6", "[::1]:0")
            }
        }
        "unix" | "unixpacket" => {
            return listen(network, test_unix_addr(t))
        }
    }
    t.helper()
    t.fatalf("%s is not supported", network)
    return nil
}

function new_dual_stack_listener() -> ([&TCPListener], Error) {
    let args: [struct { network: string, export tcp_addr: TCPAddr }] = [struct { network: string, export tcp_addr: TCPAddr } { network: "tcp4", tcp_addr: TCPAddr { ip: i_pv4(127, 0, 0, 1) } }, struct { network: string, export tcp_addr: TCPAddr } { network: "tcp6", tcp_addr: TCPAddr { ip: i_pv6loopback } }]
    {
        let mutable i = 0
        while i < 64 {
            let mutable port: integer = 0
            let mutable lns: [&TCPListener] = nil
            for arg in args {
                arg.tcp_addr.port = port
                let (mutable ln, err) = listen_tcp(arg.network, &arg.tcp_addr)
                if err != nil {
                    continue
                }
                port = (assert_as<&TCPAddr>(ln.addr())).port
                lns = lns.appending(ln)
            }
            if lns.length() != args.length() {
                for ln in lns {
                    ln.close()
                }
                i += 1
                continue
            }
            return (lns, nil)
            i += 1
        }
    }
    return (nil, errors::new("no dualstack port available"))
}

struct LocalServer {
    lnmu: sync::RWMutex,
    export listener: Listener,
    done: Channel<boolean>,
    cl: [Conn],
}

export function (self_recv: LocalServer).accept() -> (Conn, Error) {
    return self_recv.listener.accept()
}

export function (self_recv: LocalServer).addr() -> Addr {
    return self_recv.listener.addr()
}

export function (self_recv: LocalServer).close() -> Error {
    return self_recv.listener.close()
}

function (ls: &LocalServer).buildup(handler: (&LocalServer, Listener) -> unit) -> Error {
    concurrently { function() {
        handler(ls, ls.listener)
        ls.done.close()
    }() }
    return nil
}

function (mutable ls: &LocalServer).teardown() -> Error {
    ls.lnmu.lock()
    defer ls.lnmu.unlock()
    if ls.listener != nil {
        let network = ls.listener.addr().network()
        let address = ls.listener.addr().string()
        ls.listener.close()
        for c in ls.cl {
            {
                let err = c.close()
                if err != nil {
                    return err
                }
            }
        }
        ls.done.receive()
        ls.listener = nil
        when network is {
            "unix" | "unixpacket" => {
                os::remove(address)
            }
        }
    }
    return nil
}

function new_local_server(t: testing::TB, network: string) -> &LocalServer {
    t.helper()
    let ln = new_local_listener(t, network)
    return &LocalServer { listener: ln, done: Channel<boolean>::new() }
}

struct StreamListener {
    network: string,
    address: string,
    export listener: Listener,
    done: Channel<boolean>,
}

export function (self_recv: StreamListener).accept() -> (Conn, Error) {
    return self_recv.listener.accept()
}

export function (self_recv: StreamListener).addr() -> Addr {
    return self_recv.listener.addr()
}

export function (self_recv: StreamListener).close() -> Error {
    return self_recv.listener.close()
}

function (sl: &StreamListener).new_local_server() -> &LocalServer {
    return &LocalServer { listener: sl.listener, done: Channel<boolean>::new() }
}

struct DualStackServer {
    lnmu: sync::RWMutex,
    lns: [StreamListener],
    port: string,
    cmu: sync::RWMutex,
    cs: [Conn],
}

function (dss: &DualStackServer).buildup(handler: (&DualStackServer, Listener) -> unit) -> Error {
    for i in 0..<dss.lns.length() {
        concurrently { function(i: integer) {
            handler(dss, dss.lns[i].listener)
            dss.lns[i].done.close()
        }(i) }
    }
    return nil
}

function (mutable dss: &DualStackServer).teardown_network(network: string) -> Error {
    dss.lnmu.lock()
    for i in 0..<dss.lns.length() {
        if network == dss.lns[i].network and dss.lns[i].listener != nil {
            dss.lns[i].listener.close()
            dss.lns[i].done.receive()
            dss.lns[i].listener = nil
        }
    }
    dss.lnmu.unlock()
    return nil
}

function (mutable dss: &DualStackServer).teardown() -> Error {
    dss.lnmu.lock()
    for i in 0..<dss.lns.length() {
        if dss.lns[i].listener != nil {
            dss.lns[i].listener.close()
            dss.lns[i].done.receive()
        }
    }
    dss.lns = dss.lns[..<0]
    dss.lnmu.unlock()
    dss.cmu.lock()
    for c in dss.cs {
        c.close()
    }
    dss.cs = dss.cs[..<0]
    dss.cmu.unlock()
    return nil
}

function new_dual_stack_server() -> (&DualStackServer, Error) {
    let (mutable lns, mutable err) = new_dual_stack_listener()
    if err != nil {
        return (nil, err)
    }
    let mutable port: string = ""
    (_, port, err) = split_host_port(lns[0].addr().string())
    if err != nil {
        lns[0].close()
        lns[1].close()
        return (nil, err)
    }
    return (&DualStackServer { lns: [StreamListener { network: "tcp4", address: lns[0].addr().string(), listener: lns[0], done: Channel<boolean>::new() }, StreamListener { network: "tcp6", address: lns[1].addr().string(), listener: lns[1], done: Channel<boolean>::new() }], port: port }, nil)
}

function (mutable ls: &LocalServer).transponder(ln: Listener, ch: Channel<Error>) {
    defer ch.close()
    when ln is {
        &TCPListener as ln => {
            ln.set_deadline(time::now().add(SOME_TIMEOUT))
        }
        &UnixListener as ln => {
            ln.set_deadline(time::now().add(SOME_TIMEOUT))
        }
    }
    let (c, mutable err) = ln.accept()
    if err != nil {
        {
            let perr = parse_accept_error(err)
            if perr != nil {
                ch.send(perr)
            }
        }
        ch.send(err)
        return
    }
    ls.cl = ls.cl.appending(c)
    let network = ln.addr().network()
    if c.local_addr().network() != network or c.remote_addr().network() != network {
        ch.send(fmt::errorf("got %v->%v; expected %v->%v", c.local_addr().network(), c.remote_addr().network(), network, network))
        return
    }
    c.set_deadline(time::now().add(SOME_TIMEOUT))
    c.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c.set_write_deadline(time::now().add(SOME_TIMEOUT))
    let b = ([byte])::with_length(256)
    let mutable n: integer = 0
    (n, err) = c.read(b)
    if err != nil {
        {
            let perr = parse_read_error(err)
            if perr != nil {
                ch.send(perr)
            }
        }
        ch.send(err)
        return
    }
    {
        let (_, err) = c.write(b[..<n])
        if err != nil {
            {
                let perr = parse_write_error(err)
                if perr != nil {
                    ch.send(perr)
                }
            }
            ch.send(err)
            return
        }
    }
}

function transceiver(c: Conn, wb: [byte], ch: Channel<Error>) {
    defer ch.close()
    c.set_deadline(time::now().add(SOME_TIMEOUT))
    c.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c.set_write_deadline(time::now().add(SOME_TIMEOUT))
    let (mutable n, mutable err) = c.write(wb)
    if err != nil {
        {
            let perr = parse_write_error(err)
            if perr != nil {
                ch.send(perr)
            }
        }
        ch.send(err)
        return
    }
    if n != wb.length() {
        ch.send(fmt::errorf("wrote %d; want %d", n, wb.length()))
    }
    let rb = ([byte])::with_length(wb.length())
    (n, err) = c.read(rb)
    if err != nil {
        {
            let perr = parse_read_error(err)
            if perr != nil {
                ch.send(perr)
            }
        }
        ch.send(err)
        return
    }
    if n != wb.length() {
        ch.send(fmt::errorf("read %d; want %d", n, wb.length()))
    }
}

function new_local_packet_listener(t: testing::TB, network: string, lc_opt: [&ListenConfig]...) -> PacketConn {
    let mutable lc: &ListenConfig = nil
    when lc_opt.length() is {
        0 => {
            lc = &ListenConfig {}
        }
        1 => {
            lc = lc_opt[0]
        }
        _ => {
            t.helper()
            t.fatal("too many ListenConfigs passed to newLocalListener: want 0 or 1")
        }
    }
    let listen_packet = function(net: string, addr: string) -> PacketConn {
        let (c, err) = lc.listen_packet(context::background(), net, addr)
        if err != nil {
            t.helper()
            t.fatal(err)
        }
        return c
    }
    t.helper()
    when network is {
        "udp" => {
            if supports_i_pv4() {
                return listen_packet("udp4", "127.0.0.1:0")
            }
            if supports_i_pv6() {
                return listen_packet("udp6", "[::1]:0")
            }
        }
        "udp4" => {
            if supports_i_pv4() {
                return listen_packet("udp4", "127.0.0.1:0")
            }
        }
        "udp6" => {
            if supports_i_pv6() {
                return listen_packet("udp6", "[::1]:0")
            }
        }
        "unixgram" => {
            return listen_packet(network, test_unix_addr(t))
        }
    }
    t.fatalf("%s is not supported", network)
    return nil
}

function new_dual_stack_packet_listener() -> ([&UDPConn], Error) {
    let args: [struct { network: string, export udp_addr: UDPAddr }] = [struct { network: string, export udp_addr: UDPAddr } { network: "udp4", udp_addr: UDPAddr { ip: i_pv4(127, 0, 0, 1) } }, struct { network: string, export udp_addr: UDPAddr } { network: "udp6", udp_addr: UDPAddr { ip: i_pv6loopback } }]
    {
        let mutable i = 0
        while i < 64 {
            let mutable port: integer = 0
            let mutable cs: [&UDPConn] = nil
            for arg in args {
                arg.udp_addr.port = port
                let (mutable c, err) = listen_udp(arg.network, &arg.udp_addr)
                if err != nil {
                    continue
                }
                port = (assert_as<&UDPAddr>(c.conn.local_addr())).port
                cs = cs.appending(c)
            }
            if cs.length() != args.length() {
                for c in cs {
                    c.conn.close()
                }
                i += 1
                continue
            }
            return (cs, nil)
            i += 1
        }
    }
    return (nil, errors::new("no dualstack port available"))
}

struct LocalPacketServer {
    pcmu: sync::RWMutex,
    export packet_conn: PacketConn,
    done: Channel<boolean>,
}

export function (self_recv: LocalPacketServer).close() -> Error {
    return self_recv.packet_conn.close()
}

export function (self_recv: LocalPacketServer).local_addr() -> Addr {
    return self_recv.packet_conn.local_addr()
}

export function (self_recv: LocalPacketServer).read_from(p: [byte]) -> (integer, Addr, Error) {
    return self_recv.packet_conn.read_from(p)
}

export function (self_recv: LocalPacketServer).set_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_deadline(t)
}

export function (self_recv: LocalPacketServer).set_read_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_read_deadline(t)
}

export function (self_recv: LocalPacketServer).set_write_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_write_deadline(t)
}

export function (self_recv: LocalPacketServer).write_to(p: [byte], addr: Addr) -> (integer, Error) {
    return self_recv.packet_conn.write_to(p, addr)
}

function (ls: &LocalPacketServer).buildup(handler: (&LocalPacketServer, PacketConn) -> unit) -> Error {
    concurrently { function() {
        handler(ls, ls.packet_conn)
        ls.done.close()
    }() }
    return nil
}

function (mutable ls: &LocalPacketServer).teardown() -> Error {
    ls.pcmu.lock()
    if ls.packet_conn != nil {
        let network = ls.packet_conn.local_addr().network()
        let address = ls.packet_conn.local_addr().string()
        ls.packet_conn.close()
        ls.done.receive()
        ls.packet_conn = nil
        when network is {
            "unixgram" => {
                os::remove(address)
            }
        }
    }
    ls.pcmu.unlock()
    return nil
}

function new_local_packet_server(t: testing::TB, network: string) -> &LocalPacketServer {
    t.helper()
    let c = new_local_packet_listener(t, network)
    return &LocalPacketServer { packet_conn: c, done: Channel<boolean>::new() }
}

struct PacketListener {
    export packet_conn: PacketConn,
}

export function (self_recv: PacketListener).close() -> Error {
    return self_recv.packet_conn.close()
}

export function (self_recv: PacketListener).local_addr() -> Addr {
    return self_recv.packet_conn.local_addr()
}

export function (self_recv: PacketListener).read_from(p: [byte]) -> (integer, Addr, Error) {
    return self_recv.packet_conn.read_from(p)
}

export function (self_recv: PacketListener).set_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_deadline(t)
}

export function (self_recv: PacketListener).set_read_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_read_deadline(t)
}

export function (self_recv: PacketListener).set_write_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_write_deadline(t)
}

export function (self_recv: PacketListener).write_to(p: [byte], addr: Addr) -> (integer, Error) {
    return self_recv.packet_conn.write_to(p, addr)
}

function (pl: &PacketListener).new_local_server() -> &LocalPacketServer {
    return &LocalPacketServer { packet_conn: pl.packet_conn, done: Channel<boolean>::new() }
}

function packet_transponder(c: PacketConn, ch: Channel<Error>) {
    defer ch.close()
    c.set_deadline(time::now().add(SOME_TIMEOUT))
    c.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c.set_write_deadline(time::now().add(SOME_TIMEOUT))
    let b = ([byte])::with_length(256)
    let (n, mutable peer, mutable err) = c.read_from(b)
    if err != nil {
        {
            let perr = parse_read_error(err)
            if perr != nil {
                ch.send(perr)
            }
        }
        ch.send(err)
        return
    }
    if peer == nil {
        when c.local_addr().network() is {
            "udp" => {
                (peer, err) = resolve_udp_addr("udp", b[..<n] as string)
            }
            "unixgram" => {
                (peer, err) = resolve_unix_addr("unixgram", b[..<n] as string)
            }
        }
        if err != nil {
            ch.send(err)
            return
        }
    }
    {
        let (_, err) = c.write_to(b[..<n], peer)
        if err != nil {
            {
                let perr = parse_write_error(err)
                if perr != nil {
                    ch.send(perr)
                }
            }
            ch.send(err)
            return
        }
    }
}

function packet_transceiver(c: PacketConn, wb: [byte], dst: Addr, ch: Channel<Error>) {
    defer ch.close()
    c.set_deadline(time::now().add(SOME_TIMEOUT))
    c.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c.set_write_deadline(time::now().add(SOME_TIMEOUT))
    let (mutable n, mutable err) = c.write_to(wb, dst)
    if err != nil {
        {
            let perr = parse_write_error(err)
            if perr != nil {
                ch.send(perr)
            }
        }
        ch.send(err)
        return
    }
    if n != wb.length() {
        ch.send(fmt::errorf("wrote %d; want %d", n, wb.length()))
    }
    let rb = ([byte])::with_length(wb.length())
    (n, _, err) = c.read_from(rb)
    if err != nil {
        {
            let perr = parse_read_error(err)
            if perr != nil {
                ch.send(perr)
            }
        }
        ch.send(err)
        return
    }
    if n != wb.length() {
        ch.send(fmt::errorf("read %d; want %d", n, wb.length()))
    }
}

function spawn_test_socket_pair(t: testing::TB, net: string) -> (Conn, Conn) {
    let mutable client: Conn = nil
    let mutable server: Conn = nil
    t.helper()
    if not testable_network(net) {
        t.skipf("network %q not supported", net)
    }
    let ln = new_local_listener(t, net)
    defer ln.close()
    let mutable cerr: Error = nil
    let mutable serr: Error = nil
    let accept_done = Channel<struct {}>::new()
    concurrently { function() {
        (server, serr) = ln.accept()
        accept_done.send(struct {})
    }() }
    (client, cerr) = dial(ln.addr().network(), ln.addr().string())
    accept_done.receive()
    if cerr != nil {
        if server != nil {
            server.close()
        }
        t.fatal(cerr)
    }
    if serr != nil {
        if client != nil {
            client.close()
        }
        t.fatal(serr)
    }
    return (client, server)
}

function start_test_socket_peer(t: testing::TB, conn: Conn, op: string, chunk_size: integer, total_size: integer) -> ((testing::TB) -> unit, Error) {
    t.helper()
    let (mutable f, err) = (assert_as<interface { function file() -> (&os::File, Error) }>(conn)).file()
    if err != nil {
        return (nil, err)
    }
    let mutable cmd = testenv::command(t, testenv::executable(t))
    cmd.env = [
        "GO_NET_TEST_TRANSFER=1", "GO_NET_TEST_TRANSFER_OP=" + op,
        "GO_NET_TEST_TRANSFER_CHUNK_SIZE=" + strconv::itoa(chunk_size),
        "GO_NET_TEST_TRANSFER_TOTAL_SIZE=" + strconv::itoa(total_size),
        "TMPDIR=" + os::getenv("TMPDIR")
    ]
    if runtime::GOOS == "windows" {
        let fd = f.fd()
        cmd.env = cmd.env.appending("GO_NET_TEST_TRANSFER_FD=" + strconv::format_uint(fd as uint64, 10))
        add_cmd_inherited_handle(cmd, fd)
    } else {
        cmd.extra_files = cmd.extra_files.appending(f)
    }
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    {
        let err = cmd.start()
        if err != nil {
            return (nil, err)
        }
    }
    let cmd_ch = Channel<Error>::new(1)
    concurrently { function() {
        let err = cmd.wait()
        conn.close()
        f.close()
        cmd_ch.send(err)
    }() }
    return (function(tb: testing::TB) {
        let err = cmd_ch.receive()
        if err != nil {
            tb.errorf("process exited with error: %v", err)
        }
    }, nil)
}

function init() {
    if os::getenv("GO_NET_TEST_TRANSFER") == "" {
        return
    }
    defer os::exit(0)
    let mutable fd: uintptr = 0
    if runtime::GOOS == "windows" {
        let (v, err) = strconv::parse_uint(os::getenv("GO_NET_TEST_TRANSFER_FD"), 10, 0)
        if err != nil {
            log::fatal(err)
        }
        fd = v as uintptr
    } else {
        fd = 3 as uintptr
    }
    let mutable f = os::new_file(fd, "splice-test-conn")
    defer f.close()
    let (conn, mutable err) = file_conn(f)
    if err != nil {
        log::fatal(err)
    }
    let mutable chunk_size: integer = 0
    {
        (chunk_size, err) = strconv::atoi(os::getenv("GO_NET_TEST_TRANSFER_CHUNK_SIZE"))
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable buf = ([byte])::with_length(chunk_size)
    let mutable total_size: integer = 0
    {
        (total_size, err) = strconv::atoi(os::getenv("GO_NET_TEST_TRANSFER_TOTAL_SIZE"))
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable fn: ([byte]) -> (integer, Error) = nil
    {
        let op = os::getenv("GO_NET_TEST_TRANSFER_OP")
        when op is {
            "r" => {
                fn = conn.read
            }
            "w" => {
                defer conn.close()
                fn = conn.write
            }
            _ => {
                log::fatalf("unknown op %q", op)
            }
        }
    }
    let mutable n: integer = 0
    {
        let mutable count = 0
        while count < total_size {
            if count + chunk_size > total_size {
                buf = buf[..<total_size - count]
            }
            let mutable err: Error = nil
            {
                (n, err) = fn(buf)
                if err != nil {
                    return
                }
            }
            count += n
        }
    }
}
