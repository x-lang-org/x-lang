// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/net_windows_test.go
module net

import bufio
import bytes
import fmt
import internal.testenv
import io
import os
import os.exec
import regexp
import slices
import strings
import syscall
import testing
import time

function to_errno(err: Error) -> (syscall::Errno, boolean) {
    let (operr, mutable ok) = try_as<&OpError>(err)
    if not ok {
        return (0, false)
    }
    let mutable syserr: &os::SyscallError = nil
    (syserr, ok) = try_as<&os::SyscallError>(operr.err)
    if not ok {
        return (0, false)
    }
    let mutable errno: syscall::Errno = 0
    (errno, ok) = try_as<syscall::Errno>(syserr.err)
    if not ok {
        return (0, false)
    }
    return (errno, true)
}

// test_accept_ignore_some_errors tests that windows TCPListener.AcceptTCP
// handles broken connections. It verifies that broken connections do
// not affect future connections.
export function test_accept_ignore_some_errors(mutable t: &testing::T) {
    let recv = function(ln: Listener, ignore_some_read_errors: boolean) -> (string, Error) {
        let (c, mutable err) = ln.accept()
        if err != nil {
            let (errno, ok) = to_errno(err)
            if not ok {
                return ("", err)
            }
            return ("", fmt::errorf("%v (windows errno=%d)", err, errno))
        }
        defer c.close()
        let b = ([byte])::with_length(100)
        let mutable n: integer = 0
        (n, err) = c.read(b)
        if err == nil or err == io::eof {
            return (b[..<n] as string, nil)
        }
        let (errno, ok) = to_errno(err)
        if ok and ignore_some_read_errors and (errno == syscall::ERROR_NETNAME_DELETED or errno == syscall::WSAECONNRESET) {
            return ("", nil)
        }
        return ("", err)
    }
    let send = function(addr: string, data: string) -> Error {
        let (c, mutable err) = dial("tcp", addr)
        if err != nil {
            return err
        }
        defer c.close()
        let b = data as [byte]
        let mutable n: integer = 0
        (n, err) = c.write(b)
        if err != nil {
            return err
        }
        if n != b.length() {
            return fmt::errorf("Only %d chars of string \"%s\" sent", n, data)
        }
        return nil
    }
    {
        let envaddr = os::getenv("GOTEST_DIAL_ADDR")
        if envaddr != "" {
            let (c, err) = dial("tcp", envaddr)
            if err != nil {
                t.common.fatal(err)
            }
            fmt::printf("sleeping\n")
            time::sleep(time::MINUTE)
            c.close()
        }
    }
    let (ln, mutable err) = listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    defer ln.close()
    let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestAcceptIgnoreSomeErrors$")
    cmd.env = os::environ().appending("GOTEST_DIAL_ADDR=" + ln.addr().string())
    let mutable stdout: io::ReadCloser = nil
    (stdout, err) = cmd.stdout_pipe()
    if err != nil {
        t.common.fatalf("cmd.StdoutPipe failed: %v", err)
    }
    err = cmd.start()
    if err != nil {
        t.common.fatalf("cmd.Start failed: %v\n", err)
    }
    let mutable out_reader = bufio::new_reader(stdout)
    loop {
        let (s, err) = out_reader.read_string('\n')
        if err != nil {
            t.common.fatalf("reading stdout failed: %v", err)
        }
        if s == "sleeping\n" {
            break
        }
    }
    defer cmd.wait()
    const ALITTLE = 100 * time::MILLISECOND
    time::sleep(ALITTLE)
    cmd.process.kill()
    time::sleep(ALITTLE)
    let result = Channel<Error>::new()
    concurrently { function() {
        time::sleep(ALITTLE)
        let err = send(ln.addr().string(), "abc")
        if err != nil {
            result.send(err)
        }
        result.send(nil)
    }() }
    defer function() {
        let err = result.receive()
        if err != nil {
            t.common.fatalf("send failed: %v", err)
        }
    }()
    let mutable s: string = ""
    (s, err) = recv(ln, true)
    if err != nil {
        t.common.fatalf("recv failed: %v", err)
    }
    when s is {
        "" => {
        }
        "abc" => {
            return
        }
        _ => {
            t.common.fatalf("\"%s\" received from recv, but \"\" or \"abc\" expected", s)
        }
    }
    (s, err) = recv(ln, false)
    if err != nil {
        t.common.fatalf("recv failed: %v", err)
    }
    if s != "abc" {
        t.common.fatalf("\"%s\" received from recv, but \"abc\" expected", s)
    }
}

