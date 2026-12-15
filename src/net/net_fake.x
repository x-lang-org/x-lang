// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fake networking for js/wasm and wasip1/wasm.
// It is intended to allow tests of other package to pass.
//x:build js || wasip1

// X 0.0.3 — src/net/net_fake.x
module net

import context
import errors
import io
import os
import sync
import sync.atomic
import syscall
import time

let mutable sockets: sync::Map

let mutable fake_ports: sync::Map

let mutable next_port_counter: atomic::Int32

const DEFAULT_BUFFER = 65535

struct FakeSockAddr {
    family: integer,
    address: string,
}

function fake_addr(sa: Sockaddr) -> FakeSockAddr {
    return FakeSockAddr { family: sa.family(), address: sa.string() }
}

// socket returns a network file descriptor that is ready for
// I/O using the fake network.
function socket(ctx: context::Context, net: string, family: integer, sotype: integer, proto: integer, ipv6only: boolean, laddr: Sockaddr, raddr: Sockaddr, ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error) -> (&NetFD, Error) {
    if raddr != nil and ctrl_ctx_fn != nil {
        return (nil, os::new_syscall_error("socket", syscall::ENOTSUP))
    }
    when sotype is {
        syscall::SOCK_STREAM | syscall::SOCK_SEQPACKET | syscall::SOCK_DGRAM => {
        }
        _ => {
            return (nil, os::new_syscall_error("socket", syscall::ENOTSUP))
        }
    }
    let mutable fd = &NetFD { family: family, sotype: sotype, net: net }
    fd.fake_net_fd = new_fake_net_fd(fd)
    if raddr == nil {
        {
            let err = fake_listen(fd, laddr)
            if err != nil {
                fd.close()
                return (nil, err)
            }
        }
        return (fd, nil)
    }
    {
        let err = fake_connect(ctx, fd, laddr, raddr)
        if err != nil {
            fd.close()
            return (nil, err)
        }
    }
    return (fd, nil)
}

function validate_resolved_addr(net: string, family: integer, sa: Sockaddr) -> Error {
    let validate_ip = function(ip: IP) -> Error {
        when family is {
            syscall::AF_INET => {
                if ip.length() != 4 {
                    return &AddrError { err: "non-IPv4 address", addr: ip.string() }
                }
            }
            syscall::AF_INET6 => {
                if ip.length() != 16 {
                    return &AddrError { err: "non-IPv6 address", addr: ip.string() }
                }
            }
            _ => {
                panic("net: unexpected address family in validateResolvedAddr")
            }
        }
        return nil
    }
    when net is {
        "tcp" | "tcp4" | "tcp6" => {
            let (mutable sa, ok) = try_as<&TCPAddr>(sa)
            if not ok {
                return &AddrError { err: "non-TCP address for " + net + " network", addr: sa.string() }
            }
            {
                let err = validate_ip(sa.ip)
                if err != nil {
                    return err
                }
            }
            if sa.port <= 0 or sa.port >= 1 << 16 {
                return &AddrError { err: "port out of range", addr: sa.string() }
            }
            return nil
        }
        "udp" | "udp4" | "udp6" => {
            let (mutable sa, ok) = try_as<&UDPAddr>(sa)
            if not ok {
                return &AddrError { err: "non-UDP address for " + net + " network", addr: sa.string() }
            }
            {
                let err = validate_ip(sa.ip)
                if err != nil {
                    return err
                }
            }
            if sa.port <= 0 or sa.port >= 1 << 16 {
                return &AddrError { err: "port out of range", addr: sa.string() }
            }
            return nil
        }
        "unix" | "unixgram" | "unixpacket" => {
            let (mutable sa, ok) = try_as<&UnixAddr>(sa)
            if not ok {
                return &AddrError { err: "non-Unix address for " + net + " network", addr: sa.string() }
            }
            if sa.name != "" {
                let mutable i = sa.name.length() - 1
                while i > 0 and not os::is_path_separator(sa.name[i]) {
                    i -= 1
                }
                while i > 0 and os::is_path_separator(sa.name[i]) {
                    i -= 1
                }
                if i <= 0 {
                    return &AddrError { err: "unix socket name missing path component", addr: sa.name }
                }
                {
                    let (_, err) = os::stat(sa.name[..<i + 1])
                    if err != nil {
                        return &AddrError { err: err.error(), addr: sa.name }
                    }
                }
            }
            return nil
        }
        _ => {
            return &AddrError { err: syscall::EAFNOSUPPORT.error(), addr: sa.string() }
        }
    }
}

