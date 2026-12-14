// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/error_test.go
module net

import context
import errors
import fmt
import internal.poll
import io
import io.fs
import net.internal.socktest
import os
import runtime
import strings
import testing
import time

function (e: &OpError).is_valid() -> Error {
    if e.op == "" {
        return fmt::errorf("OpError.Op is empty: %v", e)
    }
    if e.net == "" {
        return fmt::errorf("OpError.Net is empty: %v", e)
    }
    for addr in [e.source, e.addr] {
        when addr is {
            nil => {
            }
            &TCPAddr as addr => {
                if addr == nil {
                    return fmt::errorf("OpError.Source or Addr is non-nil interface: %#v, %v", addr, e)
                }
            }
            &UDPAddr as addr => {
                if addr == nil {
                    return fmt::errorf("OpError.Source or Addr is non-nil interface: %#v, %v", addr, e)
                }
            }
            &IPAddr as addr => {
                if addr == nil {
                    return fmt::errorf("OpError.Source or Addr is non-nil interface: %#v, %v", addr, e)
                }
            }
            &IPNet as addr => {
                if addr == nil {
                    return fmt::errorf("OpError.Source or Addr is non-nil interface: %#v, %v", addr, e)
                }
            }
            &UnixAddr as addr => {
                if addr == nil {
                    return fmt::errorf("OpError.Source or Addr is non-nil interface: %#v, %v", addr, e)
                }
            }
            &PipeAddr as addr => {
                if addr == nil {
                    return fmt::errorf("OpError.Source or Addr is non-nil interface: %#v, %v", addr, e)
                }
            }
            FileAddr as addr => {
                if addr == "" {
                    return fmt::errorf("OpError.Source or Addr is empty: %#v, %v", addr, e)
                }
            }
            _ => {
                return fmt::errorf("OpError.Source or Addr is unknown type: %T, %v", addr, e)
            }
        }
    }
    if e.err == nil {
        return fmt::errorf("OpError.Err is empty: %v", e)
    }
    return nil
}

// parse_dial_error parses nestedErr and reports whether it is a valid
// error value from Dial, Listen functions.
// It returns nil when nestedErr is valid.
function parse_dial_error(mutable nested_err: Error) -> Error {
    if nested_err == nil {
        return nil
    }
    when nested_err is {
        &OpError as err => {
            {
                let err = err.is_valid()
                if err != nil {
                    return err
                }
            }
            nested_err = err.err
            jump 'second
        }
    }
    return fmt::errorf("unexpected type on 1st nested level: %T", nested_err)
    label 'second:
    if is_platform_error(nested_err) {
        return nil
    }
    when nested_err is {
        &AddrError | &TimeoutError | &DNSError | InvalidAddrError | &ParseError | &poll::DeadlineExceededError | UnknownNetworkError => {
            return nil
        }
        interface { function is_addrinfo_errno() } => {
            return nil
        }
        &os::SyscallError as err => {
            nested_err = err.err
            jump 'third
        }
        &fs::PathError as err => {
            nested_err = err.err
            jump 'third
        }
    }
    when nested_err is {
        err_canceled | err_closed | err_missing_address | err_no_suitable_address | context::deadline_exceeded | context::canceled => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 2nd nested level: %T", nested_err)
    label 'third:
    if is_platform_error(nested_err) {
        return nil
    }
    return fmt::errorf("unexpected type on 3rd nested level: %T", nested_err)
}

let dial_error_tests: [struct { network: string, address: string }] = [
    struct { network: string, address: string } { network: "foo", address: "" },
    struct { network: string, address: string } { network: "bar", address: "baz" },
    struct { network: string, address: string } { network: "datakit", address: "mh/astro/r70" },
    struct { network: string, address: string } { network: "tcp", address: "" },
    struct { network: string, address: string } { network: "tcp", address: "127.0.0.1:☺" },
    struct { network: string, address: string } { network: "tcp", address: "no-such-name:80" },
    struct { network: string, address: string } { network: "tcp", address: "mh/astro/r70:http" },
    struct { network: string, address: string } { network: "tcp", address: join_host_port("127.0.0.1", "-1") },
    struct { network: string, address: string } { network: "tcp", address: join_host_port("127.0.0.1", "123456789") },
    struct { network: string, address: string } { network: "udp", address: join_host_port("127.0.0.1", "-1") },
    struct { network: string, address: string } { network: "udp", address: join_host_port("127.0.0.1", "123456789") },
    struct { network: string, address: string } { network: "ip:icmp", address: "127.0.0.1" },
    struct { network: string, address: string } { network: "unix", address: "/path/to/somewhere" },
    struct { network: string, address: string } { network: "unixgram", address: "/path/to/somewhere" },
    struct { network: string, address: string } { network: "unixpacket", address: "/path/to/somewhere" }
]

export function test_dial_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("%s does not have full support of socktest", runtime::GOOS)
        }
    }
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = function(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        return (nil, &DNSError { err: "dial error test", name: "name", server: "server", is_timeout: true })
    }
    sw.set(socktest::FILTER_CONNECT, function(so: &socktest::Status) -> (socktest::AfterFilter, Error) {
        return (nil, err_op_not_supported)
    })
    defer sw.set(socktest::FILTER_CONNECT, nil)
    let mutable d = Dialer { timeout: SOME_TIMEOUT }
    for (i, tt) in dial_error_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let (c, mutable err) = d.dial(tt.network, tt.address)
            if err == nil {
                t.common.errorf("should fail; %s:%s->%s", c.local_addr().network(), c.local_addr(), c.remote_addr())
                c.close()
                return
            }
            if tt.network == "tcp" or tt.network == "udp" {
                let mutable nerr = err
                {
                    let (op, ok) = try_as<&OpError>(nerr)
                    if ok {
                        nerr = op.err
                    }
                }
                {
                    let (sys, ok) = try_as<&os::SyscallError>(nerr)
                    if ok {
                        nerr = sys.err
                    }
                }
                if nerr == err_op_not_supported {
                    t.common.fatalf("should fail without %v; %s:%s->", nerr, tt.network, tt.address)
                }
            }
            if c != nil {
                t.common.errorf("Dial returned non-nil interface %T(%v) with err != nil", c, c)
            }
            {
                err = parse_dial_error(err)
                if err != nil {
                    t.common.error(err)
                }
            }
        })
    }
}

