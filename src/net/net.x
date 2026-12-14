// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package net provides a portable interface for network I/O, including
// TCP/IP, UDP, domain name resolution, and Unix domain sockets.
// 
// Although the package provides access to low-level networking
// primitives, most clients will need only the basic interface provided
// by the [Dial], [Listen], and Accept functions and the associated
// [Conn] and [Listener] interfaces. The crypto/tls package uses
// the same interfaces and similar Dial and Listen functions.
// 
// The Dial function connects to a server:
// 
// conn, err := net.Dial("tcp", "golang.org:80")
// if err != nil {
// // handle error
// }
// fmt.Fprintf(conn, "GET / HTTP/1.0\r\n\r\n")
// status, err := bufio.NewReader(conn).ReadString('\n')
// // ...
// 
// The Listen function creates servers:
// 
// ln, err := net.Listen("tcp", ":8080")
// if err != nil {
// // handle error
// }
// for {
// conn, err := ln.Accept()
// if err != nil {
// // handle error
// }
// go handleConnection(conn)
// }
// 
// # Name Resolution
// 
// The method for resolving domain names, whether indirectly with functions like Dial
// or directly with functions like [LookupHost] and [LookupAddr], varies by operating system.
// 
// On Unix systems, the resolver has two options for resolving names.
// It can use a pure Go resolver that sends DNS requests directly to the servers
// listed in /etc/resolv.conf, or it can use a cgo-based resolver that calls C
// library routines such as getaddrinfo and getnameinfo.
// 
// On Unix the pure Go resolver is preferred over the cgo resolver, because a blocked DNS
// request consumes only a goroutine, while a blocked C call consumes an operating system thread.
// When cgo is available, the cgo-based resolver is used instead under a variety of
// conditions: on systems that do not let programs make direct DNS requests (OS X),
// when the LOCALDOMAIN environment variable is present (even if empty),
// when the RES_OPTIONS or HOSTALIASES environment variable is non-empty,
// when the ASR_CONFIG environment variable is non-empty (OpenBSD only),
// when /etc/resolv.conf or /etc/nsswitch.conf specify the use of features that the
// Go resolver does not implement.
// 
// On all systems (except Plan 9), when the cgo resolver is being used
// this package applies a concurrent cgo lookup limit to prevent the system
// from running out of system threads. Currently, it is limited to 500 concurrent lookups.
// 
// The resolver decision can be overridden by setting the netdns value of the
// GODEBUG environment variable (see package runtime) to go or cgo, as in:
// 
// export GODEBUG=netdns=go    # force pure Go resolver
// export GODEBUG=netdns=cgo   # force native resolver (cgo, win32)
// 
// The decision can also be forced while building the Go source tree
// by setting the netgo or netcgo build tag.
// The netgo build tag disables entirely the use of the native (CGO) resolver,
// meaning the Go resolver is the only one that can be used.
// With the netcgo build tag the native and the pure Go resolver are compiled into the binary,
// but the native (CGO) resolver is preferred over the Go resolver.
// With netcgo, the Go resolver can still be forced at runtime with GODEBUG=netdns=go.
// 
// A numeric netdns setting, as in GODEBUG=netdns=1, causes the resolver
// to print debugging information about its decisions.
// To force a particular resolver while also printing debugging information,
// join the two settings by a plus sign, as in GODEBUG=netdns=go+1.
// 
// The Go resolver will send an EDNS0 additional header with a DNS request,
// to signal a willingness to accept a larger DNS packet size.
// This can reportedly cause sporadic failures with the DNS server run
// by some modems and routers. Setting GODEBUG=netedns0=0 will disable
// sending the additional header.
// 
// On macOS, if Go code that uses the net package is built with
// -buildmode=c-archive, linking the resulting archive into a C program
// requires passing -lresolv when linking the C code.
// 
// On Plan 9, the resolver always accesses /net/cs and /net/dns.
// 
// On Windows, in Go 1.18.x and earlier, the resolver always used C
// library functions, such as GetAddrInfo and DnsQuery.
// 

