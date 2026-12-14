// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_windows_test.go
module syscall_test

import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import strings
import syscall
import testing
import unsafe as _

//go:linkname test_open syscall.TestOpen
export function test_open(mutable t: &testing::T) {
    t.parallel()
    let dir = t.temp_dir()
    let file = filepath::join(dir, "a")
    let (mutable f, err) = os::create(file)
    if err != nil {
        t.fatal(err)
    }
    f.close()
    let tests: [struct { path: string, flag: integer, err: Error }] = [
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDONLY, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_CREAT, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDONLY | syscall::O_CREAT, err: nil },
        struct { path: string, flag: integer, err: Error } { path: file, flag: syscall::O_APPEND | syscall::O_WRONLY | os::O_CREATE, err: nil },
        struct { path: string, flag: integer, err: Error } { path: file, flag: syscall::O_APPEND | syscall::O_WRONLY | os::O_CREATE | os::O_TRUNC, err: nil },
        struct { path: string, flag: integer, err: Error } { path: file, flag: syscall::O_WRONLY | syscall::O_RDWR, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_WRONLY | syscall::O_RDWR, err: nil },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDONLY | syscall::O_TRUNC, err: syscall::ERROR_ACCESS_DENIED },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_WRONLY, err: syscall::EISDIR },
        struct { path: string, flag: integer, err: Error } { path: dir, flag: syscall::O_RDWR, err: syscall::EISDIR }
    ]
    for (i, tt) in tests {
        let (h, err) = syscall::open(tt.path, tt.flag, 0o660)
        if err == nil {
            syscall::close_handle(h)
        }
        if err != tt.err {
            t.errorf("%d: Open got %q, want %q", i, err, tt.err)
        }
    }
}

//go:linkname test_computer_name syscall.TestComputerName
export function test_computer_name(mutable t: &testing::T) {
    let (name, err) = syscall::computer_name()
    if err != nil {
        t.fatalf("ComputerName failed: %v", err)
    }
    if name.length() == 0 {
        t.error("ComputerName returned empty string")
    }
}

//go:linkname test_win32finddata syscall.TestWin32finddata
export function test_win32finddata(mutable t: &testing::T) {
    let dir = t.temp_dir()
    let path = filepath::join(dir, "long_name.and_extension")
    let (mutable f, mutable err) = os::create(path)
    if err != nil {
        t.fatalf("failed to create %v: %v", path, err)
    }
    f.close()
    struct X {
        fd: syscall::Win32finddata,
        got: byte,
        pad: [byte; 10],
    }
    let want: byte = 2
    let mutable x = X { got: want }
    let (pathp, _) = syscall::utf16_ptr_from_string(path)
    let mutable h: syscall::Handle = 0
    (h, err) = syscall::find_first_file(pathp, &x.fd)
    if err != nil {
        t.fatalf("FindFirstFile failed: %v", err)
    }
    err = syscall::find_close(h)
    if err != nil {
        t.fatalf("FindClose failed: %v", err)
    }
    if x.got != want {
        t.fatalf("memory corruption: want=%d got=%d", want, x.got)
    }
}

function abort(funcname: string, err: Error) {
    panic(funcname + " failed: " + err.error())
}

//go:linkname example_load_library syscall.ExampleLoadLibrary
export function example_load_library() {
    let (h, mutable err) = syscall::load_library("kernel32.dll")
    if err != nil {
        abort("LoadLibrary", err)
    }
    defer syscall::free_library(h)
    let mutable proc: uintptr = 0
    (proc, err) = syscall::get_proc_address(h, "GetVersion")
    if err != nil {
        abort("GetProcAddress", err)
    }
    let (r, _, _) = syscall::syscall(proc as uintptr, 0, 0, 0, 0)
    let major = r as byte
    let minor = (r >> 8) as uint8
    let build = (r >> 16) as uint16
    print("windows version ", major, ".", minor, " (Build ", build, ")\n")
}

//go:linkname test_token_all_access syscall.TestTOKEN_ALL_ACCESS
export function test_token_all_access(mutable t: &testing::T) {
    if syscall::TOKEN_ALL_ACCESS != 0xF01FF {
        t.errorf("TOKEN_ALL_ACCESS = %x, want 0xF01FF", syscall::TOKEN_ALL_ACCESS)
    }
}

