// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/dll_windows.go
module syscall

import internal.syscall.windows.sysdll
import sync
import sync.atomic
import unsafe

//go:linkname load_library_ex_w syscall.__LoadLibraryExW
let mutable load_library_ex_w: unsafe::Pointer

//go:linkname get_proc_address_inner_2 syscall.__GetProcAddress
let mutable get_proc_address_inner_2: unsafe::Pointer

// DLLError describes reasons for DLL load failures.
export struct DLLError {
    export err: Error,
    export obj_name: string,
    export msg: string,
}

export function (e: &DLLError).error() -> string {
    return e.msg
}

export function (e: &DLLError).unwrap() -> Error {
    return e.err
}

//go:linkname syscall syscall.Syscall
// Deprecated: Use `syscall_n` instead.
//go:nosplit
//go:uintptrkeepalive
export function syscall(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    return syscalln(trap, nargs, a1, a2, a3)
}

//go:linkname syscall6 syscall.Syscall6
// Deprecated: Use `syscall_n` instead.
//go:nosplit
//go:uintptrkeepalive
export function syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    return syscalln(trap, nargs, a1, a2, a3, a4, a5, a6)
}

//go:linkname syscall9 syscall.Syscall9
// Deprecated: Use `syscall_n` instead.
//go:nosplit
//go:uintptrkeepalive
export function syscall9(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno) {
    return syscalln(trap, nargs, a1, a2, a3, a4, a5, a6, a7, a8, a9)
}

//go:linkname syscall12 syscall.Syscall12
// Deprecated: Use `syscall_n` instead.
//go:nosplit
//go:uintptrkeepalive
export function syscall12(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr, a11: uintptr, a12: uintptr) -> (uintptr, uintptr, Errno) {
    return syscalln(trap, nargs, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12)
}

//go:linkname syscall15 syscall.Syscall15
// Deprecated: Use `syscall_n` instead.
//go:nosplit
//go:uintptrkeepalive
export function syscall15(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr, a11: uintptr, a12: uintptr, a13: uintptr, a14: uintptr, a15: uintptr) -> (uintptr, uintptr, Errno) {
    return syscalln(trap, nargs, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15)
}

//go:linkname syscall18 syscall.Syscall18
// Deprecated: Use `syscall_n` instead.
//go:nosplit
//go:uintptrkeepalive
export function syscall18(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr, a11: uintptr, a12: uintptr, a13: uintptr, a14: uintptr, a15: uintptr, a16: uintptr, a17: uintptr, a18: uintptr) -> (uintptr, uintptr, Errno) {
    return syscalln(trap, nargs, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18)
}

//go:linkname syscall_n syscall.SyscallN
// syscall_n executes procedure p with arguments args.
// See `Proc.call` for more information.
//go:nosplit
//go:uintptrkeepalive
export function syscall_n(p: uintptr, args: [uintptr]...) -> (uintptr, uintptr, Errno) {
    return syscalln(p, args.length() as uintptr, args...)
}

// syscalln is implemented in runtime/syscall_windows.go.
//go:noescape
extern function syscalln(fn: uintptr, n: uintptr, args: [uintptr]...) -> (uintptr, uintptr, Errno)

//go:linkname loadlibrary syscall.loadlibrary
function loadlibrary(filename: &uint16) -> (uintptr, Errno) {
    let (handle, _, mutable err) = syscall_n(load_library_ex_w as uintptr, filename as unsafe::Pointer as uintptr, 0, 0)
    if handle != 0 {
        err = 0
    }
    return (handle, err)
}

//go:linkname loadsystemlibrary syscall.loadsystemlibrary
function loadsystemlibrary(filename: &uint16) -> (uintptr, Errno) {
    const LOAD_LIBRARY_SEARCH_SYSTEM32 = 0x00000800
    let (handle, _, mutable err) = syscall_n(load_library_ex_w as uintptr, filename as unsafe::Pointer as uintptr, 0, LOAD_LIBRARY_SEARCH_SYSTEM32)
    if handle != 0 {
        err = 0
    }
    return (handle, err)
}