function match_ip_family(family: integer, addr: Sockaddr) -> Sockaddr {
    let convert_ip = function(ip: IP) -> IP {
        when family is {
            syscall::AF_INET => {
                return ip.to4()
            }
            syscall::AF_INET6 => {
                return ip.to16()
            }
            _ => {
                return ip
            }
        }
    }
    {
        let addr = addr
        when addr is {
            &TCPAddr as addr => {
                let ip = convert_ip(addr.ip)
                if ip == nil or ip.length() == addr.ip.length() {
                    return addr
                }
                return &TCPAddr { ip: ip, port: addr.port, zone: addr.zone }
            }
            &UDPAddr as addr => {
                let ip = convert_ip(addr.ip)
                if ip == nil or ip.length() == addr.ip.length() {
                    return addr
                }
                return &UDPAddr { ip: ip, port: addr.port, zone: addr.zone }
            }
            _ => {
                return addr
            }
        }
    }
}

struct FakeNetFD {
    fd: &NetFD,
    assigned_port: integer,
    queue: &PacketQueue,
    peer: &NetFD,
    read_deadline: atomic::Pointer<DeadlineTimer>,
    write_deadline: atomic::Pointer<DeadlineTimer>,
    fake_addr: FakeSockAddr,
    incoming: Channel<[&NetFD]>,
    incoming_full: Channel<[&NetFD]>,
    incoming_empty: Channel<boolean>,
}

function new_fake_net_fd(fd: &NetFD) -> &FakeNetFD {
    let mutable ffd = &FakeNetFD { fd: fd }
    ffd.read_deadline.store(new_deadline_timer(no_deadline))
    ffd.write_deadline.store(new_deadline_timer(no_deadline))
    return ffd
}

export function (mutable ffd: &FakeNetFD).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, _, err) = ffd.queue.recvfrom(ffd.read_deadline.load(), p, false, nil)
    return (n, err)
}

export function (mutable ffd: &FakeNetFD).write(p: [byte]) -> (integer, Error) {
    let mutable peer = ffd.peer
    if peer == nil {
        if ffd.fd.raddr == nil {
            return (0, os::new_syscall_error("write", syscall::ENOTCONN))
        }
        let (peeri, _) = sockets.load(fake_addr(assert_as<Sockaddr>(ffd.fd.raddr)))
        if peeri == nil {
            return (0, os::new_syscall_error("write", syscall::ECONNRESET))
        }
        peer = assert_as<&NetFD>(peeri)
        if peer.fake_net_fd.queue == nil {
            return (0, os::new_syscall_error("write", syscall::ECONNRESET))
        }
    }
    if peer.fake_net_fd == nil {
        return (0, os::new_syscall_error("write", syscall::EINVAL))
    }
    return peer.fake_net_fd.queue.write_inner(ffd.write_deadline.load(), p, assert_as<Sockaddr>(ffd.fd.laddr))
}

export function (mutable ffd: &FakeNetFD).close() -> Error {
    let mutable err: Error = nil
    if ffd.fake_addr != (FakeSockAddr {}) {
        sockets.compare_and_delete(ffd.fake_addr, ffd.fd)
    }
    if ffd.queue != nil {
        {
            let close_err = ffd.queue.close_read()
            if err == nil {
                err = close_err
            }
        }
    }
    if ffd.peer != nil {
        {
            let close_err = ffd.peer.fake_net_fd.queue.close_write()
            if err == nil {
                err = close_err
            }
        }
    }
    ffd.read_deadline.load().reset(no_deadline)
    ffd.write_deadline.load().reset(no_deadline)
    if ffd.incoming != nil {
        let mutable incoming: [&NetFD] = nil
        let mutable ok: boolean = false
        wait race {
            (_, ok) = ffd.incoming_empty.receive() => {
            }
            (incoming, ok) = ffd.incoming.receive() => {
            }
            (incoming, ok) = ffd.incoming_full.receive() => {
            }
        }
        if ok {
            ffd.incoming.close()
            for c in incoming {
                c.close()
            }
        }
    }
    if ffd.assigned_port != 0 {
        fake_ports.compare_and_delete(ffd.assigned_port, ffd.fd)
    }
    return err
}

function (mutable ffd: &FakeNetFD).close_read() -> Error {
    return ffd.queue.close_read()
}

function (mutable ffd: &FakeNetFD).close_write() -> Error {
    if ffd.peer == nil {
        return os::new_syscall_error("closeWrite", syscall::ENOTCONN)
    }
    return ffd.peer.fake_net_fd.queue.close_write()
}