// Translated from go1.27.5 src/net/net.go
module net

import context
import errors
import internal.poll
import io
import os
import sync
import syscall
import time
import unsafe as _

// Addr represents a network end point address.
// The two methods `Addr.network` and `Addr.string` conventionally return strings
// that can be passed as the arguments to `dial`, but the exact form
// and meaning of the strings is up to the implementation.
export interface Addr {
    function network() -> string
    function string() -> string
}

// Conn is a generic stream-oriented network connection.
// Multiple tasks may invoke methods on a Conn simultaneously.
export interface Conn {
    function read(b: [byte]) -> (integer, Error)
    function write(b: [byte]) -> (integer, Error)
    function close() -> Error
    function local_addr() -> Addr
    function remote_addr() -> Addr
    function set_deadline(t: time::Time) -> Error
    function set_read_deadline(t: time::Time) -> Error
    function set_write_deadline(t: time::Time) -> Error
}

struct Conn_inner {
    fd: &NetFD,
}

function (c: &Conn_inner).ok() -> boolean {
    return c != nil and c.fd != nil
}

// Conn.read implements the Conn Read method.
export function (mutable c: &Conn_inner).read(b: [byte]) -> (integer, Error) {
    if not c.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.fd.read(b)
    if err != nil and err != io::eof {
        err = &OpError { op: "read", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err }
    }
    return (n, err)
}

// Conn.write implements the Conn Write method.
export function (mutable c: &Conn_inner).write(b: [byte]) -> (integer, Error) {
    if not c.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.fd.write(b)
    if err != nil {
        err = &OpError { op: "write", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err }
    }
    return (n, err)
}

// Conn.close closes the connection.
export function (mutable c: &Conn_inner).close() -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    let mutable err = c.fd.close()
    if err != nil {
        err = &OpError { op: "close", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err }
    }
    return err
}

// Conn.local_addr returns the local network address.
// The Addr returned is shared by all invocations of LocalAddr, so
// do not modify it.
export function (mutable c: &Conn_inner).local_addr() -> Addr {
    if not c.ok() {
        return nil
    }
    return c.fd.laddr
}

// Conn.remote_addr returns the remote network address.
// The Addr returned is shared by all invocations of RemoteAddr, so
// do not modify it.
export function (mutable c: &Conn_inner).remote_addr() -> Addr {
    if not c.ok() {
        return nil
    }
    return c.fd.raddr
}

// Conn.set_deadline implements the Conn SetDeadline method.
export function (mutable c: &Conn_inner).set_deadline(t: time::Time) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    {
        let err = c.fd.set_deadline(t)
        if err != nil {
            return &OpError { op: "set", net: c.fd.net, source: nil, addr: c.fd.laddr, err: err }
        }
    }
    return nil
}

// Conn.set_read_deadline implements the Conn SetReadDeadline method.
export function (mutable c: &Conn_inner).set_read_deadline(t: time::Time) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    {
        let err = c.fd.set_read_deadline(t)
        if err != nil {
            return &OpError { op: "set", net: c.fd.net, source: nil, addr: c.fd.laddr, err: err }
        }
    }
    return nil
}

// Conn.set_write_deadline implements the Conn SetWriteDeadline method.
export function (mutable c: &Conn_inner).set_write_deadline(t: time::Time) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    {
        let err = c.fd.set_write_deadline(t)
        if err != nil {
            return &OpError { op: "set", net: c.fd.net, source: nil, addr: c.fd.laddr, err: err }
        }
    }
    return nil
}

// Conn.set_read_buffer sets the size of the operating system's
// receive buffer associated with the connection.
export function (mutable c: &Conn_inner).set_read_buffer(bytes: integer) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    {
        let err = set_read_buffer(c.fd, bytes)
        if err != nil {
            return &OpError { op: "set", net: c.fd.net, source: nil, addr: c.fd.laddr, err: err }
        }
    }
    return nil
}