export function test_protocol_dial_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "solaris" | "illumos" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for network in ["tcp", "udp", "ip:4294967296", "unix", "unixpacket", "unixgram"] {
        let mutable err: Error = nil
        when network is {
            "tcp" => {
                (_, err) = dial_tcp(network, nil, &TCPAddr { port: 1 << 16 })
            }
            "udp" => {
                (_, err) = dial_udp(network, nil, &UDPAddr { port: 1 << 16 })
            }
            "ip:4294967296" => {
                (_, err) = dial_ip(network, nil, nil)
            }
            "unix" | "unixpacket" | "unixgram" => {
                (_, err) = dial_unix(network, nil, &UnixAddr { name: "//" })
            }
        }
        if err == nil {
            t.common.errorf("%s: should fail", network)
            continue
        }
        {
            let err = parse_dial_error(err)
            if err != nil {
                t.common.errorf("%s: %v", network, err)
                continue
            }
        }
        t.common.logf("%s: error as expected: %v", network, err)
    }
}

export function test_dial_addr_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    for tt in [struct { network: string, lit: string, addr: &TCPAddr } { network: "tcp4", lit: "::1", addr: nil }, struct { network: string, lit: string, addr: &TCPAddr } { network: "tcp4", lit: "", addr: &TCPAddr { ip: i_pv6loopback } }, struct { network: string, lit: string, addr: &TCPAddr } { network: "tcp6", lit: "", addr: &TCPAddr { ip: [0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef] } }] {
        let mutable desc = tt.lit
        if desc == "" {
            desc = tt.addr.string()
        }
        t.run(fmt::sprintf("%s/%s", tt.network, desc), function(mutable t: &testing::T) {
            let mutable err: Error = nil
            let mutable c: Conn = nil
            let mutable op: string = ""
            if tt.lit != "" {
                (c, err) = dial(tt.network, join_host_port(tt.lit, "0"))
                op = fmt::sprintf("Dial(%q, %q)", tt.network, join_host_port(tt.lit, "0"))
            } else {
                (c, err) = dial_tcp(tt.network, nil, tt.addr)
                op = fmt::sprintf("DialTCP(%q, %q)", tt.network, tt.addr)
            }
            t.common.logf("%s: %v", op, err)
            if err == nil {
                c.close()
                t.common.fatalf("%s succeeded, want error", op)
            }
            {
                let perr = parse_dial_error(err)
                if perr != nil {
                    t.common.fatal(perr)
                }
            }
            let operr = (assert_as<&OpError>(err)).err
            let (aerr, ok) = try_as<&AddrError>(operr)
            if not ok {
                t.common.fatalf("OpError.Err is %T, want *AddrError", operr)
            }
            let mutable want = tt.lit
            if tt.lit == "" {
                want = tt.addr.ip.string()
            }
            if aerr.addr != want {
                t.common.errorf("error Addr=%q, want %q", aerr.addr, want)
            }
        })
    }
}