function (mutable ffd: &FakeNetFD).accept_inner(laddr: Addr) -> (&NetFD, Error) {
    if ffd.incoming == nil {
        return (nil, os::new_syscall_error("accept", syscall::EINVAL))
    }
    let mutable incoming: [&NetFD] = nil
    let mutable ok: boolean = false
    let expired = ffd.read_deadline.load().expired
    wait race {
        expired.receive() => {
            return (nil, os::err_deadline_exceeded)
        }
        (incoming, ok) = ffd.incoming.receive() => {
            if not ok {
                return (nil, err_closed)
            }
            wait race {
                expired.receive() => {
                    ffd.incoming.send(incoming)
                    return (nil, os::err_deadline_exceeded)
                }
                _ => {
                }
            }
        }
        (incoming, ok) = ffd.incoming_full.receive() => {
            wait race {
                expired.receive() => {
                    ffd.incoming_full.send(incoming)
                    return (nil, os::err_deadline_exceeded)
                }
                _ => {
                }
            }
        }
    }
    let peer = incoming[0]
    incoming = incoming[1..]
    if incoming.length() == 0 {
        ffd.incoming_empty.send(true)
    } else {
        ffd.incoming.send(incoming)
    }
    return (peer, nil)
}

export function (mutable ffd: &FakeNetFD).set_deadline(t: time::Time) -> Error {
    let err1 = ffd.set_read_deadline(t)
    let err2 = ffd.set_write_deadline(t)
    if err1 != nil {
        return err1
    }
    return err2
}

export function (mutable ffd: &FakeNetFD).set_read_deadline(t: time::Time) -> Error {
    let mutable dt = ffd.read_deadline.load()
    if not dt.reset(t) {
        ffd.read_deadline.store(new_deadline_timer(t))
    }
    return nil
}

export function (mutable ffd: &FakeNetFD).set_write_deadline(t: time::Time) -> Error {
    let mutable dt = ffd.write_deadline.load()
    if not dt.reset(t) {
        ffd.write_deadline.store(new_deadline_timer(t))
    }
    return nil
}

const MAX_PACKET_SIZE = 65535

struct Packet {
    buf: [byte],
    buf_offset: integer,
    next: &Packet,
    from: Sockaddr,
}

function (mutable p: &Packet).clear() {
    p.buf = p.buf[..<0]
    p.buf_offset = 0
    p.next = nil
    p.from = nil
}

let mutable packet_pool = sync::Pool { new: function() -> any {
    return &Packet {}
} }

struct PacketQueueState {
    head: &Packet,
    tail: &Packet,
    n_bytes: integer,
    read_buffer_bytes: integer,
    read_closed: boolean,
    write_closed: boolean,
    no_linger: boolean,
}

// A packetQueue is a set of 1-buffered channels implementing a FIFO queue
// of packets.
struct PacketQueue {
    empty: Channel<PacketQueueState>,
    ready: Channel<PacketQueueState>,
    full: Channel<PacketQueueState>,
}

function new_packet_queue(read_buffer_bytes: integer) -> &PacketQueue {
    let mutable pq = &PacketQueue { empty: Channel<PacketQueueState>::new(1), ready: Channel<PacketQueueState>::new(1), full: Channel<PacketQueueState>::new(1) }
    pq.put(PacketQueueState { read_buffer_bytes: read_buffer_bytes })
    return pq
}

function (pq: &PacketQueue).get() -> PacketQueueState {
    let mutable q = PacketQueueState {}
    wait race {
        q = pq.empty.receive() => {
        }
        q = pq.ready.receive() => {
        }
        q = pq.full.receive() => {
        }
    }
    return q
}

function (pq: &PacketQueue).put(q: PacketQueueState) {
    when {
        q.read_closed or q.write_closed => {
            pq.ready.send(q)
        }
        q.n_bytes >= q.read_buffer_bytes => {
            pq.full.send(q)
        }
        q.head == nil => {
            if q.n_bytes > 0 {
                defer panic("net: put with nil packet list and nonzero nBytes")
            }
            pq.empty.send(q)
        }
        _ => {
            pq.ready.send(q)
        }
    }
}

function (mutable pq: &PacketQueue).close_read() -> Error {
    let mutable q = pq.get()
    q.read_closed = true
    pq.put(q)
    return nil
}

function (mutable pq: &PacketQueue).close_write() -> Error {
    let mutable q = pq.get()
    q.write_closed = true
    pq.put(q)
    return nil
}