function run_cmd(args: [string]...) -> ([byte], Error) {
    let remove_utf8_bom = function(b: [byte]) -> [byte] {
        if b.length() >= 3 and b[0] == 0xEF and b[1] == 0xBB and b[2] == 0xBF {
            return b[3..]
        }
        return b
    }
    let (mutable f, mutable err) = os::create_temp("", "netcmd")
    if err != nil {
        return (nil, err)
    }
    f.close()
    defer os::remove(f.name())
    let cmd = fmt::sprintf("%s | Out-File \"%s\" -encoding UTF8", strings::join(args, " "), f.name())
    let mutable out: [byte] = nil
    (out, err) = exec::command("powershell", "-Command", cmd).combined_output()
    if err != nil {
        if out.length() != 0 {
            return (nil, fmt::errorf("%s failed: %v: %q", args[0], err, remove_utf8_bom(out) as string))
        }
        let mutable err2: Error = nil
        (out, err2) = os::read_file(f.name())
        if err2 != nil {
            return (nil, err2)
        }
        if out.length() != 0 {
            return (nil, fmt::errorf("%s failed: %v: %q", args[0], err, remove_utf8_bom(out) as string))
        }
        return (nil, fmt::errorf("%s failed: %v", args[0], err))
    }
    (out, err) = os::read_file(f.name())
    if err != nil {
        return (nil, err)
    }
    return (remove_utf8_bom(out), nil)
}

function check_netsh(mutable t: &testing::T) {
    if testenv::builder() == "windows-arm64-10" {
        testenv::skip_flaky(t, 52082)
    }
    let (out, err) = run_cmd("netsh", "help")
    if err != nil {
        t.common.fatal(err)
    }
    if bytes::contains(out, "The following helper DLL cannot be loaded" as [byte]) {
        t.common.skipf("powershell failure:\n%s", err)
    }
    if not bytes::contains(out, "The following commands are available:" as [byte]) {
        t.common.skipf("powershell does not speak English:\n%s", out)
    }
}

function netsh_interface_ip_show_interface(ipver: string, mutable ifaces: {string: boolean}) -> Error {
    let (out, err) = run_cmd("netsh", "interface", ipver, "show", "interface", "level=verbose")
    if err != nil {
        return err
    }
    let mutable name: string = ""
    for line in bytes::split_seq(out, ['\r', '\n']) {
        if bytes::has_prefix(line, "Interface " as [byte]) and bytes::has_suffix(line, " Parameters" as [byte]) {
            let mutable f = line["Interface ".length()..]
            f = f[..<f.length() - " Parameters".length()]
            name = f as string
            continue
        }
        let mutable isup: boolean = false
        when line as string is {
            "State                              : connected" => {
                isup = true
            }
            "State                              : disconnected" => {
                isup = false
            }
            _ => {
                continue
            }
        }
        if name != "" {
            {
                let (v, ok) = ifaces[name]
                if ok and v != isup {
                    return fmt::errorf("%s:%s isup=%v: ipv4 and ipv6 report different interface state", ipver, name, isup)
                }
            }
            ifaces[name] = isup
            name = ""
        }
    }
    return nil
}