let listen_error_tests: [struct { network: string, address: string }] = [
    struct { network: string, address: string } { network: "foo", address: "" },
    struct { network: string, address: string } { network: "bar", address: "baz" },
    struct { network: string, address: string } { network: "datakit", address: "mh/astro/r70" },
    struct { network: string, address: string } { network: "tcp", address: "127.0.0.1:☺" },
    struct { network: string, address: string } { network: "tcp", address: "no-such-name:80" },
    struct { network: string, address: string } { network: "tcp", address: "mh/astro/r70:http" },
    struct { network: string, address: string } { network: "tcp", address: join_host_port("127.0.0.1", "-1") },
    struct { network: string, address: string } { network: "tcp", address: join_host_port("127.0.0.1", "123456789") },
    struct { network: string, address: string } { network: "unix", address: "/path/to/somewhere" },
    struct { network: string, address: string } { network: "unixpacket", address: "/path/to/somewhere" }
]

export function test_listen_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("%s does not have full support of socktest", runtime::GOOS)
        }
    }
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = function(_: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        return (nil, &DNSError { err: "listen error test", name: "name", server: "server", is_timeout: true })
    }
    sw.set(socktest::FILTER_LISTEN, function(so: &socktest::Status) -> (socktest::AfterFilter, Error) {
        return (nil, err_op_not_supported)
    })
    defer sw.set(socktest::FILTER_LISTEN, nil)
    for (i, tt) in listen_error_tests {
        t.run(fmt::sprintf("%s_%s", tt.network, tt.address), function(mutable t: &testing::T) {
            let (ln, mutable err) = listen(tt.network, tt.address)
            if err == nil {
                t.common.errorf("#%d: should fail; %s:%s->", i, ln.addr().network(), ln.addr())
                ln.close()
                return
            }
            if tt.network == "tcp" {
                let mutable nerr = err
                {
                    let (op, ok) = try_as<&OpError>(nerr)
                    if ok {
                        nerr = op.err
                    }
                }
                {
                    let (sys, ok) = try_as<&os::SyscallError>(nerr)
                    if ok {
                        nerr = sys.err
                    }
                }
                if nerr == err_op_not_supported {
                    t.common.fatalf("#%d: should fail without %v; %s:%s->", i, nerr, tt.network, tt.address)
                }
            }
            if ln != nil {
                t.common.errorf("Listen returned non-nil interface %T(%v) with err != nil", ln, ln)
            }
            {
                err = parse_dial_error(err)
                if err != nil {
                    t.common.errorf("#%d: %v", i, err)
                }
            }
        })
    }
}

let listen_packet_error_tests: [struct { network: string, address: string }] = [
    struct { network: string, address: string } { network: "foo", address: "" },
    struct { network: string, address: string } { network: "bar", address: "baz" },
    struct { network: string, address: string } { network: "datakit", address: "mh/astro/r70" },
    struct { network: string, address: string } { network: "udp", address: "127.0.0.1:☺" },
    struct { network: string, address: string } { network: "udp", address: "no-such-name:80" },
    struct { network: string, address: string } { network: "udp", address: "mh/astro/r70:http" },
    struct { network: string, address: string } { network: "udp", address: join_host_port("127.0.0.1", "-1") },
    struct { network: string, address: string } { network: "udp", address: join_host_port("127.0.0.1", "123456789") }
]