// Conn.set_write_buffer sets the size of the operating system's
// transmit buffer associated with the connection.
export function (mutable c: &Conn_inner).set_write_buffer(bytes: integer) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    {
        let err = set_write_buffer(c.fd, bytes)
        if err != nil {
            return &OpError { op: "set", net: c.fd.net, source: nil, addr: c.fd.laddr, err: err }
        }
    }
    return nil
}

// Conn.file returns a copy of the underlying `os::File`.
// It is the caller's responsibility to close f when finished.
// Closing c does not affect f, and closing f does not affect c.
// The returned os.File's file descriptor is different from the connection's.
// Attempting to change properties of the original using this duplicate
// may or may not have the desired effect.
// On Windows, the returned os.File's file descriptor is not usable
// on other processes.
export function (mutable c: &Conn_inner).file() -> (&os::File, Error) {
    let mutable f: &os::File = nil
    let mutable err: Error = nil
    (f, err) = c.fd.dup()
    if err != nil {
        err = &OpError { op: "file", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err }
    }
    return (f, err)
}

// PacketConn is a generic packet-oriented network connection.
// Multiple tasks may invoke methods on a PacketConn simultaneously.
export interface PacketConn {
    function read_from(p: [byte]) -> (integer, Addr, Error)
    function write_to(p: [byte], addr: Addr) -> (integer, Error)
    function close() -> Error
    function local_addr() -> Addr
    function set_deadline(t: time::Time) -> Error
    function set_read_deadline(t: time::Time) -> Error
    function set_write_deadline(t: time::Time) -> Error
}

//go:linkname listener_backlog_cache net.listenerBacklogCache
let mutable listener_backlog_cache: struct { export once: sync::Once, val: integer }

// listener_backlog is a caching wrapper around maxListenerBacklog.
// listenerBacklog should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/database64128/tfo-go/v2
// - github.com/metacubex/tfo-go
// - github.com/sagernet/tfo-go
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname listener_backlog net.listenerBacklog
function listener_backlog() -> integer {
    listener_backlog_cache.once.do(function() {
        listener_backlog_cache.val = max_listener_backlog()
    })
    return listener_backlog_cache.val
}

// A Listener is a generic network listener for stream-oriented protocols.
// Multiple tasks may invoke methods on a Listener simultaneously.
export interface Listener {
    function accept() -> (Conn, Error)
    function close() -> Error
    function addr() -> Addr
}

// An Error represents a network error.
export interface ErrorValue extends Error {
    function timeout() -> boolean
    function temporary() -> boolean
}

//go:linkname err_no_suitable_address net.errNoSuitableAddress
// For connection setup operations.
let err_no_suitable_address = errors::new("no suitable address found")

//go:linkname err_missing_address net.errMissingAddress
// For connection setup and write operations.
let err_missing_address = errors::new("missing address")

//go:linkname err_canceled net.errCanceled
// For both read and write operations.
let err_canceled = CanceledError {}

//go:linkname err_write_to_connected net.ErrWriteToConnected
export let err_write_to_connected = errors::new("use of WriteTo with pre-connected connection")

// CanceledError lets us return the same error string we have always
// returned, while still being Is context.Canceled.
struct CanceledError {}

export function (CanceledError).error() -> string {
    return "operation was canceled"
}

export function (CanceledError).is(err: Error) -> boolean {
    return err == context::canceled
}

//go:linkname map_err net.mapErr
// map_err maps from the context errors to the historical internal net
// error values.
function map_err(err: Error) -> Error {
    when err is {
        context::canceled => {
            return err_canceled
        }
        context::deadline_exceeded => {
            return err_timeout
        }
        _ => {
            return err
        }
    }
}

// OpError is the error type usually returned by functions in the net
// package. It describes the operation, network type, and address of
// an error.
export struct OpError {
    export op: string,
    export net: string,
    export source: Addr,
    export addr: Addr,
    export err: Error,
}

export function (e: &OpError).unwrap() -> Error {
    return e.err
}