export function test_interfaces_with_netsh(mutable t: &testing::T) {
    check_netsh(t)
    let to_string = function(name: string, isup: boolean) -> string {
        if isup {
            return name + ":up"
        }
        return name + ":down"
    }
    let (ift, mutable err) = interfaces()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable have = ([string])::with_length(0)
    for ifi in ift {
        have = have.appending(to_string(ifi.name, ifi.flags & FLAG_UP != 0))
    }
    slices::sort(have)
    let ifaces = ({string: boolean})::new()
    err = netsh_interface_ip_show_interface("ipv6", ifaces)
    if err != nil {
        t.common.fatal(err)
    }
    err = netsh_interface_ip_show_interface("ipv4", ifaces)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable want = ([string])::with_length(0)
    for (name, isup) in ifaces {
        want = want.appending(to_string(name, isup))
    }
    slices::sort(want)
    if not slices::equal(want, have) {
        t.common.fatalf("unexpected interface list %q, want %q", have, want)
    }
}

function netsh_interface_i_pv4_show_address(name: string, netsh_output: [byte]) -> [string] {
    let mutable addrs = ([string])::with_length(0)
    let mutable addr: string = ""
    let mutable subnetprefix: string = ""
    let mutable processing_our_interface: boolean = false
    for line in bytes::split_seq(netsh_output, ['\r', '\n']) {
        if not processing_our_interface {
            if not bytes::has_prefix(line, "Configuration for interface" as [byte]) {
                continue
            }
            if not bytes::contains(line, ("\"" + name + "\"") as [byte]) {
                continue
            }
            processing_our_interface = true
            continue
        }
        if line.length() == 0 {
            break
        }
        if bytes::contains(line, "Subnet Prefix:" as [byte]) {
            let mutable f = bytes::split(line, [':'])
            if f.length() == 2 {
                f = bytes::split(f[1], ['('])
                if f.length() == 2 {
                    f = bytes::split(f[0], ['/'])
                    if f.length() == 2 {
                        subnetprefix = bytes::trim_space(f[1]) as string
                        if addr != "" and subnetprefix != "" {
                            addrs = addrs.appending(addr + "/" + subnetprefix)
                        }
                    }
                }
            }
        }
        addr = ""
        if bytes::contains(line, "IP Address:" as [byte]) {
            let f = bytes::split(line, [':'])
            if f.length() == 2 {
                addr = bytes::trim_space(f[1]) as string
            }
        }
    }
    return addrs
}

function netsh_interface_i_pv6_show_address(name: string, netsh_output: [byte]) -> [string] {
    let mutable addr: string = ""
    let mutable addrs = ([string])::with_length(0)
    for line in bytes::split_seq(netsh_output, ['\r', '\n']) {
        if addr != "" {
            if line.length() == 0 {
                addr = ""
                continue
            }
            if line as string != "Interface Luid     : " + name {
                continue
            }
            addrs = addrs.appending(addr)
            addr = ""
            continue
        }
        if not bytes::has_prefix(line, "Address" as [byte]) {
            continue
        }
        if not bytes::has_suffix(line, "Parameters" as [byte]) {
            continue
        }
        let mutable f = bytes::split(line, [' '])
        if f.length() != 3 {
            continue
        }
        f = bytes::split(f[1], ['%'])
        let mutable ipv4_tail = regexp::must_compile(":\\d+\\.\\d+\\.\\d+\\.\\d+$")
        if ipv4_tail.match(f[0]) {
            f[0] = parse_ip(f[0] as string).string() as [byte]
        }
        addr = bytes::to_lower(bytes::trim_space(f[0])) as string
    }
    return addrs
}

