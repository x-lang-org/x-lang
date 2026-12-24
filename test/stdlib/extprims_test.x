import bytes
import filesystem
import io
import netext
import os
import profile
import stacktrace
import strings
import testing
import winffi

function extprims_inc(x: integer) -> integer {
    return x + 1
}

function extprims_capture_inner() -> [string] {
    when stacktrace.capture(0) is {
        Result.ok(value: lines) => { return lines }
        Result.error(problem: e) => { _runtime_fail("stacktrace.capture failed: " + e.message) }
    }
    return []
}

function extprims_capture_outer() -> [string] {
    return extprims_capture_inner()
}

function extprims_addr_inner() -> [integer] {
    when stacktrace.addresses(0, 8) is {
        Result.ok(value: pcs) => { return pcs }
        Result.error(problem: e) => { _runtime_fail("stacktrace.addresses failed: " + e.message) }
    }
    return []
}

function extprims_addr_outer() -> [integer] {
    return extprims_addr_inner()
}

function extprims_profile_inner() {
    profile.reset()
    when profile.record(0) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { _runtime_fail("profile.record failed: " + e.message) }
    }
}

function extprims_profile_outer() {
    extprims_profile_inner()
}

function main() {
    // ---- native memory helpers ----
    let p = _runtime_mem_alloc(32)
    testing.is_true(p != 0)
    testing.equal(_runtime_mem_write(p, bytes.from_string("hello")), 5)
    let rbytes = _runtime_mem_read(p, 5)
    when bytes.to_string(rbytes) is {
        Result.ok(value: s) => { testing.equal(s, "hello") }
        Result.error(problem: e) => { _runtime_fail("mem read string: " + e.message) }
    }
    let cp = _runtime_mem_alloc_cstr("cstring")
    testing.equal(_runtime_mem_read_cstr(cp), "cstring")
    _runtime_mem_free(cp)
    let fc = _runtime_mem_alloc(16)
    testing.equal(_runtime_mem_write_cstr(fc, "abc"), 4)
    testing.equal(_runtime_mem_read_cstr(fc), "abc")
    _runtime_mem_free(fc)
    let wp = _runtime_mem_alloc_wstr("héllo")
    testing.equal(_runtime_mem_read_wstr(wp), "héllo")
    _runtime_mem_free(wp)
    let wbuf = _runtime_mem_alloc(64)
    let wb = _runtime_mem_write_wstr(wbuf, "héllo")
    testing.is_true(wb >= 10)
    testing.equal(_runtime_mem_read_wstr(wbuf), "héllo")
    _runtime_mem_free(wbuf)

    // ---- generic FFI load/lookup/call ----
    if os.is_windows() then {
        when winffi.load("kernel32.dll") is {
            Result.ok(value: h) => {
                when winffi.lookup(h, "GetCurrentProcessId") is {
                    Result.ok(value: addr) => {
                        testing.equal(winffi.call0(addr), os.process_id())
                    }
                    Result.error(problem: e) => { _runtime_fail("winffi.lookup failed: " + e.message) }
                }
                when winffi.lookup(h, "DefinitelyNotARealSymbol_xyz") is {
                    Result.ok(value: _) => { _runtime_fail("expected missing symbol error") }
                    Result.error(problem: _) => {}
                }
                when winffi.close(h) is {
                    Result.ok(value: _) => {}
                    Result.error(problem: e) => { _runtime_fail("winffi.close failed: " + e.message) }
                }
            }
            Result.error(problem: e) => { _runtime_fail("winffi.load failed: " + e.message) }
        }
    } else {
        when winffi.load_current() is {
            Result.ok(value: h) => {
                when winffi.lookup(h, "getpid") is {
                    Result.ok(value: addr) => {
                        testing.equal(winffi.call0(addr), os.process_id())
                    }
                    Result.error(problem: e) => { _runtime_fail("winffi.lookup current failed: " + e.message) }
                }
            }
            Result.error(problem: e) => { _runtime_fail("winffi.load_current failed: " + e.message) }
        }
    }

    // ---- callback trampoline ----
    when winffi.callback(extprims_inc, 1) is {
        Result.ok(value: cb) => {
            testing.equal(winffi.call1(cb, 41), 42)
            testing.equal(winffi.call(cb, [99]), 100)
            when winffi.callback_release(cb) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { _runtime_fail("callback_release failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { _runtime_fail("winffi.callback failed: " + e.message) }
    }

    // ---- stacktrace ----
    let lines = extprims_capture_outer()
    testing.is_true(lines.length() >= 2)
    testing.is_true(lines[0].length() > 0)
    testing.is_true(strings.contains(lines[0], "x_fn_") or strings.contains(lines[0], "main"))
    testing.is_false(strings.contains(lines[0], "RtlUserThreadStart"))
    let pcs = extprims_addr_outer()
    testing.is_true(pcs.length() >= 2)
    testing.is_true(pcs[0] != 0)
    let sym = stacktrace.symbolize(pcs[0])
    testing.is_true(sym.length() > 0)
    when stacktrace.capture_text(0) is {
        Result.ok(value: text) => { testing.is_true(text.length() > 0) }
        Result.error(problem: e) => { _runtime_fail("stacktrace.capture_text failed: " + e.message) }
    }

    // ---- profile ----
    let cpu0 = profile.cpu_ns()
    let mutable spin = 0
    let mutable k = 0
    while k < 10000 {
        spin += k
        k += 1
    }
    let cpu1 = profile.cpu_ns()
    testing.is_true(cpu1 >= cpu0)
    let _ = spin
    testing.is_true(profile.thread_ns() >= 0)
    extprims_profile_outer()
    when profile.take() is {
        Result.ok(value: stacks) => {
            testing.equal(stacks.length(), 1)
            testing.is_true(strings.contains(stacks[0], "x_fn_"))
        }
        Result.error(problem: e) => { _runtime_fail("profile.take failed: " + e.message) }
    }
    profile.reset()
    when profile.record(0) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { _runtime_fail("profile.record 2 failed: " + e.message) }
    }
    when profile.take_raw() is {
        Result.ok(value: raw) => {
            testing.equal(raw.length(), 1)
            testing.is_true(strings.contains(raw[0], "0x"))
        }
        Result.error(problem: e) => { _runtime_fail("profile.take_raw failed: " + e.message) }
    }

    // ---- interface enumeration: 9 fields incl mtu, multicast lines ----
    let (ist, ilines_payload) = _runtime_net_interfaces()
    testing.equal(ist, 0)
    let ilines = ilines_payload as [string]
    testing.is_true(ilines.length() >= 1)
    for line in ilines {
        let parts = strings.split(line, "|")
        testing.equal(parts.length(), 9)
    }
    when netext.interfaces() is {
        Result.ok(value: ifs) => {
            testing.is_true(ifs.length() >= 1)
            let mutable mtu_ok = false
            let mutable mc_count = 0
            for i in ifs {
                if i.mtu > 0 then { mtu_ok = true }
                if i.family == "multicast" then { mc_count = mc_count + 1 }
            }
            testing.is_true(mtu_ok)
            if os.is_windows() then {
                testing.is_true(mc_count >= 1)
            }
        }
        Result.error(problem: e) => { _runtime_fail("netext.interfaces failed: " + e.message) }
    }

    // ---- socket address / dup / io_from_fd / GIL release ----
    let (o0, lfd) = _runtime_socket_open("inet", "stream", 0)
    testing.equal(o0, 0)
    let (b0, _) = _runtime_socket_bind(lfd, "127.0.0.1", 0)
    testing.equal(b0, 0)
    let (g0, hp0) = _runtime_socket_getsockname(lfd)
    testing.equal(g0, 0)
    let (_, lport) = hp0 as (string, integer)
    testing.is_true(lport > 0)
    let (l0, _) = _runtime_socket_listen(lfd, 4)
    testing.equal(l0, 0)
    let mutable accepted_fd = 0
    let worker = _runtime_thread_spawn(function () -> unit {
        let (ast, afd) = _runtime_socket_accept(lfd)
        if ast == 0 then { accepted_fd = afd }
    })
    _runtime_time_sleep_ns(20000000)
    let (co0, cfd) = _runtime_socket_open("inet", "stream", 0)
    testing.equal(co0, 0)
    let (cn0, _) = _runtime_socket_connect(cfd, "127.0.0.1", lport)
    testing.equal(cn0, 0)
    let (jst, _) = _runtime_thread_join(worker)
    testing.equal(jst, 0)
    testing.is_true(accepted_fd != 0)
    let (p0, php) = _runtime_socket_getpeername(accepted_fd)
    testing.equal(p0, 0)
    let (phost, pport) = php as (string, integer)
    testing.equal(phost, "127.0.0.1")
    testing.is_true(pport > 0)
    let (d0, dupfd) = _runtime_socket_dup(accepted_fd)
    testing.equal(d0, 0)
    let (s0, sent) = _runtime_socket_send(cfd, bytes.from_string("ping"))
    testing.equal(s0, 0)
    testing.equal(sent, 4)
    let (r0, rdata) = _runtime_socket_recv(dupfd, 16)
    testing.equal(r0, 0)
    when bytes.to_string(rdata) is {
        Result.ok(value: s) => { testing.equal(s, "ping") }
        Result.error(problem: e) => { _runtime_fail("socket recv str: " + e.message) }
    }
    // wrap accepted socket as an io handle
    let (io0, ioh) = _runtime_io_from_fd(accepted_fd)
    testing.equal(io0, 0)
    when io.write(ioh, bytes.from_string("pong")) is {
        Result.ok(value: n) => { testing.equal(n, 4) }
        Result.error(problem: e) => { _runtime_fail("io.write socket failed: " + e.message) }
    }
    let (rr0, rpong) = _runtime_socket_recv(cfd, 16)
    testing.equal(rr0, 0)
    when bytes.to_string(rpong) is {
        Result.ok(value: s) => { testing.equal(s, "pong") }
        Result.error(problem: e) => { _runtime_fail("socket recv pong str: " + e.message) }
    }
    let (ss0, _) = _runtime_socket_send(cfd, bytes.from_string("back"))
    testing.equal(ss0, 0)
    when io.read(ioh, 16) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: s) => { testing.equal(s, "back") }
                Result.error(problem: e) => { _runtime_fail("io read str: " + e.message) }
            }
        }
        Result.error(problem: e) => { _runtime_fail("io.read socket failed: " + e.message) }
    }
    let (fd0, iofd) = _runtime_io_fd(ioh)
    testing.equal(fd0, 0)
    testing.is_true(iofd != 0)
    when io.close(ioh) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { _runtime_fail("io.close socket failed: " + e.message) }
    }
    let _ = _runtime_socket_close(dupfd)
    let _ = _runtime_socket_close(cfd)
    let _ = _runtime_socket_close(accepted_fd)
    let _ = _runtime_socket_close(lfd)

    // ---- Unix-domain socketpair (emulated with loopback on Windows) ----
    when netext.unix_socketpair("stream") is {
        Result.ok(value: pair) => {
            let a = pair[0]
            let b = pair[1]
            let (s0u, _) = _runtime_socket_send(a, bytes.from_string("uxpair"))
            testing.equal(s0u, 0)
            let (r0u, rdatau) = _runtime_socket_recv(b, 16)
            testing.equal(r0u, 0)
            when bytes.to_string(rdatau) is {
                Result.ok(value: s) => { testing.equal(s, "uxpair") }
                Result.error(problem: e) => { _runtime_fail("uxpair str: " + e.message) }
            }
            let _ = _runtime_socket_close(a)
            let _ = _runtime_socket_close(b)
        }
        Result.error(problem: e) => { _runtime_fail("unix_socketpair failed: " + e.message) }
    }

    // ---- bound AF_UNIX listener (supported on Windows 10+ and POSIX) ----
    when os.temporary_directory() is {
        Result.ok(value: dir) => {
            let upath = dir + "/xext_unix_" + string(os.process_id()) + ".sock"
            let _ = filesystem.remove_file(upath)
            let (us0, lsock) = _runtime_net_unix_socket("stream")
            testing.equal(us0, 0)
            let (ub0, _) = _runtime_net_unix_bind(lsock, upath)
            testing.equal(ub0, 0)
            let (ul0, _) = _runtime_net_unix_listen(lsock, 4)
            testing.equal(ul0, 0)
            let (ucs0, csock) = _runtime_net_unix_socket("stream")
            testing.equal(ucs0, 0)
            let (ucc0, _) = _runtime_net_unix_connect(csock, upath)
            testing.equal(ucc0, 0)
            let (ua0, asock) = _runtime_net_unix_accept(lsock)
            testing.equal(ua0, 0)
            let (usn0, _) = _runtime_socket_send(csock, bytes.from_string("uxtest"))
            testing.equal(usn0, 0)
            let (urn0, urdata) = _runtime_socket_recv(asock, 16)
            testing.equal(urn0, 0)
            when bytes.to_string(urdata) is {
                Result.ok(value: s) => { testing.equal(s, "uxtest") }
                Result.error(problem: e) => { _runtime_fail("unix bound recv str: " + e.message) }
            }
            let _ = _runtime_socket_close(asock)
            let _ = _runtime_socket_close(csock)
            let _ = _runtime_socket_close(lsock)
            let _ = filesystem.remove_file(upath)
        }
        Result.error(problem: e) => { _runtime_fail("temporary_directory failed: " + e.message) }
    }

    _runtime_mem_free(p)
}