function (mutable pq: &PacketQueue).set_linger(linger: boolean) -> Error {
    let mutable q = pq.get()
    defer function() {
        pq.put(q)
    }()
    if q.write_closed {
        return err_closed
    }
    q.no_linger = not linger
    return nil
}

function (mutable pq: &PacketQueue).write_inner(dt: &DeadlineTimer, mutable b: [byte], from: Sockaddr) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    loop {
        let mutable dn = b.length()
        if dn > MAX_PACKET_SIZE {
            dn = MAX_PACKET_SIZE
        }
        (dn, err) = pq.send(dt, b[..<dn], from, true)
        n += dn
        if err != nil {
            return (n, err)
        }
        b = b[dn..]
        if b.length() == 0 {
            return (n, nil)
        }
    }
}

function (mutable pq: &PacketQueue).send(dt: &DeadlineTimer, b: [byte], from: Sockaddr, block: boolean) -> (integer, Error) {
    if from == nil {
        return (0, os::new_syscall_error("send", syscall::EINVAL))
    }
    if b.length() > MAX_PACKET_SIZE {
        return (0, os::new_syscall_error("send", syscall::EMSGSIZE))
    }
    let mutable q = PacketQueueState {}
    let mutable full: Channel<PacketQueueState> = nil
    if not block {
        full = pq.full
    }
    wait race {
        dt.expired.receive() => {
            return (0, os::err_deadline_exceeded)
        }
        q = full.receive() => {
            pq.put(q)
            return (0, os::new_syscall_error("send", syscall::ENOBUFS))
        }
        q = pq.empty.receive() => {
        }
        q = pq.ready.receive() => {
        }
    }
    defer function() {
        pq.put(q)
    }()
    wait race {
        dt.expired.receive() => {
            return (0, os::err_deadline_exceeded)
        }
        _ => {
        }
    }
    if q.write_closed {
        return (0, err_closed)
    } else if q.read_closed and q.n_bytes >= q.read_buffer_bytes {
        return (0, os::new_syscall_error("send", syscall::ECONNRESET))
    }
    let mutable p = assert_as<&Packet>(packet_pool.get())
    p.buf = p.buf[..<0].extend(b)
    p.from = from
    if q.head == nil {
        q.head = p
    } else {
        q.tail.next = p
    }
    q.tail = p
    q.n_bytes += p.buf.length()
    return (b.length(), nil)
}

function (mutable pq: &PacketQueue).recvfrom(dt: &DeadlineTimer, b: [byte], whole_packet: boolean, check_from: (Sockaddr) -> Error) -> (integer, Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable from: Sockaddr = nil
    let mutable q = PacketQueueState {}
    let mutable empty: Channel<PacketQueueState> = nil
    if b.length() == 0 {
        empty = pq.empty
    }
    wait race {
        dt.expired.receive() => {
            return (0, nil, os::err_deadline_exceeded)
        }
        q = empty.receive() => {
        }
        q = pq.ready.receive() => {
        }
        q = pq.full.receive() => {
        }
    }
    defer function() {
        pq.put(q)
    }()
    if q.read_closed {
        return (0, nil, err_closed)
    }
    let mutable p = q.head
    if p == nil {
        when {
            q.write_closed => {
                if q.no_linger {
                    return (0, nil, os::new_syscall_error("recvfrom", syscall::ECONNRESET))
                }
                return (0, nil, io::eof)
            }
            b.length() == 0 => {
                return (0, nil, nil)
            }
            _ => {
                panic("net: nil packet list from non-closed packetQueue")
            }
        }
    }
    wait race {
        dt.expired.receive() => {
            return (0, nil, os::err_deadline_exceeded)
        }
        _ => {
        }
    }
    if check_from != nil {
        {
            let err = check_from(p.from)
            if err != nil {
                return (0, nil, err)
            }
        }
    }
    n = b.copy_from(p.buf[p.buf_offset..])
    from = p.from
    if whole_packet or p.buf_offset + n == p.buf.length() {
        q.head = p.next
        q.n_bytes -= p.buf.length()
        p.clear()
        packet_pool.put(p)
    } else {
        p.buf_offset += n
    }
    return (n, from, nil)
}

// PacketQueue.set_read_buffer sets a soft limit on the number of bytes available to read
// from the pipe.
function (mutable pq: &PacketQueue).set_read_buffer(bytes: integer) -> Error {
    if bytes <= 0 {
        return os::new_syscall_error("setReadBuffer", syscall::EINVAL)
    }
    let mutable q = pq.get()
    q.read_buffer_bytes = bytes
    pq.put(q)
    return nil
}

