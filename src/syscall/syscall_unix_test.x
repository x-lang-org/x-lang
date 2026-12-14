// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/syscall/syscall_unix_test.go
module syscall_test

import flag
import fmt
import internal.testenv
import io
import net
import os
import os.exec
import path.filepath
import runtime
import strconv
import syscall
import testing
import time
import unsafe as _

// Tests that below functions, structures and constants are consistent
// on all Unix-like systems.
function _() {
    syscall::setpriority
    syscall::getpriority
    syscall::Flock_t { type: 0 as int16, whence: 0 as int16, start: 0 as int64, len: 0 as int64, pid: 0 as int32 }
}

//go:linkname test_fcntl_flock syscall.TestFcntlFlock
// test_fcntl_flock tests whether the file locking structure matches
// the calling convention of each kernel.
// On some Linux systems, glibc uses another set of values for the
// commands and translates them to the correct value that the kernel
// expects just before the actual fcntl syscall. As Go uses raw
// syscalls directly, it must use the real value, not the glibc value.
// Thus this test also verifies that the Flock_t structure can be
// roundtripped with F_SETLK and F_GETLK.
export function test_fcntl_flock(mutable t: &testing::T) {
    if runtime::GOOS == "ios" {
        t.skip("skipping; no child processes allowed on iOS")
    }
    let mutable flock = syscall::Flock_t { type: syscall::F_WRLCK, start: 31415, len: 271828, whence: 1 }
    if os::getenv("GO_WANT_HELPER_PROCESS") == "" {
        let temp_dir = t.temp_dir()
        let name = filepath::join(temp_dir, "TestFcntlFlock")
        let (fd, mutable err) = syscall::open(name, syscall::O_CREAT | syscall::O_RDWR | syscall::O_CLOEXEC, 0)
        if err != nil {
            t.fatalf("Open failed: %v", err)
        }
        let mutable f = os::new_file(fd as uintptr, name)
        defer f.close()
        {
            let err = syscall::ftruncate(f.fd() as integer, 1 << 20)
            if err != nil {
                t.fatalf("Ftruncate(1<<20) failed: %v", err)
            }
        }
        {
            let err = syscall::fcntl_flock(f.fd(), syscall::F_SETLK, &flock)
            if err != nil {
                t.fatalf("FcntlFlock(F_SETLK) failed: %v", err)
            }
        }
        let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestFcntlFlock$")
        cmd.env = os::environ().appending("GO_WANT_HELPER_PROCESS=1")
        cmd.extra_files = [f]
        let mutable out: [byte] = nil
        (out, err) = cmd.combined_output()
        if out.length() > 0 or err != nil {
            t.fatalf("child process: %q, %v", out, err)
        }
    } else {
        let mutable got = flock
        got.start -= 1
        got.len += 1
        {
            let err = syscall::fcntl_flock(3, syscall::F_GETLK, &got)
            if err != nil {
                t.fatalf("FcntlFlock(F_GETLK) failed: %v", err)
            }
        }
        flock.pid = syscall::getppid() as int32
        flock.whence = 0
        if got.type == flock.type and got.start == flock.start and got.len == flock.len and got.pid == flock.pid and got.whence == flock.whence {
            os::exit(0)
        }
        t.fatalf("FcntlFlock got %v, want %v", got, flock)
    }
}

//go:linkname test_pass_fd syscall.TestPassFD
// test_pass_fd tests passing a file descriptor over a Unix socket.
// This test involved both a parent and child process. The parent
// process is invoked as a normal test, with "go test", which then
// runs the child process by running the current test binary with args
// "-test.run=^TestPassFD$" and an environment variable used to signal
// that the test should become the child process instead.
export function test_pass_fd(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        pass_fd_child()
        return
    }
    if runtime::GOOS == "aix" {
        let (out, mutable err) = exec::command("oslevel", "-s").output()
        if err != nil {
            t.skipf("skipping on AIX because oslevel -s failed: %v", err)
        }
        if out.length() < "7200-XX-ZZ-YYMM".length() {
            t.skip("skipping on AIX because oslevel -s hasn't the right length")
        }
        let aix_ver = out[..<4] as string
        let mutable tl: integer = 0
        (tl, err) = strconv::atoi(out[5..<7] as string)
        if err != nil {
            t.skipf("skipping on AIX because oslevel -s output cannot be parsed: %v", err)
        }
        if aix_ver < "7200" or (aix_ver == "7200" and tl < 2) {
            t.skip("skipped on AIX versions previous to 7.2 TL 2")
        }
    }
    let temp_dir = t.temp_dir()
    let (fds, mutable err) = syscall::socketpair(syscall::AF_LOCAL, syscall::SOCK_STREAM, 0)
    if err != nil {
        t.fatalf("Socketpair: %v", err)
    }
    let mutable write_file = os::new_file(fds[0] as uintptr, "child-writes")
    let mutable read_file = os::new_file(fds[1] as uintptr, "parent-reads")
    defer write_file.close()
    defer read_file.close()
    let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestPassFD$", "--", temp_dir)
    cmd.env = os::environ().appending("GO_WANT_HELPER_PROCESS=1")
    cmd.extra_files = [write_file]
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if out.length() > 0 or err != nil {
        t.fatalf("child process: %q, %v", out, err)
    }
    let mutable c: net::Conn = nil
    (c, err) = net::file_conn(read_file)
    if err != nil {
        t.fatalf("FileConn: %v", err)
    }
    defer c.close()
    let (mutable uc, ok) = try_as<&net::UnixConn>(c)
    if not ok {
        t.fatalf("unexpected FileConn type; expected UnixConn, got %T", c)
    }
    let buf = ([byte])::with_length(32)
    let oob = ([byte])::with_length(32)
    let mutable close_unix = time::after_func(5 * time::SECOND, function() {
        t.logf("timeout reading from unix socket")
        uc.close()
    })
    let mutable oobn: integer = 0
    (_, oobn, _, _, err) = uc.read_msg_unix(buf, oob)
    if err != nil {
        t.fatalf("ReadMsgUnix: %v", err)
    }
    close_unix.stop()
    let mutable scms: [syscall::SocketControlMessage] = nil
    (scms, err) = syscall::parse_socket_control_message(oob[..<oobn])
    if err != nil {
        t.fatalf("ParseSocketControlMessage: %v", err)
    }
    if scms.length() != 1 {
        t.fatalf("expected 1 SocketControlMessage; got scms = %#v", scms)
    }
    let mutable scm = scms[0]
    let mutable got_fds: [integer] = nil
    (got_fds, err) = syscall::parse_unix_rights(&scm)
    if err != nil {
        t.fatalf("syscall.ParseUnixRights: %v", err)
    }
    if got_fds.length() != 1 {
        t.fatalf("wanted 1 fd; got %#v", got_fds)
    }
    let mutable f = os::new_file(got_fds[0] as uintptr, "fd-from-child")
    defer f.close()
    let mutable got: [byte] = nil
    (got, err) = io::read_all(f)
    let want = "Hello from child process!\n"
    if got as string != want {
        t.errorf("child process ReadAll: %q, %v; want %q", got, err, want)
    }
}