export function (e: &OpError).error() -> string {
    if e == nil {
        return "<nil>"
    }
    let mutable s = e.op
    if e.net != "" {
        s += " " + e.net
    }
    if e.source != nil {
        s += " " + e.source.string()
    }
    if e.addr != nil {
        if e.source != nil {
            s += "->"
        } else {
            s += " "
        }
        s += e.addr.string()
    }
    s += ": " + e.err.error()
    return s
}

//go:linkname a_long_time_ago net.aLongTimeAgo
// a_long_time_ago is a non-zero time, far in the past, used for
// immediate cancellation of dials.
let a_long_time_ago = time::unix(1, 0)

//go:linkname no_deadline net.noDeadline
// no_deadline and noCancel are just zero values for
// readability with functions taking too many parameters.
let no_deadline = time::Time {}

//go:linkname no_cancel net.noCancel
let no_cancel = nil as Channel<struct {}>

interface Timeout {
    function timeout() -> boolean
}

export function (e: &OpError).timeout() -> boolean {
    {
        let (ne, ok) = try_as<&os::SyscallError>(e.err)
        if ok {
            let (t, ok) = try_as<Timeout>(ne.err)
            return ok and t.timeout()
        }
    }
    let (t, ok) = try_as<Timeout>(e.err)
    return ok and t.timeout()
}

interface Temporary {
    function temporary() -> boolean
}

export function (e: &OpError).temporary() -> boolean {
    if e.op == "accept" and is_conn_error(e.err) {
        return true
    }
    {
        let (ne, ok) = try_as<&os::SyscallError>(e.err)
        if ok {
            let (t, ok) = try_as<Temporary>(ne.err)
            return ok and t.temporary()
        }
    }
    let (t, ok) = try_as<Temporary>(e.err)
    return ok and t.temporary()
}

// A ParseError is the error type of literal network address parsers.
export struct ParseError {
    export type: string,
    export text: string,
}

export function (e: &ParseError).error() -> string {
    return "invalid " + e.type + ": " + e.text
}

export function (e: &ParseError).timeout() -> boolean {
    return false
}

export function (e: &ParseError).temporary() -> boolean {
    return false
}

export struct AddrError {
    export err: string,
    export addr: string,
}

export function (e: &AddrError).error() -> string {
    if e == nil {
        return "<nil>"
    }
    let mutable s = e.err
    if e.addr != "" {
        s = "address " + e.addr + ": " + s
    }
    return s
}

export function (e: &AddrError).timeout() -> boolean {
    return false
}

export function (e: &AddrError).temporary() -> boolean {
    return false
}

export type UnknownNetworkError = string

export function (e: UnknownNetworkError).error() -> string {
    return "unknown network " + (e as string)
}

export function (e: UnknownNetworkError).timeout() -> boolean {
    return false
}

export function (e: UnknownNetworkError).temporary() -> boolean {
    return false
}

export type InvalidAddrError = string

export function (e: InvalidAddrError).error() -> string {
    return e as string
}

export function (e: InvalidAddrError).timeout() -> boolean {
    return false
}

export function (e: InvalidAddrError).temporary() -> boolean {
    return false
}

//go:linkname err_timeout net.errTimeout
// err_timeout exists to return the historical "i/o timeout" string
// for context.DeadlineExceeded. See mapErr.
// It is also used when Dialer.Deadline is exceeded.
// error.Is(errTimeout, context.DeadlineExceeded) returns true.
// TODO(iant): We could consider changing this to os.ErrDeadlineExceeded
// in the future, if we make
// errors.Is(os.ErrDeadlineExceeded, context.DeadlineExceeded)
// return true.
let err_timeout: Error = &TimeoutError {}

struct TimeoutError {}

export function (e: &TimeoutError).error() -> string {
    return "i/o timeout"
}

export function (e: &TimeoutError).timeout() -> boolean {
    return true
}

export function (e: &TimeoutError).temporary() -> boolean {
    return true
}

export function (e: &TimeoutError).is(err: Error) -> boolean {
    return err == context::deadline_exceeded
}

// DNSConfigError represents an error reading the machine's DNS configuration.
// (No longer used; kept for compatibility.)
export struct DNSConfigError {
    export err: Error,
}