export function test_listen_packet_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("%s does not have full support of socktest", runtime::GOOS)
        }
    }
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = function(_: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        return (nil, &DNSError { err: "listen error test", name: "name", server: "server", is_timeout: true })
    }
    for (i, tt) in listen_packet_error_tests {
        t.run(fmt::sprintf("%s_%s", tt.network, tt.address), function(mutable t: &testing::T) {
            let (c, mutable err) = listen_packet(tt.network, tt.address)
            if err == nil {
                t.common.errorf("#%d: should fail; %s:%s->", i, c.local_addr().network(), c.local_addr())
                c.close()
                return
            }
            if c != nil {
                t.common.errorf("ListenPacket returned non-nil interface %T(%v) with err != nil", c, c)
            }
            {
                err = parse_dial_error(err)
                if err != nil {
                    t.common.errorf("#%d: %v", i, err)
                }
            }
        })
    }
}

export function test_protocol_listen_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for network in ["tcp", "udp", "ip:4294967296", "unix", "unixpacket", "unixgram"] {
        let mutable err: Error = nil
        when network is {
            "tcp" => {
                (_, err) = listen_tcp(network, &TCPAddr { port: 1 << 16 })
            }
            "udp" => {
                (_, err) = listen_udp(network, &UDPAddr { port: 1 << 16 })
            }
            "ip:4294967296" => {
                (_, err) = listen_ip(network, nil)
            }
            "unix" | "unixpacket" => {
                (_, err) = listen_unix(network, &UnixAddr { name: "//" })
            }
            "unixgram" => {
                (_, err) = listen_unixgram(network, &UnixAddr { name: "//" })
            }
        }
        if err == nil {
            t.common.errorf("%s: should fail", network)
            continue
        }
        {
            err = parse_dial_error(err)
            if err != nil {
                t.common.errorf("%s: %v", network, err)
                continue
            }
        }
    }
}

