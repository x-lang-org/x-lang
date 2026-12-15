// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/nettest/conn_test.x
module nettest_test

import bytes
import errors
import internal.nettest
import io
import net
import os
import testing
import testing.synctest
import time

export function test_conn_read_write(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let (mutable cli_conn, mutable srv_conn) = nettest::new_conn_pair()
        let cli_data = "hello" as [byte]
        let srv_data = "HELLO" as [byte]
        {
            let (n, err) = cli_conn.write(cli_data)
            if n != cli_data.length() or err != nil {
                t.fatalf("cliConn.Write(%q) = %v, %v; want %v, nil", cli_data, n, err, cli_data.length())
            }
        }
        {
            let err = cli_conn.close_write()
            if err != nil {
                t.fatalf("cliConn.CloseWrite() = %v, want nil", err)
            }
        }
        {
            let (n, err) = srv_conn.write(srv_data)
            if n != srv_data.length() or err != nil {
                t.fatalf("srvConn.Write(%q) = %v, %v; want %v, nil", srv_data, n, err, srv_data.length())
            }
        }
        {
            let err = srv_conn.close_write()
            if err != nil {
                t.fatalf("cliConn.CloseWrite() = %v, want nil", err)
            }
        }
        let (got_cli, mutable err) = io::read_all(cli_conn)
        if not bytes::equal(got_cli, srv_data) or err != nil {
            t.fatalf("io.ReadAll(cliConn) = %q, %v; want %v, nil", got_cli, err, srv_data)
        }
        let (got_srv, _re_0_1) = io::read_all(srv_conn)
        err = _re_0_1
        if not bytes::equal(got_srv, cli_data) or err != nil {
            t.fatalf("io.ReadAll(srvConn) = %q, %v; want %v, nil", got_srv, err, cli_data)
        }
    })
}

export function test_conn_zero_buffer(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let (mutable rconn, mutable wconn) = nettest::new_conn_pair()
        rconn.set_read_buffer_size(0)
        let mutable read_done: boolean = false
        let mutable write_done: boolean = false
        concurrently { function() {
            rconn.read(([byte])::with_length(100))
            read_done = true
        }() }
        concurrently { function() {
            wconn.write("a" as [byte])
            write_done = true
        }() }
        synctest::wait()
        if read_done or write_done {
            t.errorf("before unblocking: readDone=%v, writeDone=%v; want false", read_done, write_done)
        }
        wconn.close()
        synctest::wait()
        if not read_done or not write_done {
            t.errorf("after unblocking: readDone=%v, writeDone=%v; want true", read_done, write_done)
        }
    })
}

export function test_conn_partial_write(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        const READ_SIZE = 5
        let data = "0123456789" as [byte]
        let (mutable rconn, mutable wconn) = nettest::new_conn_pair()
        rconn.set_read_buffer_size(1)
        concurrently { function() {
            let got = ([byte])::with_length(READ_SIZE)
            {
                let (n, err) = io::read_full(rconn, got)
                if n != READ_SIZE or err != nil {
                    t.errorf("io.ReadFull() = %v, %v; want %v, nil", n, err, READ_SIZE)
                }
            }
            {
                let want = data[..<READ_SIZE]
                if not bytes::equal(got, want) {
                    t.errorf("read %q, want %q", got, want)
                }
            }
            synctest::wait()
            rconn.close()
        }() }
        let (n, err) = wconn.write(data)
        if n != READ_SIZE + 1 or err == nil {
            t.errorf("Write() = %v, %v; want %v, error", n, err, READ_SIZE + 1)
        }
    })
}