export function (e: &DNSConfigError).unwrap() -> Error {
    return e.err
}

export function (e: &DNSConfigError).error() -> string {
    return "error reading DNS config: " + e.err.error()
}

export function (e: &DNSConfigError).timeout() -> boolean {
    return false
}

export function (e: &DNSConfigError).temporary() -> boolean {
    return false
}

//go:linkname err_no_such_host net.errNoSuchHost
let err_no_such_host = &NotFoundError { s: "no such host" }

//go:linkname err_unknown_port net.errUnknownPort
let err_unknown_port = &NotFoundError { s: "unknown port" }

// NotFoundError is a special error understood by the newDNSError function,
// which causes a creation of a DNSError with IsNotFound field set to true.
struct NotFoundError {
    s: string,
}

export function (e: &NotFoundError).error() -> string {
    return e.s
}

// TemporaryError is an error type that implements the `ErrorValue` interface.
// It returns true from the Temporary method.
struct TemporaryError {
    s: string,
}

export function (e: &TemporaryError).error() -> string {
    return e.s
}

export function (e: &TemporaryError).temporary() -> boolean {
    return true
}

export function (e: &TemporaryError).timeout() -> boolean {
    return false
}

// DNSError represents a DNS lookup error.
export struct DNSError {
    export unwrap_err: Error,
    export err: string,
    export name: string,
    export server: string,
    export is_timeout: boolean,
    export is_temporary: boolean,
    export is_not_found: boolean,
}

//go:linkname new_dns_error net.newDNSError
// new_dns_error creates a new *DNSError.
// Based on the err, it sets the UnwrapErr, IsTimeout, IsTemporary, IsNotFound fields.
function new_dns_error(err: Error, name: string, server: string) -> &DNSError {
    let mutable is_timeout: boolean = false
    let mutable is_temporary: boolean = false
    let mutable unwrap_err: Error = nil
    {
        let (err, ok) = try_as<ErrorValue>(err)
        if ok {
            is_timeout = err.timeout()
            is_temporary = err.temporary()
        }
    }
    if errors::is(err, context::deadline_exceeded) or errors::is(err, context::canceled) {
        unwrap_err = err
    }
    let (_, is_not_found) = try_as<&NotFoundError>(err)
    return &DNSError {
        unwrap_err: unwrap_err,
        err: err.error(),
        name: name,
        server: server,
        is_timeout: is_timeout,
        is_temporary: is_temporary,
        is_not_found: is_not_found,
    }
}

// DNSError.unwrap returns e.UnwrapErr.
export function (e: &DNSError).unwrap() -> Error {
    return e.unwrap_err
}

export function (e: &DNSError).error() -> string {
    if e == nil {
        return "<nil>"
    }
    let mutable s = "lookup " + e.name
    if e.server != "" {
        s += " on " + e.server
    }
    s += ": " + e.err
    return s
}

// DNSError.timeout reports whether the DNS lookup is known to have timed out.
// This is not always known; a DNS lookup may fail due to a timeout
// and return a `DNSError` for which Timeout returns false.
export function (e: &DNSError).timeout() -> boolean {
    return e.is_timeout
}

// DNSError.temporary reports whether the DNS error is known to be temporary.
// This is not always known; a DNS lookup may fail due to a temporary
// error and return a `DNSError` for which Temporary returns false.
export function (e: &DNSError).temporary() -> boolean {
    return e.is_timeout or e.is_temporary
}

//go:linkname err_closed_inner net.errClosed
// err_closed_inner exists just so that the docs for ErrClosed don't mention
// the internal package poll.
let err_closed_inner = poll::err_net_closing

//go:linkname err_closed net.ErrClosed
// err_closed is the error returned by an I/O call on a network
// connection that has already been closed, or that is closed by
// another task before the I/O is completed. This may be wrapped
// in another error, and should normally be tested using
// errors.Is(err, net.ErrClosed).
export let err_closed: Error = err_closed_inner