export function test_interface_addrs_with_netsh(mutable t: &testing::T) {
    check_netsh(t)
    let (out_ipv4, mutable err) = run_cmd("netsh", "interface", "ipv4", "show", "address")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable out_ipv6: [byte] = nil
    (out_ipv6, err) = run_cmd("netsh", "interface", "ipv6", "show", "address", "level=verbose")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable ift: [Interface] = nil
    (ift, err) = interfaces()
    if err != nil {
        t.common.fatal(err)
    }
    for ifi in ift {
        if ifi.flags & FLAG_UP == 0 {
            continue
        }
        let mutable have = ([string])::with_length(0)
        let (addrs, err) = ifi.addrs()
        if err != nil {
            t.common.fatal(err)
        }
        for addr in addrs {
            when addr is {
                &IPNet as addr => {
                    if addr.ip.to4() != nil {
                        have = have.appending(addr.string())
                    }
                    if addr.ip.to16() != nil and addr.ip.to4() == nil {
                        have = have.appending(addr.ip.string())
                    }
                }
                &IPAddr as addr => {
                    if addr.ip.to4() != nil {
                        have = have.appending(addr.string())
                    }
                    if addr.ip.to16() != nil and addr.ip.to4() == nil {
                        have = have.appending(addr.ip.string())
                    }
                }
            }
        }
        slices::sort(have)
        let mutable want = netsh_interface_i_pv4_show_address(ifi.name, out_ipv4)
        let want_i_pv6 = netsh_interface_i_pv6_show_address(ifi.name, out_ipv6)
        want = want.extend(want_i_pv6)
        slices::sort(want)
        if not slices::equal(want, have) {
            t.common.errorf("%s: unexpected addresses list %q, want %q", ifi.name, have, want)
        }
    }
}

// check that getmac exists as a powershell command, and that it
// speaks English.
function check_getmac(mutable t: &testing::T) {
    let (out, err) = run_cmd("getmac", "/?")
    if err != nil {
        if strings::contains(err.error(), "term 'getmac' is not recognized as the name of a cmdlet") {
            t.common.skipf("getmac not available")
        }
        t.common.fatal(err)
    }
    if not bytes::contains(out, "network adapters on a system" as [byte]) {
        t.common.skipf("skipping test on non-English system")
    }
}

export function test_interface_hardware_addr_with_getmac(mutable t: &testing::T) {
    check_getmac(t)
    let (ift, mutable err) = interfaces()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable have = ({string: string})::new()
    for ifi in ift {
        if ifi.flags & FLAG_LOOPBACK != 0 {
            continue
        }
        have[ifi.name] = ifi.hardware_addr.string()
    }
    let mutable out: [byte] = nil
    (out, err) = run_cmd("getmac", "/fo", "list", "/v")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable want = ({string: string})::new()
    let mutable group = ({string: string})::new()
    let get_value = function(name: string) -> string {
        let (value, found) = group[name]
        if not found {
            t.common.fatalf("%q has no %q line in it", group, name)
        }
        if value == "" {
            t.common.fatalf("%q has empty %q value", group, name)
        }
        return value
    }
    let process_group = function() {
        if group.length() == 0 {
            return
        }
        let tname = strings::to_lower(get_value("Transport Name"))
        if tname == "n/a" {
            return
        }
        let mutable addr = strings::to_lower(get_value("Physical Address"))
        if addr == "disabled" or addr == "n/a" {
            return
        }
        addr = strings::replace_all(addr, "-", ":")
        let cname = get_value("Connection Name")
        want[cname] = addr
        group = ({string: string})::new()
    }
    for line in bytes::split_seq(out, ['\r', '\n']) {
        if line.length() == 0 {
            process_group()
            continue
        }
        let i = bytes::index_byte(line, ':')
        if i == -1 {
            t.common.fatalf("line %q has no : in it", line)
        }
        group[line[..<i] as string] = bytes::trim_space(line[i + 1..]) as string
    }
    process_group()
    let mutable dups = ({string: [string]})::new()
    for (name, addr) in want {
        {
            let (_, ok) = dups[addr]
            if not ok {
                dups[addr] = ([string])::with_length(0)
            }
        }
        dups[addr] = dups[addr].appending(name)
    }
    label 'next_want:
    for (name, want_addr) in want {
        {
            let (have_addr, ok) = have[name]
            if ok {
                if have_addr != want_addr {
                    t.common.errorf("unexpected MAC address for %q - %v, want %v", name, have_addr, want_addr)
                }
                continue
            }
        }
        {
            let (dup_names, ok) = dups[want_addr]
            if ok and dup_names.length() > 1 {
                for dup_name in dup_names {
                    {
                        let (have_addr, ok) = have[dup_name]
                        if ok and have_addr == want_addr {
                            continue 'next_want
                        }
                    }
                }
            }
        }
        t.common.errorf("getmac lists %q, but it could not be found among Go interfaces %v", name, have)
    }
}