//go:linkname pass_fd_child syscall.passFDChild
// pass_fd_child is the child process used by TestPassFD.
function pass_fd_child() {
    defer os::exit(0)
    let mutable uc: &net::UnixConn = nil
    {
        let mutable fd = 3 as uintptr
        while fd <= 10 {
            let f = os::new_file(fd, "unix-conn")
            let mutable ok: boolean = false
            let (netc, _) = net::file_conn(f)
            (uc, ok) = try_as<&net::UnixConn>(netc)
            if ok {
                break
            }
            fd += 1
        }
    }
    if uc == nil {
        fmt::println("failed to find unix fd")
        return
    }
    flag::parse()
    let temp_dir = flag::arg(0)
    let (mutable f, mutable err) = os::create_temp(temp_dir, "")
    if err != nil {
        fmt::printf("TempFile: %v", err)
        return
    }
    defer f.close()
    f.write("Hello from child process!\n" as [byte])
    f.seek(0, io::SEEK_START)
    let rights = syscall::unix_rights(f.fd() as integer)
    let dummy_byte = "x" as [byte]
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    (n, oobn, err) = uc.write_msg_unix(dummy_byte, rights, nil)
    if err != nil {
        fmt::printf("WriteMsgUnix: %v", err)
        return
    }
    if n != 1 or oobn != rights.length() {
        fmt::printf("WriteMsgUnix = %d, %d; want 1, %d", n, oobn, rights.length())
        return
    }
}

//go:linkname test_unix_rights_roundtrip syscall.TestUnixRightsRoundtrip
// test_unix_rights_roundtrip tests that UnixRights, ParseSocketControlMessage,
// and ParseUnixRights are able to successfully round-trip lists of file descriptors.
export function test_unix_rights_roundtrip(mutable t: &testing::T) {
    let test_cases = ([[[integer]]; 5]) { [[42]], [[1, 2]], [[3, 4, 5]], [[]], [[1, 2], [3, 4, 5], [], [7]] }
    for test_case in test_cases {
        let mutable b: [byte] = []
        let mutable n: integer = 0
        for fds in test_case {
            n = b.length() + syscall::cmsg_len(4 * fds.length())
            b = b.extend(syscall::unix_rights(fds...))
        }
        b = b[..<n]
        let (scms, err) = syscall::parse_socket_control_message(b)
        if err != nil {
            t.fatalf("ParseSocketControlMessage: %v", err)
        }
        if scms.length() != test_case.length() {
            t.fatalf("expected %v SocketControlMessage; got scms = %#v", test_case.length(), scms)
        }
        for (i, scm) in scms {
            let (got_fds, err) = syscall::parse_unix_rights(&scm)
            if err != nil {
                t.fatalf("ParseUnixRights: %v", err)
            }
            let want_fds = test_case[i]
            if got_fds.length() != want_fds.length() {
                t.fatalf("expected %v fds, got %#v", want_fds.length(), got_fds)
            }
            for (j, fd) in got_fds {
                if fd != want_fds[j] {
                    t.fatalf("expected fd %v, got %v", want_fds[j], fd)
                }
            }
        }
    }
}

//go:linkname test_seek_failure syscall.TestSeekFailure
export function test_seek_failure(mutable t: &testing::T) {
    let (_, err) = syscall::seek(-1, 0, io::SEEK_START)
    if err == nil {
        t.fatalf("Seek(-1, 0, 0) did not fail")
    }
    let str = err.error()
    t.logf("Seek: %v", str)
    if str == "" {
        t.fatalf("Seek(-1, 0, 0) return error with empty message")
    }
}

//go:linkname test_setsockopt_string syscall.TestSetsockoptString
export function test_setsockopt_string(mutable t: &testing::T) {
    let err = syscall::setsockopt_string(-1, 0, 0, "")
    if err == nil {
        t.fatalf("SetsockoptString: did not fail")
    }
}

//go:linkname test_enfile_temporary syscall.TestENFILETemporary
export function test_enfile_temporary(mutable t: &testing::T) {
    if not syscall::ENFILE.temporary() {
        t.error("ENFILE is not treated as a temporary error")
    }
}