//go:linkname getprocaddress syscall.getprocaddress
function getprocaddress(handle: uintptr, procname: &uint8) -> (uintptr, Errno) {
    let (proc, _, mutable err) = syscall_n(get_proc_address_inner_2 as uintptr, handle, procname as unsafe::Pointer as uintptr)
    if proc != 0 {
        err = 0
    }
    return (proc, err)
}

// A DLL implements access to a single DLL.
export struct DLL {
    export name: string,
    export handle: Handle,
}

//go:linkname load_dll syscall.LoadDLL
// load_dll loads the named DLL file into memory.
// If name is not an absolute path and is not a known system DLL used by
// Go, Windows will search for the named DLL in many locations, causing
// potential DLL preloading attacks.
// Use `LazyDLL` in golang.org/x/sys/windows for a secure way to
// load system DLLs.
export function load_dll(name: string) -> (&DLL, Error) {
    let (namep, err) = utf16_ptr_from_string(name)
    if err != nil {
        return (nil, err)
    }
    let mutable h: uintptr = 0
    let mutable e: Errno = 0
    if sysdll::is_system_dll[name] {
        (h, e) = loadsystemlibrary(namep)
    } else {
        (h, e) = loadlibrary(namep)
    }
    if e != 0 {
        return (nil, &DLLError { err: e, obj_name: name, msg: "Failed to load " + name + ": " + e.error() })
    }
    let d = &DLL { name: name, handle: h as Handle }
    return (d, nil)
}

//go:linkname must_load_dll syscall.MustLoadDLL
// must_load_dll is like `load_dll` but panics if load operation fails.
export function must_load_dll(name: string) -> &DLL {
    let (d, e) = load_dll(name)
    if e != nil {
        panic(e)
    }
    return d
}

// DLL.find_proc searches `DLL` d for procedure named name and returns `&Proc`
// if found. It returns an error if search fails.
export function (d: &DLL).find_proc(name: string) -> (&Proc, Error) {
    let mutable err: Error = nil
    let mutable namep: &byte = nil
    (namep, err) = byte_ptr_from_string(name)
    if err != nil {
        return (nil, err)
    }
    let (a, e) = getprocaddress(d.handle as uintptr, namep)
    if e != 0 {
        return (nil, &DLLError { err: e, obj_name: name, msg: "Failed to find " + name + " procedure in " + d.name + ": " + e.error() })
    }
    let p = &Proc { dll: d, name: name, addr_field: a }
    return (p, nil)
}

// DLL.must_find_proc is like `DLL.find_proc` but panics if search fails.
export function (mutable d: &DLL).must_find_proc(name: string) -> &Proc {
    let (p, e) = d.find_proc(name)
    if e != nil {
        panic(e)
    }
    return p
}

// DLL.release unloads `DLL` d from memory.
export function (d: &DLL).release() -> Error {
    return free_library(d.handle)
}

// A Proc implements access to a procedure inside a `DLL`.
export struct Proc {
    export dll: &DLL,
    export name: string,
    addr_field: uintptr,
}

// Proc.addr returns the address of the procedure represented by p.
// The return value can be passed to Syscall to run the procedure.
export function (p: &Proc).addr() -> uintptr {
    return p.addr_field
}

// Proc.call executes procedure p with arguments a.
// The returned error is always non-nil, constructed from the result of GetLastError.
// Callers must inspect the primary return value to decide whether an error occurred
// (according to the semantics of the specific function being called) before consulting
// the error. The error always has type `Errno`.
// On amd64, Call can pass and return floating-point values. To pass
// an argument x with C type "float", use
// uintptr(math.Float32bits(x)). To pass an argument with C type
// "double", use uintptr(math.Float64bits(x)). Floating-point return
// values are returned in r2. The return value for C type "float" is
// [math.Float32frombits](uint32(r2)). For C type "double", it is
// [math.Float64frombits](uint64(r2)).
//go:uintptrescapes
export function (mutable p: &Proc).call(a: [uintptr]...) -> (uintptr, uintptr, Error) {
    return syscall_n(p.addr(), a...)
}