struct DeadlineTimer {
    timer: Channel<&time::Timer>,
    expired: Channel<struct {}>,
}

function new_deadline_timer(deadline: time::Time) -> &DeadlineTimer {
    let mutable dt = &DeadlineTimer { timer: Channel<&time::Timer>::new(1), expired: Channel<struct {}>::new() }
    dt.timer.send(nil)
    dt.reset(deadline)
    return dt
}

// DeadlineTimer.reset attempts to reset the timer.
// If the timer has already expired, Reset returns false.
export function (dt: &DeadlineTimer).reset(deadline: time::Time) -> boolean {
    let mutable timer = dt.timer.receive()
    defer function() {
        dt.timer.send(timer)
    }()
    if deadline.equal(no_deadline) {
        if timer != nil and timer.stop() {
            timer = nil
        }
        return timer == nil
    }
    let d = time::until(deadline)
    if d < 0 {
        defer function() {
            dt.expired.receive()
        }()
    }
    if timer == nil {
        timer = time::after_func(d, function() {
            dt.expired.close()
        })
        return true
    }
    if not timer.stop() {
        return false
    }
    timer.reset(d)
    return true
}

function sys_socket(family: integer, sotype: integer, proto: integer) -> (integer, Error) {
    return (0, os::new_syscall_error("sysSocket", syscall::ENOSYS))
}

function fake_listen(mutable fd: &NetFD, laddr: Sockaddr) -> Error {
    let wrap_err = function(mutable err: Error) -> Error {
        {
            let (errno, ok) = try_as<syscall::Errno>(err)
            if ok {
                err = os::new_syscall_error("listen", errno)
            }
        }
        if errors::is(err, syscall::EADDRINUSE) {
            return err
        }
        if laddr != nil {
            {
                let (_, ok) = try_as<&AddrError>(err)
                if not ok {
                    err = &AddrError { err: err.error(), addr: laddr.string() }
                }
            }
        }
        return err
    }
    let mutable ffd = new_fake_net_fd(fd)
    defer function() {
        if fd.fake_net_fd != ffd {
            ffd.close()
        }
    }()
    {
        let err = ffd.assign_fake_addr(match_ip_family(fd.family, laddr))
        if err != nil {
            return wrap_err(err)
        }
    }
    ffd.fake_addr = fake_addr(assert_as<Sockaddr>(fd.laddr))
    when fd.sotype is {
        syscall::SOCK_STREAM | syscall::SOCK_SEQPACKET => {
            ffd.incoming = Channel<[&NetFD]>::new(1)
            ffd.incoming_full = Channel<[&NetFD]>::new(1)
            ffd.incoming_empty = Channel<boolean>::new(1)
            ffd.incoming_empty.send(true)
        }
        syscall::SOCK_DGRAM => {
            ffd.queue = new_packet_queue(DEFAULT_BUFFER)
        }
        _ => {
            return wrap_err(syscall::EINVAL)
        }
    }
    fd.fake_net_fd = ffd
    {
        let (_, dup) = sockets.load_or_store(ffd.fake_addr, fd)
        if dup {
            fd.fake_net_fd = nil
            return wrap_err(syscall::EADDRINUSE)
        }
    }
    return nil
}