//go:linkname test_stdio_are_inheritable syscall.TestStdioAreInheritable
export function test_stdio_are_inheritable(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_exec_path(t, "gcc")
    let tmpdir = t.temp_dir()
    // build go dll
    const DLLTEXT = "\npackage main\n\nimport \"C\"\nimport (\n\t\"fmt\"\n)\n\n//export HelloWorld\nfunc HelloWorld() {\n\tfmt.Println(\"Hello World\")\n}\n\nfunc main() {}\n"
    let dllsrc = filepath::join(tmpdir, "helloworld.go")
    let mutable err = os::write_file(dllsrc, DLLTEXT as [byte], 0o644)
    if err != nil {
        t.fatal(err)
    }
    let dll = filepath::join(tmpdir, "helloworld.dll")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", dll, "-buildmode", "c-shared", dllsrc)
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("failed to build go library: %s\n%s", err, out)
    }
    // build c exe
    const EXETEXT = "\n#include <stdlib.h>\n#include <windows.h>\nint main(int argc, char *argv[])\n{\n\tsystem(\"hostname\");\n\t((void(*)(void))GetProcAddress(LoadLibraryA(%q), \"HelloWorld\"))();\n\tsystem(\"hostname\");\n\treturn 0;\n}\n"
    let exe = filepath::join(tmpdir, "helloworld.exe")
    cmd = exec::command("gcc", "-o", exe, "-xc", "-")
    cmd.stdin = strings::new_reader(fmt::sprintf(EXETEXT, dll))
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("failed to build c executable: %s\n%s", err, out)
    }
    (out, err) = exec::command(exe).output()
    if err != nil {
        t.fatalf("c program execution failed: %v: %v", err, out as string)
    }
    let mutable hostname: string = ""
    (hostname, err) = os::hostname()
    if err != nil {
        t.fatal(err)
    }
    let mutable have = strings::replace_all(out as string, "\n", "")
    have = strings::replace_all(have, "\r", "")
    let want = fmt::sprintf("%sHello World%s", hostname, hostname)
    if have != want {
        t.fatalf("c program output is wrong: got %q, want %q", have, want)
    }
}

//go:linkname test_getwd_does_not_panic_when_path_is_long syscall.TestGetwd_DoesNotPanicWhenPathIsLong
export function test_getwd_does_not_panic_when_path_is_long(mutable t: &testing::T) {
    let tmp = t.temp_dir()
    t.chdir(tmp)
    let a200 = strings::repeat("a", 200)
    let dirname = filepath::join(tmp, a200, a200)
    let mutable err = os::mkdir_all(dirname, 0o700)
    if err != nil {
        t.skipf("MkdirAll failed: %v", err)
    }
    err = os::chdir(dirname)
    if err != nil {
        t.skipf("Chdir failed: %v", err)
    }
    syscall::getwd()
}

//go:linkname test_get_startup_info syscall.TestGetStartupInfo
export function test_get_startup_info(mutable t: &testing::T) {
    let mutable si = syscall::StartupInfo {}
    let err = syscall::get_startup_info(&si)
    if err != nil {
        t.fatalf("GetStartupInfo: got error %v, want nil", err)
    }
}

//go:linkname test_syscall_allocations syscall.TestSyscallAllocations
export function test_syscall_allocations(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    let (h, mutable err) = syscall::load_library("kernel32.dll")
    if err != nil {
        t.fatal(err)
    }
    defer syscall::free_library(h)
    let mutable proc: uintptr = 0
    (proc, err) = syscall::get_proc_address(h, "GetVersion")
    if err != nil {
        t.fatal(err)
    }
    let test_allocs = function(mutable t: &testing::T, name: string, fn: () -> Error) {
        t.run(name, function(mutable t: &testing::T) {
            let n = testing::allocs_per_run(10, function() {
                {
                    let err = fn()
                    if err != nil {
                        t.fatalf("%s: %v", name, err)
                    }
                }
            }) as integer
            if n > 0 {
                t.errorf("allocs = %d, want 0", n)
            }
        })
    }
    test_allocs(t, "SyscallN", function() -> Error {
        let (r0, _, e1) = syscall::syscall_n(proc, 0, 0, 0)
        if r0 == 0 {
            return e1 as syscall::Errno
        }
        return nil
    })
    test_allocs(t, "Syscall", function() -> Error {
        let (r0, _, e1) = syscall::syscall(proc, 3, 0, 0, 0)
        if r0 == 0 {
            return e1 as syscall::Errno
        }
        return nil
    })
}

//go:linkname fuzz_utf16_from_string syscall.FuzzUTF16FromString
export function fuzz_utf16_from_string(mutable f: &testing::F) {
    f.add("hi")
    f.add("â")
    f.add("ねこ")
    f.add("😃")
    f.add("\x90")
    f.add("\xe3\x81")
    f.add("\xe3\xc1\x81")
    f.fuzz(function(mutable t: &testing::T, tst: string) {
        let (res, err) = syscall::utf16_from_string(tst)
        if err != nil {
            if strings::contains(tst, "\x00") {
                t.skipf("input %q contains a NUL byte", tst)
            }
            t.fatalf("UTF16FromString(%q): %v", tst, err)
        }
        t.logf("UTF16FromString(%q) = %04x", tst, res)
        if res.length() < 1 or res[res.length() - 1] != 0 {
            t.fatalf("missing NUL terminator")
        }
        if res.length() > tst.length() + 1 {
            t.fatalf("len(%04x) > len(%q)+1", res, tst)
        }
    })
}

//go:linkname benchmark_errno_string syscall.BenchmarkErrnoString
export function benchmark_errno_string(mutable b: &testing::B) {
    b.report_allocs()
    while b.loop() {
        _ = (2 as syscall::Errno).error()
    }
}