// NoReadFrom can be embedded alongside another type to
// hide the ReadFrom method of that other type.
struct NoReadFrom {}

// NoReadFrom.read_from hides another ReadFrom method.
// It should never be called.
export function (NoReadFrom).read_from(_: io::Reader) -> (int64, Error) {
    panic("can't happen")
}

// TcpConnWithoutReadFrom implements all the methods of *TCPConn other
// than ReadFrom. This is used to permit ReadFrom to call io.Copy
// without leading to a recursive call to ReadFrom.
struct TcpConnWithoutReadFrom {
    no_read_from: NoReadFrom,
    export tcp_conn: &TCPConn,
}

export function (self_recv: TcpConnWithoutReadFrom).close() -> Error {
    return self_recv.tcp_conn.conn.close()
}

export function (self_recv: TcpConnWithoutReadFrom).close_read() -> Error {
    return self_recv.tcp_conn.close_read()
}

export function (self_recv: TcpConnWithoutReadFrom).close_write() -> Error {
    return self_recv.tcp_conn.close_write()
}

export function (self_recv: TcpConnWithoutReadFrom).file() -> (&os::File, Error) {
    return self_recv.tcp_conn.conn.file()
}

export function (self_recv: TcpConnWithoutReadFrom).local_addr() -> Addr {
    return self_recv.tcp_conn.conn.local_addr()
}

export function (self_recv: TcpConnWithoutReadFrom).multipath_tcp() -> (boolean, Error) {
    return self_recv.tcp_conn.multipath_tcp()
}

export function (self_recv: TcpConnWithoutReadFrom).read(b: [byte]) -> (integer, Error) {
    return self_recv.tcp_conn.conn.read(b)
}

export function (self_recv: TcpConnWithoutReadFrom).remote_addr() -> Addr {
    return self_recv.tcp_conn.conn.remote_addr()
}

export function (self_recv: TcpConnWithoutReadFrom).set_deadline(t: time::Time) -> Error {
    return self_recv.tcp_conn.conn.set_deadline(t)
}

export function (self_recv: TcpConnWithoutReadFrom).set_keep_alive(keepalive: boolean) -> Error {
    return self_recv.tcp_conn.set_keep_alive(keepalive)
}

export function (self_recv: TcpConnWithoutReadFrom).set_keep_alive_config(config: KeepAliveConfig) -> Error {
    return self_recv.tcp_conn.set_keep_alive_config(config)
}

export function (self_recv: TcpConnWithoutReadFrom).set_keep_alive_period(d: time::Duration) -> Error {
    return self_recv.tcp_conn.set_keep_alive_period(d)
}

export function (self_recv: TcpConnWithoutReadFrom).set_linger(sec: integer) -> Error {
    return self_recv.tcp_conn.set_linger(sec)
}

export function (self_recv: TcpConnWithoutReadFrom).set_no_delay(no_delay: boolean) -> Error {
    return self_recv.tcp_conn.set_no_delay(no_delay)
}

export function (self_recv: TcpConnWithoutReadFrom).set_read_buffer(bytes: integer) -> Error {
    return self_recv.tcp_conn.conn.set_read_buffer(bytes)
}

export function (self_recv: TcpConnWithoutReadFrom).set_read_deadline(t: time::Time) -> Error {
    return self_recv.tcp_conn.conn.set_read_deadline(t)
}

export function (self_recv: TcpConnWithoutReadFrom).set_write_buffer(bytes: integer) -> Error {
    return self_recv.tcp_conn.conn.set_write_buffer(bytes)
}

export function (self_recv: TcpConnWithoutReadFrom).set_write_deadline(t: time::Time) -> Error {
    return self_recv.tcp_conn.conn.set_write_deadline(t)
}

export function (self_recv: TcpConnWithoutReadFrom).syscall_conn() -> (syscall::RawConn, Error) {
    return self_recv.tcp_conn.syscall_conn()
}

export function (self_recv: TcpConnWithoutReadFrom).write(b: [byte]) -> (integer, Error) {
    return self_recv.tcp_conn.conn.write(b)
}