function fake_connect(ctx: context::Context, mutable fd: &NetFD, laddr: Sockaddr, raddr: Sockaddr) -> Error {
    let wrap_err = function(mutable err: Error) -> Error {
        {
            let (errno, ok) = try_as<syscall::Errno>(err)
            if ok {
                err = os::new_syscall_error("connect", errno)
            }
        }
        if errors::is(err, syscall::EADDRINUSE) {
            return err
        }
        {
            let (terr, ok) = try_as<interface { function timeout() -> boolean }>(err)
            if not ok or not terr.timeout() {
                {
                    let (_, ok) = try_as<&AddrError>(err)
                    if not ok {
                        err = &AddrError { err: err.error(), addr: raddr.string() }
                    }
                }
            }
        }
        return err
    }
    if fd.is_connected {
        return wrap_err(syscall::EISCONN)
    }
    if ctx.err() != nil {
        return wrap_err(syscall::ETIMEDOUT)
    }
    fd.raddr = match_ip_family(fd.family, raddr)
    {
        let err = validate_resolved_addr(fd.net, fd.family, assert_as<Sockaddr>(fd.raddr))
        if err != nil {
            return wrap_err(err)
        }
    }
    {
        let err = fd.fake_net_fd.assign_fake_addr(laddr)
        if err != nil {
            return wrap_err(err)
        }
    }
    fd.fake_net_fd.queue = new_packet_queue(DEFAULT_BUFFER)
    when fd.sotype is {
        syscall::SOCK_DGRAM => {
            {
                let (ua, ok) = try_as<&UnixAddr>(fd.laddr)
                if not ok or ua.name != "" {
                    fd.fake_net_fd.fake_addr = fake_addr(assert_as<Sockaddr>(fd.laddr))
                    {
                        let (_, dup) = sockets.load_or_store(fd.fake_net_fd.fake_addr, fd)
                        if dup {
                            return wrap_err(syscall::EADDRINUSE)
                        }
                    }
                }
            }
            fd.is_connected = true
            return nil
        }
        syscall::SOCK_STREAM | syscall::SOCK_SEQPACKET => {
        }
        _ => {
            return wrap_err(syscall::EINVAL)
        }
    }
    let fa = fake_addr(raddr)
    let (lni, mutable ok) = sockets.load(fa)
    if not ok {
        return wrap_err(syscall::ECONNREFUSED)
    }
    let ln = assert_as<&NetFD>(lni)
    if ln.sotype != fd.sotype {
        return wrap_err(syscall::EPROTOTYPE)
    }
    if ln.fake_net_fd.incoming == nil {
        return wrap_err(syscall::ECONNREFUSED)
    }
    let mutable peer = &NetFD { family: ln.family, sotype: ln.sotype, net: ln.net, laddr: ln.laddr, raddr: fd.laddr, is_connected: true }
    peer.fake_net_fd = new_fake_net_fd(fd)
    peer.fake_net_fd.queue = new_packet_queue(DEFAULT_BUFFER)
    defer function() {
        if fd.fake_net_fd.peer != peer {
            peer.close()
        }
    }()
    let mutable incoming: [&NetFD] = nil
    wait race {
        ctx.done().receive() => {
            return wrap_err(syscall::ETIMEDOUT)
        }
        ok = ln.fake_net_fd.incoming_empty.receive() => {
        }
        (incoming, ok) = ln.fake_net_fd.incoming.receive() => {
        }
    }
    if not ok {
        return wrap_err(syscall::ECONNREFUSED)
    }
    fd.is_connected = true
    fd.fake_net_fd.peer = peer
    peer.fake_net_fd.peer = fd
    incoming = incoming.appending(peer)
    if incoming.length() >= listener_backlog() {
        ln.fake_net_fd.incoming_full.send(incoming)
    } else {
        ln.fake_net_fd.incoming.send(incoming)
    }
    return nil
}