export function test_conn_read_deadline(mutable t: &testing::T) {
    for unblock in (([struct { name: string, f: (&nettest::Conn) -> unit }]) { struct { name: string, f: (&nettest::Conn) -> unit } { name: "Write", f: function(mutable c: &nettest::Conn) {
        c.write("x" as [byte])
    } }, struct { name: string, f: (&nettest::Conn) -> unit } { name: "Close", f: function(mutable c: &nettest::Conn) {
        c.close()
    } }, struct { name: string, f: (&nettest::Conn) -> unit } { name: "CloseWrite", f: function(mutable c: &nettest::Conn) {
        c.close_write()
    } } }) {
        for set_deadline in (([struct { name: string, f: (&nettest::Conn, time::Time) -> Error }]) { struct { name: string, f: (&nettest::Conn, time::Time) -> Error } { name: "SetDeadline", f: (&nettest::Conn)::set_deadline }, struct { name: string, f: (&nettest::Conn, time::Time) -> Error } { name: "SetReadDeadline", f: (&nettest::Conn)::set_read_deadline } }) {
            t.run(unblock.name + "/" + set_deadline.name, function(t: &testing::T) {
                test_deadline(t, function() -> DeadlineTest {
                    let (mutable rconn, wconn) = nettest::new_conn_pair()
                    return DeadlineTest {
                        what: "Read()",
                        block: function() -> Error {
                            let (_, err) = rconn.read(([byte])::with_length(1))
                            return err
                        },
                        unblock: function() {
                            unblock.f(wconn)
                        },
                        set_deadline: function(d: time::Duration) {
                            set_deadline.f(rconn, time::now().add(d))
                        },
                    }
                })
            })
        }
    }
}

export function test_conn_write_deadline(mutable t: &testing::T) {
    for unblock in (([struct { name: string, f: (&nettest::Conn) -> unit }]) { struct { name: string, f: (&nettest::Conn) -> unit } { name: "Read", f: function(c: &nettest::Conn) {
        io::copy(io::discard, c)
    } }, struct { name: string, f: (&nettest::Conn) -> unit } { name: "Close", f: function(mutable c: &nettest::Conn) {
        c.close()
    } }, struct { name: string, f: (&nettest::Conn) -> unit } { name: "CloseRead", f: function(mutable c: &nettest::Conn) {
        c.close_read()
    } } }) {
        for set_deadline in (([struct { name: string, f: (&nettest::Conn, time::Time) -> Error }]) { struct { name: string, f: (&nettest::Conn, time::Time) -> Error } { name: "SetDeadline", f: (&nettest::Conn)::set_deadline }, struct { name: string, f: (&nettest::Conn, time::Time) -> Error } { name: "SetWriteDeadline", f: (&nettest::Conn)::set_write_deadline } }) {
            t.run(unblock.name + "/" + set_deadline.name, function(t: &testing::T) {
                test_deadline(t, function() -> DeadlineTest {
                    let (mutable rconn, mutable wconn) = nettest::new_conn_pair()
                    rconn.set_read_buffer_size(1)
                    return DeadlineTest {
                        what: "Write()",
                        block: function() -> Error {
                            let (_, err) = wconn.write("1234" as [byte])
                            wconn.close()
                            return err
                        },
                        unblock: function() {
                            concurrently { unblock.f(rconn) }
                        },
                        set_deadline: function(d: time::Duration) {
                            set_deadline.f(wconn, time::now().add(d))
                        },
                    }
                })
            })
        }
    }
}

export function test_conn_can_read(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let (mutable rconn, mutable wconn) = nettest::new_conn_pair()
        {
            let got = rconn.can_read()
            let want = false
            if got != want {
                t.fatalf("before writing data: rconn.CanRead() = %v, want %v", got, want)
            }
        }
        wconn.write("a" as [byte])
        {
            let got = rconn.can_read()
            let want = true
            if got != want {
                t.fatalf("after writing data: rconn.CanRead() = %v, want %v", got, want)
            }
        }
        rconn.read(([byte])::with_length(1))
        {
            let got = rconn.can_read()
            let want = false
            if got != want {
                t.fatalf("after reading data: rconn.CanRead() = %v, want %v", got, want)
            }
        }
        wconn.close()
        {
            let got = rconn.can_read()
            let want = true
            if got != want {
                t.fatalf("after closing: rconn.CanRead() = %v, want %v", got, want)
            }
        }
    })
}