// A LazyDLL implements access to a single `DLL`.
// It will delay the load of the DLL until the first
// call to its `LazyDLL.handle` method or to one of its
// `LazyProc`'s Addr method.
// LazyDLL is subject to the same DLL preloading attacks as documented
// on `load_dll`.
// Use LazyDLL in golang.org/x/sys/windows for a secure way to
// load system DLLs.
export struct LazyDLL {
    mu: sync::Mutex,
    dll: &DLL,
    export name: string,
}

// LazyDLL.load loads DLL file d.Name into memory. It returns an error if fails.
// Load will not try to load DLL, if it is already loaded into memory.
export function (mutable d: &LazyDLL).load() -> Error {
    if atomic::load_pointer((&d.dll) as unsafe::Pointer as &unsafe::Pointer) == nil {
        d.mu.lock()
        defer d.mu.unlock()
        if d.dll == nil {
            let (dll, e) = load_dll(d.name)
            if e != nil {
                return e
            }
            atomic::store_pointer((&d.dll) as unsafe::Pointer as &unsafe::Pointer, dll as unsafe::Pointer)
        }
    }
    return nil
}

// LazyDLL.must_load is like Load but panics if search fails.
function (mutable d: &LazyDLL).must_load() {
    let e = d.load()
    if e != nil {
        panic(e)
    }
}

// LazyDLL.handle returns d's module handle.
export function (mutable d: &LazyDLL).handle() -> uintptr {
    d.must_load()
    return d.dll.handle as uintptr
}

// LazyDLL.new_proc returns a `LazyProc` for accessing the named procedure in the `DLL` d.
export function (d: &LazyDLL).new_proc(name: string) -> &LazyProc {
    return &LazyProc { l: d, name: name }
}

//go:linkname new_lazy_dll syscall.NewLazyDLL
// new_lazy_dll creates new `LazyDLL` associated with `DLL` file.
export function new_lazy_dll(name: string) -> &LazyDLL {
    return &LazyDLL { name: name }
}

// A LazyProc implements access to a procedure inside a `LazyDLL`.
// It delays the lookup until the `LazyProc.addr`, `LazyProc.call`, or `LazyProc.find` method is called.
export struct LazyProc {
    mu: sync::Mutex,
    export name: string,
    l: &LazyDLL,
    proc: &Proc,
}

// LazyProc.find searches `DLL` for procedure named p.Name. It returns
// an error if search fails. Find will not search procedure,
// if it is already found and loaded into memory.
export function (mutable p: &LazyProc).find() -> Error {
    if atomic::load_pointer((&p.proc) as unsafe::Pointer as &unsafe::Pointer) == nil {
        p.mu.lock()
        defer p.mu.unlock()
        if p.proc == nil {
            let mutable e = p.l.load()
            if e != nil {
                return e
            }
            let mutable proc: &Proc = nil
            (proc, e) = p.l.dll.find_proc(p.name)
            if e != nil {
                return e
            }
            atomic::store_pointer((&p.proc) as unsafe::Pointer as &unsafe::Pointer, proc as unsafe::Pointer)
        }
    }
    return nil
}

// LazyProc.must_find is like Find but panics if search fails.
function (mutable p: &LazyProc).must_find() {
    let e = p.find()
    if e != nil {
        panic(e)
    }
}

// LazyProc.addr returns the address of the procedure represented by p.
// The return value can be passed to Syscall to run the procedure.
export function (mutable p: &LazyProc).addr() -> uintptr {
    p.must_find()
    return p.proc.addr()
}

// LazyProc.call executes procedure p with arguments a. See the documentation of
// Proc.Call for more information.
//go:uintptrescapes
export function (mutable p: &LazyProc).call(a: [uintptr]...) -> (uintptr, uintptr, Error) {
    p.must_find()
    return p.proc.call(a...)
}

//go:cgo_import_dynamic syscall.__LoadLibraryExW LoadLibraryExW%3 "kernel32.dll"
//go:cgo_import_dynamic syscall.__GetProcAddress GetProcAddress%2 "kernel32.dll"