function (mutable ffd: &FakeNetFD).assign_fake_addr(addr: Sockaddr) -> Error {
    let validate = function(sa: Sockaddr) -> Error {
        {
            let err = validate_resolved_addr(ffd.fd.net, ffd.fd.family, sa)
            if err != nil {
                return err
            }
        }
        ffd.fd.laddr = sa
        return nil
    }
    let assign_ip = function(addr: Sockaddr) -> Error {
        let mutable ip: IP = nil
        let mutable port: integer = 0
        let mutable zone: string = ""
        {
            let addr = addr
            when addr is {
                &TCPAddr as addr => {
                    if addr != nil {
                        ip = addr.ip
                        port = addr.port
                        zone = addr.zone
                    }
                }
                &UDPAddr as addr => {
                    if addr != nil {
                        ip = addr.ip
                        port = addr.port
                        zone = addr.zone
                    }
                }
                _ => {
                    return validate(addr)
                }
            }
        }
        if ip == nil {
            ip = i_pv4(127, 0, 0, 1)
        }
        when ffd.fd.family is {
            syscall::AF_INET => {
                {
                    let ip4 = ip.to4()
                    if ip4 != nil {
                        ip = ip4
                    }
                }
            }
            syscall::AF_INET6 => {
                {
                    let ip16 = ip.to16()
                    if ip16 != nil {
                        ip = ip16
                    }
                }
            }
        }
        if ip == nil {
            return syscall::EINVAL
        }
        if port == 0 {
            let mutable prev_port: int32 = 0
            let mutable port_wrapped = false
            let next_port = function() -> (integer, boolean) {
                loop {
                    let mutable port = next_port_counter.add(1)
                    if port <= 0 or port >= 1 << 16 {
                        loop {
                            if next_port_counter.compare_and_swap(port, 0) {
                                break
                            }
                            {
                                port = next_port_counter.load()
                                if port >= 0 and port < 1 << 16 {
                                    break
                                }
                            }
                        }
                        if port_wrapped {
                            return (0, false)
                        }
                        port_wrapped = true
                        prev_port = 0
                        continue
                    }
                    if port <= prev_port {
                        if port_wrapped {
                            return (0, false)
                        } else {
                            port_wrapped = true
                        }
                    }
                    prev_port = port
                    return (port as integer, true)
                }
            }
            loop {
                let mutable ok: boolean = false
                (port, ok) = next_port()
                if not ok {
                    ffd.assigned_port = 0
                    return syscall::EADDRINUSE
                }
                ffd.assigned_port = port as integer
                {
                    let (_, dup) = fake_ports.load_or_store(ffd.assigned_port, ffd.fd)
                    if not dup {
                        break
                    }
                }
            }
        }
        when addr is {
            &TCPAddr => {
                return validate(&TCPAddr { ip: ip, port: port, zone: zone })
            }
            &UDPAddr => {
                return validate(&UDPAddr { ip: ip, port: port, zone: zone })
            }
            _ => {
                panic("unreachable")
            }
        }
    }
    when ffd.fd.net is {
        "tcp" | "tcp4" | "tcp6" => {
            if addr == nil {
                return assign_ip(&TCPAddr {})
            }
            return assign_ip(addr)
        }
        "udp" | "udp4" | "udp6" => {
            if addr == nil {
                return assign_ip(&UDPAddr {})
            }
            return assign_ip(addr)
        }
        "unix" | "unixgram" | "unixpacket" => {
            let (uaddr, ok) = try_as<&UnixAddr>(addr)
            if not ok and addr != nil {
                return &AddrError { err: "non-Unix address for " + ffd.fd.net + " network", addr: addr.string() }
            }
            if uaddr == nil {
                return validate(&UnixAddr { net: ffd.fd.net })
            }
            return validate(&UnixAddr { net: ffd.fd.net, name: uaddr.name })
        }
        _ => {
            return &AddrError { err: syscall::EAFNOSUPPORT.error(), addr: addr.string() }
        }
    }
}

function (mutable ffd: &FakeNetFD).read_from_inner(p: [byte]) -> (integer, syscall::Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable sa: syscall::Sockaddr = nil
    let mutable err: Error = nil
    if ffd.queue == nil {
        return (0, nil, os::new_syscall_error("readFrom", syscall::EINVAL))
    }
    let (_re_0_0, from, _re_1_2) = ffd.queue.recvfrom(ffd.read_deadline.load(), p, true, nil)
    n = _re_0_0
    err = _re_1_2
    if from != nil {
        let mutable sa_err: Error = nil
        (sa, sa_err) = from.sockaddr(ffd.fd.family)
        if err == nil {
            err = sa_err
        }
    }
    return (n, sa, err)
}

function (mutable ffd: &FakeNetFD).read_from_inet4(p: [byte], mutable sa: &syscall::SockaddrInet4) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, _, err) = ffd.queue.recvfrom(ffd.read_deadline.load(), p, true, function(from: Sockaddr) -> Error {
        let (from_sa, err) = from.sockaddr(syscall::AF_INET)
        if err != nil {
            return err
        }
        if from_sa == nil {
            return os::new_syscall_error("readFromInet4", syscall::EINVAL)
        }
        *sa = *assert_as<&syscall::SockaddrInet4>(from_sa)
        return nil
    })
    return (n, err)
}

function (mutable ffd: &FakeNetFD).read_from_inet6(p: [byte], mutable sa: &syscall::SockaddrInet6) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, _, err) = ffd.queue.recvfrom(ffd.read_deadline.load(), p, true, function(from: Sockaddr) -> Error {
        let (from_sa, err) = from.sockaddr(syscall::AF_INET6)
        if err != nil {
            return err
        }
        if from_sa == nil {
            return os::new_syscall_error("readFromInet6", syscall::EINVAL)
        }
        *sa = *assert_as<&syscall::SockaddrInet6>(from_sa)
        return nil
    })
    return (n, err)
}

function (mutable ffd: &FakeNetFD).read_msg(p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, syscall::Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable sa: syscall::Sockaddr = nil
    let mutable err: Error = nil
    if flags != 0 {
        return (0, 0, 0, nil, os::new_syscall_error("readMsg", syscall::ENOTSUP))
    }
    (n, sa, err) = ffd.read_from_inner(p)
    return (n, 0, 0, sa, err)
}