export function test_conn_is_closed(t: &testing::T) {
    for test in (([struct { name: string, f: () -> &nettest::Conn, want: boolean }]) { struct { name: string, f: () -> &nettest::Conn, want: boolean } { name: "unclosed", f: function() -> &nettest::Conn {
        let (conn, _) = nettest::new_conn_pair()
        return conn
    }, want: false }, struct { name: string, f: () -> &nettest::Conn, want: boolean } { name: "closed", f: function() -> &nettest::Conn {
        let (mutable conn, _) = nettest::new_conn_pair()
        conn.close()
        return conn
    }, want: true }, struct { name: string, f: () -> &nettest::Conn, want: boolean } { name: "read-closed", f: function() -> &nettest::Conn {
        let (mutable conn, _) = nettest::new_conn_pair()
        conn.close_read()
        return conn
    }, want: false }, struct { name: string, f: () -> &nettest::Conn, want: boolean } { name: "write-closed", f: function() -> &nettest::Conn {
        let (mutable conn, _) = nettest::new_conn_pair()
        conn.close_write()
        return conn
    }, want: false }, struct { name: string, f: () -> &nettest::Conn, want: boolean } { name: "read-write-closed", f: function() -> &nettest::Conn {
        let (mutable conn, _) = nettest::new_conn_pair()
        conn.close_read()
        conn.close_write()
        return conn
    }, want: true } }) {
        synctest_subtest(t, test.name, function(mutable t: &testing::T) {
            let mutable conn = test.f()
            {
                let got = conn.is_closed()
                let want = test.want
                if got != want {
                    t.fatalf("conn.IsClosed() = %v, want %v", got, want)
                }
            }
            {
                let got = conn.peer().is_closed()
                let want = false
                if got != want {
                    t.fatalf("conn.Peer().IsClosed() = %v, want %v", got, want)
                }
            }
        })
    }
}

let any_error = errors::new("any")

function is_op_error(err: Error, want: Error) -> boolean {
    let (oe, ok) = try_as<&net::OpError>(err)
    return ok and (oe.err == want or want == any_error)
}

function want_conn_read_bytes(mutable t: &testing::T, c: &nettest::Conn, want: [byte]) {
    t.helper()
    let got = ([byte])::with_length(want.length())
    let (n, err) = io::read_full(c, got)
    if n < want.length() or err != nil {
        t.fatalf("io.ReadFull = %v, %v; want %v, nil", n, err, want.length())
    }
    if not bytes::equal(got, want) {
        t.fatalf("io.ReadFull read %q, want %q", got, want)
    }
}

function want_conn_read_err(mutable t: &testing::T, mutable c: &nettest::Conn, want: Error) {
    t.helper()
    let (n, err) = c.read(([byte])::with_length(1))
    if want == io::eof {
        if n != 0 or err != io::eof {
            t.fatalf("c.Read() = %v, %v; want 0, io.EOF", n, err)
        }
    } else {
        if n != 0 or not is_op_error(err, want) {
            t.fatalf("c.Read() = %v, %v; want 0, OpError{Err: %q}", n, err, want)
        }
    }
}

function want_conn_read_blocked(mutable t: &testing::T, mutable c: &nettest::Conn) {
    let mutable done = false
    concurrently { function() {
        let (n, err) = c.read(([byte])::with_length(1))
        if n != 0 or not errors::is(err, os::err_deadline_exceeded) {
            t.errorf("c.Read() = %v, %v; want 0, ErrDeadlineExceeded", n, err)
        }
        done = true
    }() }
    synctest::wait()
    if done {
        t.fatalf("Read unexpectedly returned before setting deadline")
    }
    c.set_read_deadline(time::now().add(-1 * time::SECOND))
    synctest::wait()
    c.set_read_deadline(time::Time {})
    if not done {
        t.fatalf("Read unexpectedly did not return after setting deadline")
    }
}