export function (self_recv: TcpConnWithoutReadFrom).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.tcp_conn.write_to(w)
}

function (self_recv: TcpConnWithoutReadFrom).ok() -> boolean {
    return self_recv.tcp_conn.conn.ok()
}

//go:linkname generic_read_from net.genericReadFrom
// Fallback implementation of io.ReaderFrom's ReadFrom, when sendfile isn't
// applicable.
function generic_read_from(c: &TCPConn, r: io::Reader) -> (int64, Error) {
    return io::copy(TcpConnWithoutReadFrom { tcp_conn: c }, r)
}

// NoWriteTo can be embedded alongside another type to
// hide the WriteTo method of that other type.
struct NoWriteTo {}

// NoWriteTo.write_to hides another WriteTo method.
// It should never be called.
export function (NoWriteTo).write_to(_: io::Writer) -> (int64, Error) {
    panic("can't happen")
}

// TcpConnWithoutWriteTo implements all the methods of *TCPConn other
// than WriteTo. This is used to permit WriteTo to call io.Copy
// without leading to a recursive call to WriteTo.
struct TcpConnWithoutWriteTo {
    no_write_to: NoWriteTo,
    export tcp_conn: &TCPConn,
}

export function (self_recv: TcpConnWithoutWriteTo).close() -> Error {
    return self_recv.tcp_conn.conn.close()
}

export function (self_recv: TcpConnWithoutWriteTo).close_read() -> Error {
    return self_recv.tcp_conn.close_read()
}

export function (self_recv: TcpConnWithoutWriteTo).close_write() -> Error {
    return self_recv.tcp_conn.close_write()
}

export function (self_recv: TcpConnWithoutWriteTo).file() -> (&os::File, Error) {
    return self_recv.tcp_conn.conn.file()
}

export function (self_recv: TcpConnWithoutWriteTo).local_addr() -> Addr {
    return self_recv.tcp_conn.conn.local_addr()
}

export function (self_recv: TcpConnWithoutWriteTo).multipath_tcp() -> (boolean, Error) {
    return self_recv.tcp_conn.multipath_tcp()
}

export function (self_recv: TcpConnWithoutWriteTo).read(b: [byte]) -> (integer, Error) {
    return self_recv.tcp_conn.conn.read(b)
}

export function (self_recv: TcpConnWithoutWriteTo).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.tcp_conn.read_from(r)
}

export function (self_recv: TcpConnWithoutWriteTo).remote_addr() -> Addr {
    return self_recv.tcp_conn.conn.remote_addr()
}

export function (self_recv: TcpConnWithoutWriteTo).set_deadline(t: time::Time) -> Error {
    return self_recv.tcp_conn.conn.set_deadline(t)
}

export function (self_recv: TcpConnWithoutWriteTo).set_keep_alive(keepalive: boolean) -> Error {
    return self_recv.tcp_conn.set_keep_alive(keepalive)
}

export function (self_recv: TcpConnWithoutWriteTo).set_keep_alive_config(config: KeepAliveConfig) -> Error {
    return self_recv.tcp_conn.set_keep_alive_config(config)
}

export function (self_recv: TcpConnWithoutWriteTo).set_keep_alive_period(d: time::Duration) -> Error {
    return self_recv.tcp_conn.set_keep_alive_period(d)
}

export function (self_recv: TcpConnWithoutWriteTo).set_linger(sec: integer) -> Error {
    return self_recv.tcp_conn.set_linger(sec)
}

export function (self_recv: TcpConnWithoutWriteTo).set_no_delay(no_delay: boolean) -> Error {
    return self_recv.tcp_conn.set_no_delay(no_delay)
}

export function (self_recv: TcpConnWithoutWriteTo).set_read_buffer(bytes: integer) -> Error {
    return self_recv.tcp_conn.conn.set_read_buffer(bytes)
}

export function (self_recv: TcpConnWithoutWriteTo).set_read_deadline(t: time::Time) -> Error {
    return self_recv.tcp_conn.conn.set_read_deadline(t)
}