function (mutable ffd: &FakeNetFD).read_msg_inet4(p: [byte], oob: [byte], flags: integer, sa: &syscall::SockaddrInet4) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if flags != 0 {
        return (0, 0, 0, os::new_syscall_error("readMsgInet4", syscall::ENOTSUP))
    }
    (n, err) = ffd.read_from_inet4(p, sa)
    return (n, 0, 0, err)
}

function (mutable ffd: &FakeNetFD).read_msg_inet6(p: [byte], oob: [byte], flags: integer, sa: &syscall::SockaddrInet6) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if flags != 0 {
        return (0, 0, 0, os::new_syscall_error("readMsgInet6", syscall::ENOTSUP))
    }
    (n, err) = ffd.read_from_inet6(p, sa)
    return (n, 0, 0, err)
}

function (mutable ffd: &FakeNetFD).write_msg(p: [byte], oob: [byte], sa: syscall::Sockaddr) -> (integer, integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if oob.length() > 0 {
        return (0, 0, os::new_syscall_error("writeMsg", syscall::ENOTSUP))
    }
    (n, err) = ffd.write_to_inner(p, sa)
    return (n, 0, err)
}

function (mutable ffd: &FakeNetFD).write_msg_inet4(p: [byte], oob: [byte], sa4: &syscall::SockaddrInet4) -> (integer, integer, Error) {
    let mutable sa: syscall::Sockaddr = nil
    if sa4 != nil {
        sa = sa4
    }
    return ffd.write_msg(p, oob, sa)
}

function (mutable ffd: &FakeNetFD).write_msg_inet6(p: [byte], oob: [byte], sa6: &syscall::SockaddrInet6) -> (integer, integer, Error) {
    let mutable sa: syscall::Sockaddr = nil
    if sa6 != nil {
        sa = sa6
    }
    return ffd.write_msg(p, oob, sa)
}

function (mutable ffd: &FakeNetFD).write_to_inner(p: [byte], sa: syscall::Sockaddr) -> (integer, Error) {
    let mutable raddr = ffd.fd.raddr
    if sa != nil {
        if ffd.fd.is_connected {
            return (0, os::new_syscall_error("writeTo", syscall::EISCONN))
        }
        raddr = ffd.fd.addr_func()(sa)
    }
    if raddr == nil {
        return (0, os::new_syscall_error("writeTo", syscall::EINVAL))
    }
    let (peeri, _) = sockets.load(fake_addr(assert_as<Sockaddr>(raddr)))
    if peeri == nil {
        if ffd.fd.net.length() >= 3 and ffd.fd.net[..<3] == "udp" {
            return (p.length(), nil)
        }
        return (0, os::new_syscall_error("writeTo", syscall::ECONNRESET))
    }
    let mutable peer = assert_as<&NetFD>(peeri)
    if peer.fake_net_fd.queue == nil {
        if ffd.fd.net.length() >= 3 and ffd.fd.net[..<3] == "udp" {
            return (p.length(), nil)
        }
        return (0, os::new_syscall_error("writeTo", syscall::ECONNRESET))
    }
    let mutable block = true
    if ffd.fd.net.length() >= 3 and ffd.fd.net[..<3] == "udp" {
        block = false
    }
    return peer.fake_net_fd.queue.send(ffd.write_deadline.load(), p, assert_as<Sockaddr>(ffd.fd.laddr), block)
}

function (mutable ffd: &FakeNetFD).write_to_inet4(p: [byte], sa: &syscall::SockaddrInet4) -> (integer, Error) {
    return ffd.write_to_inner(p, sa)
}

function (mutable ffd: &FakeNetFD).write_to_inet6(p: [byte], sa: &syscall::SockaddrInet6) -> (integer, Error) {
    return ffd.write_to_inner(p, sa)
}

function (ffd: &FakeNetFD).dup() -> (&os::File, Error) {
    return (nil, os::new_syscall_error("dup", syscall::ENOSYS))
}

function (mutable ffd: &FakeNetFD).set_read_buffer(bytes: integer) -> Error {
    if ffd.queue == nil {
        return os::new_syscall_error("setReadBuffer", syscall::EINVAL)
    }
    ffd.queue.set_read_buffer(bytes)
    return nil
}

function (ffd: &FakeNetFD).set_write_buffer(bytes: integer) -> Error {
    return os::new_syscall_error("setWriteBuffer", syscall::ENOTSUP)
}

function (mutable ffd: &FakeNetFD).set_linger(sec: integer) -> Error {
    if sec < 0 or ffd.peer == nil {
        return os::new_syscall_error("setLinger", syscall::EINVAL)
    }
    ffd.peer.fake_net_fd.queue.set_linger(sec > 0)
    return nil
}