export function test_conn_set_read_error(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let want_err = errors::new("error")
        let (mutable rconn, mutable wconn) = nettest::new_conn_pair()
        rconn.set_read_error(want_err)
        wconn.write("one" as [byte])
        want_conn_read_bytes(t, rconn, "one" as [byte])
        want_conn_read_err(t, rconn, want_err)
        wconn.write("two" as [byte])
        want_conn_read_bytes(t, rconn, "two" as [byte])
        want_conn_read_err(t, rconn, want_err)
        rconn.set_read_error(nil)
        want_conn_read_blocked(t, rconn)
        rconn.set_read_error(want_err)
        wconn.write("three" as [byte])
        wconn.close()
        want_conn_read_bytes(t, rconn, "three" as [byte])
        want_conn_read_err(t, rconn, io::eof)
        rconn.set_read_error(nil)
        want_conn_read_err(t, rconn, io::eof)
        rconn.set_read_error(want_err)
        want_conn_read_err(t, rconn, io::eof)
        rconn.close()
        want_conn_read_err(t, rconn, net::err_closed)
    })
}

function want_conn_write_bytes(mutable t: &testing::T, mutable c: &nettest::Conn, b: [byte]) {
    t.helper()
    {
        let (n, err) = c.write(b)
        if n != b.length() or err != nil {
            t.fatalf("c.Write() = %v, %v; want %v, nil", n, err, b.length())
        }
    }
}

function want_conn_write_err(mutable t: &testing::T, mutable c: &nettest::Conn, want: Error) {
    t.helper()
    let (n, err) = c.write(([byte])::with_length(1))
    if n != 0 or not is_op_error(err, want) {
        t.fatalf("c.Write() = %v, %v; want 0, OpError{Err: %q}", n, err, want)
    }
}

export function test_conn_set_write_error(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let want_err = errors::new("error")
        let (rconn, mutable wconn) = nettest::new_conn_pair()
        wconn.set_write_error(want_err)
        want_conn_write_err(t, wconn, want_err)
        want_conn_read_blocked(t, rconn)
        wconn.set_write_error(nil)
        want_conn_write_bytes(t, wconn, "one" as [byte])
        wconn.set_write_error(want_err)
        want_conn_write_err(t, wconn, want_err)
        want_conn_read_bytes(t, rconn, "one" as [byte])
        wconn.close()
        want_conn_read_err(t, rconn, io::eof)
    })
}

export function test_conn_set_close_error(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let want_err = errors::new("error")
        let (rconn, mutable wconn) = nettest::new_conn_pair()
        wconn.set_close_error(want_err)
        {
            let (_, err) = wconn.write("one" as [byte])
            if err != nil {
                t.fatalf("wconn.Write = %v, want success", err)
            }
        }
        {
            let err = wconn.close()
            if not is_op_error(err, want_err) {
                t.fatalf("wconn.Close = %v, want OpError{Err: %v}", err, want_err)
            }
        }
        {
            let err = wconn.close()
            if not is_op_error(err, net::err_closed) {
                t.fatalf("wconn.Close = %v, want OpError{Err: net.ErrClosed}", err)
            }
        }
        want_conn_read_bytes(t, rconn, "one" as [byte])
        want_conn_read_err(t, rconn, io::eof)
    })
}

export function test_conn_close_read_write_error(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let (mutable conn, _) = nettest::new_conn_pair()
        conn.set_close_error(errors::new("error"))
        {
            let err = conn.close_read()
            if err != nil {
                t.fatalf("conn.CloseRead = %v, want nil", err)
            }
        }
        {
            let err = conn.close_write()
            if err != nil {
                t.fatalf("conn.CloseRead = %v, want nil", err)
            }
        }
    })
}