export function (self_recv: TcpConnWithoutWriteTo).set_write_buffer(bytes: integer) -> Error {
    return self_recv.tcp_conn.conn.set_write_buffer(bytes)
}

export function (self_recv: TcpConnWithoutWriteTo).set_write_deadline(t: time::Time) -> Error {
    return self_recv.tcp_conn.conn.set_write_deadline(t)
}

export function (self_recv: TcpConnWithoutWriteTo).syscall_conn() -> (syscall::RawConn, Error) {
    return self_recv.tcp_conn.syscall_conn()
}

export function (self_recv: TcpConnWithoutWriteTo).write(b: [byte]) -> (integer, Error) {
    return self_recv.tcp_conn.conn.write(b)
}

function (self_recv: TcpConnWithoutWriteTo).ok() -> boolean {
    return self_recv.tcp_conn.conn.ok()
}

//go:linkname generic_write_to net.genericWriteTo
// Fallback implementation of io.WriterTo's WriteTo, when zero-copy isn't applicable.
function generic_write_to(c: &TCPConn, w: io::Writer) -> (int64, Error) {
    return io::copy(w, TcpConnWithoutWriteTo { tcp_conn: c })
}

//go:linkname thread_limit net.threadLimit
let mutable thread_limit: Channel<struct {}>

//go:linkname thread_once net.threadOnce
let mutable thread_once: sync::Once

//go:linkname acquire_thread net.acquireThread
function acquire_thread(ctx: context::Context) -> Error {
    thread_once.do(function() {
        thread_limit = Channel<struct {}>::new(concurrent_threads_limit())
    })
    wait race {
        thread_limit.send(struct {}) => {
            return nil
        }
        ctx.done().receive() => {
            return ctx.err()
        }
    }
}

//go:linkname release_thread net.releaseThread
function release_thread() {
    thread_limit.receive()
}

// BuffersWriter is the interface implemented by Conns that support a
// "writev"-like batch write optimization.
// writeBuffers should fully consume and write all chunks from the
// provided Buffers, else it should report a non-nil error.
interface BuffersWriter {
    private function write_buffers(_: &Buffers) -> (int64, Error)
}

// Buffers contains zero or more runs of bytes to write.
// On certain machines, for certain types of connections, this is
// optimized into an OS-specific batch write operation (such as
// "writev").
export type Buffers = [[byte]]

// Buffers.write_to writes contents of the buffers to w.
// WriteTo implements `io::WriterTo` for `Buffers`.
// WriteTo modifies the slice v as well as v[i] for 0 <= i < v.length(),
// but does not modify v[i][j] for any i, j.
export function (mutable v: &Buffers).write_to(w: io::Writer) -> (int64, Error) {
    let mutable n: int64 = 0
    {
        let (wv, ok) = try_as<BuffersWriter>(w)
        if ok {
            return wv.write_buffers(v)
        }
    }
    for b in *v {
        let (nb, err) = w.write(b)
        n += nb as int64
        if err != nil {
            v.consume(n)
            return (n, err)
        }
    }
    v.consume(n)
    return (n, nil)
}

// Buffers.read from the buffers.
// Read implements `io::Reader` for `Buffers`.
// Read modifies the slice v as well as v[i] for 0 <= i < v.length(),
// but does not modify v[i][j] for any i, j.
export function (mutable v: &Buffers).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    while p.length() > 0 and (*v).length() > 0 {
        let n0 = p.copy_from((*v)[0])
        v.consume(n0 as int64)
        p = p[n0..]
        n += n0
    }
    if (*v).length() == 0 {
        err = io::eof
    }
    return (n, err)
}

function (mutable v: &Buffers).consume(mutable n: int64) {
    while (*v).length() > 0 {
        let ln0 = (*v)[0].length() as int64
        if ln0 > n {
            (*v)[0] = (*v)[0][n..]
            return
        }
        n -= ln0
        (*v)[0] = nil
        *v = (*v)[1..]
    }
}