// parse_read_error parses nestedErr and reports whether it is a valid
// error value from Read functions.
// It returns nil when nestedErr is valid.
function parse_read_error(mutable nested_err: Error) -> Error {
    if nested_err == nil {
        return nil
    }
    when nested_err is {
        &OpError as err => {
            {
                let err = err.is_valid()
                if err != nil {
                    return err
                }
            }
            nested_err = err.err
            jump 'second
        }
    }
    if nested_err == io::eof {
        return nil
    }
    return fmt::errorf("unexpected type on 1st nested level: %T", nested_err)
    label 'second:
    if is_platform_error(nested_err) {
        return nil
    }
    when nested_err is {
        &os::SyscallError as err => {
            nested_err = err.err
            jump 'third
        }
    }
    when nested_err is {
        err_closed | err_timeout | poll::err_not_pollable | os::err_deadline_exceeded => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 2nd nested level: %T", nested_err)
    label 'third:
    if is_platform_error(nested_err) {
        return nil
    }
    return fmt::errorf("unexpected type on 3rd nested level: %T", nested_err)
}

// parse_write_error parses nestedErr and reports whether it is a valid
// error value from Write functions.
// It returns nil when nestedErr is valid.
function parse_write_error(mutable nested_err: Error) -> Error {
    if nested_err == nil {
        return nil
    }
    when nested_err is {
        &OpError as err => {
            {
                let err = err.is_valid()
                if err != nil {
                    return err
                }
            }
            nested_err = err.err
            jump 'second
        }
    }
    return fmt::errorf("unexpected type on 1st nested level: %T", nested_err)
    label 'second:
    if is_platform_error(nested_err) {
        return nil
    }
    when nested_err is {
        &AddrError | &TimeoutError | &DNSError | InvalidAddrError | &ParseError | &poll::DeadlineExceededError | UnknownNetworkError => {
            return nil
        }
        interface { function is_addrinfo_errno() } => {
            return nil
        }
        &os::SyscallError as err => {
            nested_err = err.err
            jump 'third
        }
    }
    when nested_err is {
        err_canceled | err_closed | err_missing_address | err_timeout | os::err_deadline_exceeded | err_write_to_connected | io::err_unexpected_eof => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 2nd nested level: %T", nested_err)
    label 'third:
    if is_platform_error(nested_err) {
        return nil
    }
    return fmt::errorf("unexpected type on 3rd nested level: %T", nested_err)
}

// parse_close_error parses nestedErr and reports whether it is a valid
// error value from Close functions.
// It returns nil when nestedErr is valid.
function parse_close_error(mutable nested_err: Error, is_shutdown: boolean) -> Error {
    if nested_err == nil {
        return nil
    }
    let want = "use of closed network connection"
    if not is_shutdown and not strings::contains(nested_err.error(), want) {
        return fmt::errorf("error string %q does not contain expected string %q", nested_err, want)
    }
    if not is_shutdown and not errors::is(nested_err, err_closed) {
        return fmt::errorf("errors.Is(%v, errClosed) returns false, want true", nested_err)
    }
    when nested_err is {
        &OpError as err => {
            {
                let err = err.is_valid()
                if err != nil {
                    return err
                }
            }
            nested_err = err.err
            jump 'second
        }
    }
    return fmt::errorf("unexpected type on 1st nested level: %T", nested_err)
    label 'second:
    if is_platform_error(nested_err) {
        return nil
    }
    when nested_err is {
        &os::SyscallError as err => {
            nested_err = err.err
            jump 'third
        }
        &fs::PathError as err => {
            nested_err = err.err
            jump 'third
        }
    }
    when nested_err is {
        err_closed => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 2nd nested level: %T", nested_err)
    label 'third:
    if is_platform_error(nested_err) {
        return nil
    }
    when nested_err is {
        fs::err_closed => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 3rd nested level: %T", nested_err)
}

export function test_close_error(mutable t: &testing::T) {
    t.run("tcp", function(mutable t: &testing::T) {
        let ln = new_local_listener(t, "tcp")
        defer ln.close()
        let (c, mutable err) = dial(ln.addr().network(), ln.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        {
            let mutable i = 0
            while i < 3 {
                err = (assert_as<&TCPConn>(c)).close_read()
                {
                    let perr = parse_close_error(err, true)
                    if perr != nil {
                        t.common.errorf("#%d: %v", i, perr)
                    }
                }
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < 3 {
                err = (assert_as<&TCPConn>(c)).close_write()
                {
                    let perr = parse_close_error(err, true)
                    if perr != nil {
                        t.common.errorf("#%d: %v", i, perr)
                    }
                }
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < 3 {
                err = c.close()
                {
                    let perr = parse_close_error(err, false)
                    if perr != nil {
                        t.common.errorf("#%d: %v", i, perr)
                    }
                }
                err = ln.close()
                {
                    let perr = parse_close_error(err, false)
                    if perr != nil {
                        t.common.errorf("#%d: %v", i, perr)
                    }
                }
                i += 1
            }
        }
    })
    t.run("udp", function(mutable t: &testing::T) {
        if not testable_network("udp") {
            t.common.skipf("skipping: udp not available")
        }
        let (pc, mutable err) = listen_packet("udp", "127.0.0.1:0")
        if err != nil {
            t.common.fatal(err)
        }
        defer pc.close()
        {
            let mutable i = 0
            while i < 3 {
                err = pc.close()
                {
                    let perr = parse_close_error(err, false)
                    if perr != nil {
                        t.common.errorf("#%d: %v", i, perr)
                    }
                }
                i += 1
            }
        }
    })
}

// parse_accept_error parses nestedErr and reports whether it is a valid
// error value from Accept functions.
// It returns nil when nestedErr is valid.
function parse_accept_error(mutable nested_err: Error) -> Error {
    if nested_err == nil {
        return nil
    }
    when nested_err is {
        &OpError as err => {
            {
                let err = err.is_valid()
                if err != nil {
                    return err
                }
            }
            nested_err = err.err
            jump 'second
        }
    }
    return fmt::errorf("unexpected type on 1st nested level: %T", nested_err)
    label 'second:
    if is_platform_error(nested_err) {
        return nil
    }
    when nested_err is {
        &os::SyscallError as err => {
            nested_err = err.err
            jump 'third
        }
        &fs::PathError as err => {
            nested_err = err.err
            jump 'third
        }
    }
    when nested_err is {
        err_closed | err_timeout | poll::err_not_pollable | os::err_deadline_exceeded => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 2nd nested level: %T", nested_err)
    label 'third:
    if is_platform_error(nested_err) {
        return nil
    }
    return fmt::errorf("unexpected type on 3rd nested level: %T", nested_err)
}

export function test_accept_error(mutable t: &testing::T) {
    let handler = function(ls: &LocalServer, ln: Listener) {
        loop {
            (assert_as<&TCPListener>(ln)).set_deadline(time::now().add(5 * time::MILLISECOND))
            let (c, err) = ln.accept()
            {
                let perr = parse_accept_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            if err != nil {
                if c != nil {
                    t.common.errorf("Accept returned non-nil interface %T(%v) with err != nil", c, c)
                }
                {
                    let (nerr, ok) = try_as<ErrorValue>(err)
                    if not ok or (not nerr.timeout() and not nerr.temporary()) {
                        return
                    }
                }
                continue
            }
            c.close()
        }
    }
    let mutable ls = new_local_server(t, "tcp")
    {
        let err = ls.buildup(handler)
        if err != nil {
            ls.teardown()
            t.common.fatal(err)
        }
    }
    time::sleep(100 * time::MILLISECOND)
    ls.teardown()
}

// parse_common_error parses nestedErr and reports whether it is a valid
// error value from miscellaneous functions.
// It returns nil when nestedErr is valid.
function parse_common_error(mutable nested_err: Error) -> Error {
    if nested_err == nil {
        return nil
    }
    when nested_err is {
        &OpError as err => {
            {
                let err = err.is_valid()
                if err != nil {
                    return err
                }
            }
            nested_err = err.err
            jump 'second
        }
    }
    return fmt::errorf("unexpected type on 1st nested level: %T", nested_err)
    label 'second:
    if is_platform_error(nested_err) {
        return nil
    }
    when nested_err is {
        &os::SyscallError as err => {
            nested_err = err.err
            jump 'third
        }
        &os::LinkError as err => {
            nested_err = err.err
            jump 'third
        }
        &fs::PathError as err => {
            nested_err = err.err
            jump 'third
        }
    }
    when nested_err is {
        err_closed => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 2nd nested level: %T", nested_err)
    label 'third:
    if is_platform_error(nested_err) {
        return nil
    }
    return fmt::errorf("unexpected type on 3rd nested level: %T", nested_err)
}

export function test_file_error(mutable t: &testing::T) {
    let (mutable f, mutable err) = os::create_temp("", "go-nettest")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove(f.name())
    defer f.close()
    let mutable c: Conn = nil
    (c, err) = file_conn(f)
    if err != nil {
        if c != nil {
            t.common.errorf("FileConn returned non-nil interface %T(%v) with err != nil", c, c)
        }
        {
            let perr = parse_common_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
    } else {
        c.close()
        t.common.error("should fail")
    }
    let mutable ln: Listener = nil
    (ln, err) = file_listener(f)
    if err != nil {
        if ln != nil {
            t.common.errorf("FileListener returned non-nil interface %T(%v) with err != nil", ln, ln)
        }
        {
            let perr = parse_common_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
    } else {
        ln.close()
        t.common.error("should fail")
    }
    let mutable pc: PacketConn = nil
    (pc, err) = file_packet_conn(f)
    if err != nil {
        if pc != nil {
            t.common.errorf("FilePacketConn returned non-nil interface %T(%v) with err != nil", pc, pc)
        }
        {
            let perr = parse_common_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
    } else {
        pc.close()
        t.common.error("should fail")
    }
    ln = new_local_listener(t, "tcp")
    {
        let mutable i = 0
        while i < 3 {
            let (mutable f, err) = (assert_as<&TCPListener>(ln)).file()
            if err != nil {
                {
                    let perr = parse_common_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
            } else {
                f.close()
            }
            ln.close()
            i += 1
        }
    }
}

function parse_lookup_port_error(nested_err: Error) -> Error {
    if nested_err == nil {
        return nil
    }
    when nested_err is {
        &AddrError | &DNSError => {
            return nil
        }
        &fs::PathError => {
            return nil
        }
    }
    return fmt::errorf("unexpected type on 1st nested level: %T", nested_err)
}

export function test_context_error(mutable t: &testing::T) {
    if not errors::is(err_canceled, context::canceled) {
        t.common.error("errCanceled is not context.Canceled")
    }
    if not errors::is(err_timeout, context::deadline_exceeded) {
        t.common.error("errTimeout is not context.DeadlineExceeded")
    }
}
