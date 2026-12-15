// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/syscall_windows.x
module runtime

import internal.abi
import internal.goarch
import unsafe

// cbs stores all registered Go callbacks.
let mutable cbs: struct { lock: Mutex_inner, ctxt: [WinCallback; CB_MAX], index: {WinCallbackKey: integer}, n: integer }

//x:linkname cbs_lock runtime.cbsLock
function cbs_lock() {
    lock_inner(&cbs.lock)
    if RACEENABLED_inner and main_started {
        raceacquire((&cbs.lock) as unsafe::Pointer)
    }
}

//x:linkname cbs_unlock runtime.cbsUnlock
function cbs_unlock() {
    if RACEENABLED_inner and main_started {
        racerelease((&cbs.lock) as unsafe::Pointer)
    }
    unlock_inner(&cbs.lock)
}

// WinCallback records information about a registered Go callback.
struct WinCallback {
    fn: &Funcval,
    ret_pop: uintptr,
    abi_map: AbiDesc,
}

// AbiPartKind is the action an abiPart should take.
type AbiPartKind = integer

const ABI_PART_BAD: AbiPartKind = 0

const ABI_PART_STACK: AbiPartKind = 1

const ABI_PART_REG: AbiPartKind = 2

// AbiPart encodes a step in translating between calling ABIs.
struct AbiPart {
    kind: AbiPartKind,
    src_stack_offset: uintptr,
    dst_stack_offset: uintptr,
    dst_register: integer,
    len: uintptr,
}

function (mutable a: &AbiPart).try_merge(b: AbiPart) -> boolean {
    if a.kind != ABI_PART_STACK or b.kind != ABI_PART_STACK {
        return false
    }
    if a.src_stack_offset + a.len == b.src_stack_offset and a.dst_stack_offset + a.len == b.dst_stack_offset {
        a.len += b.len
        return true
    }
    return false
}

// AbiDesc specifies how to translate from a C frame to a Go
// frame. This does not specify how to translate back because
// the result is always a uintptr. If the C ABI is fastcall,
// this assumes the four fastcall registers were first spilled
// to the shadow space.
struct AbiDesc {
    parts: [AbiPart],
    src_stack_size: uintptr,
    dst_stack_size: uintptr,
    dst_spill: uintptr,
    dst_registers: integer,
    ret_offset: uintptr,
}

function (mutable p: &AbiDesc).assign_arg(mutable t: &Type) {
    if t.size_ > goarch::PTR_SIZE {
        panic("compileCallback: argument size is larger than uintptr")
    }
    {
        let k = t.kind()
        if GOARCH != "386" and (k == abi::FLOAT32 or k == abi::FLOAT64) {
            panic("compileCallback: float arguments not supported")
        }
    }
    if t.size_ == 0 {
        p.dst_stack_size = align_up_inner(p.dst_stack_size, t.align_ as uintptr)
        return
    }
    let old_parts = p.parts
    if p.try_reg_assign_arg(t, 0) {
        p.dst_spill = align_up_inner(p.dst_spill, t.align_ as uintptr)
        p.dst_spill += t.size_
    } else {
        p.parts = old_parts
        p.dst_stack_size = align_up_inner(p.dst_stack_size, t.align_ as uintptr)
        let part = AbiPart { kind: ABI_PART_STACK, src_stack_offset: p.src_stack_size, dst_stack_offset: p.dst_stack_size, len: t.size_ }
        if p.parts.length() == 0 or not p.parts[p.parts.length() - 1].try_merge(part) {
            p.parts = p.parts.appending(part)
        }
        p.dst_stack_size += t.size_
    }
    p.src_stack_size += goarch::PTR_SIZE
}

// AbiDesc.try_reg_assign_arg tries to register-assign a value of type t.
// If this type is nested in an aggregate type, then offset is the
// offset of this type within its parent type.
// Assumes t.size <= goarch.PtrSize and t.size != 0.
// Returns whether the assignment succeeded.
function (mutable p: &AbiDesc).try_reg_assign_arg(mutable t: &Type, offset: uintptr) -> boolean {
    {
        let k = t.kind()
        when k is {
            abi::BOOL | abi::INT | abi::INT8 | abi::INT16 | abi::INT32 | abi::UINT | abi::UINT8 | abi::UINT16 | abi::UINT32 | abi::UINTPTR | abi::POINTER | abi::UNSAFE_POINTER => {
                return p.assign_reg(t.size_, offset)
            }
            abi::INT64 | abi::UINT64 => {
                if goarch::PTR_SIZE == 8 {
                    return p.assign_reg(t.size_, offset)
                }
            }
            abi::ARRAY => {
                let at = t as unsafe::Pointer as &Arraytype
                if at.len == 1 {
                    return p.try_reg_assign_arg(at.elem, offset)
                }
            }
            abi::STRUCT => {
                let mutable st = t as unsafe::Pointer as &Structtype
                for i in 0..<st.fields.length() {
                    let f = &st.fields[i]
                    if not p.try_reg_assign_arg(f.typ, offset + f.offset) {
                        return false
                    }
                }
                return true
            }
        }
    }
    panic("compileCallback: type " + to_r_type(t).string() + " is currently not supported for use in system callbacks")
}

// AbiDesc.assign_reg attempts to assign a single register for an
// argument with the given size, at the given offset into the
// value in the C ABI space.
// Returns whether the assignment was successful.
function (mutable p: &AbiDesc).assign_reg(size: uintptr, offset: uintptr) -> boolean {
    if p.dst_registers >= int_arg_regs {
        return false
    }
    p.parts = p.parts.appending(AbiPart { kind: ABI_PART_REG, src_stack_offset: p.src_stack_size + offset, dst_register: p.dst_registers, len: size })
    p.dst_registers += 1
    return true
}

struct WinCallbackKey {
    fn: &Funcval,
    cdecl: boolean,
}

extern function callbackasm()

//x:linkname callbackasm_addr runtime.callbackasmAddr
// callbackasm_addr returns address of runtime.callbackasm
// function adjusted by i.
// On x86 and amd64, runtime.callbackasm is a series of CALL instructions,
// and we want callback to arrive at
// correspondent call instruction instead of start of
// runtime.callbackasm.
// On ARM64, runtime.callbackasm is a series of mov and branch instructions.
// R12 is loaded with the callback index. Each entry is two instructions,
// hence 8 bytes.
function callbackasm_addr(i: integer) -> uintptr {
    let mutable entry_size: integer = 0
    when GOARCH is {
        "386" | "amd64" => {
            entry_size = 5
        }
        "arm64" => {
            entry_size = 8
        }
        _ => {
            panic("unsupported architecture")
        }
    }
    return abi::func_pcabi0(callbackasm) + ((i * entry_size) as uintptr)
}

const CALLBACK_MAX_FRAME = 64 * goarch::PTR_SIZE

// compile_callback converts a Go function fn into a C function pointer
// that can be passed to Windows APIs.
// On 386, if cdecl is true, the returned C function will use the
// cdecl calling convention; otherwise, it will use stdcall. On amd64,
// it always uses fastcall.
//x:linkname compile_callback syscall.compileCallback
function compile_callback(mutable fn: Eface, mutable cdecl: boolean) -> uintptr {
    if GOARCH != "386" {
        cdecl = false
    }
    if fn.type == nil or fn.type.kind() != abi::FUNC {
        panic("compileCallback: expected function with one uintptr-sized result")
    }
    let mutable ft = fn.type as unsafe::Pointer as &Functype
    let mutable abi_map = AbiDesc {}
    for t in ft.in_slice() {
        abi_map.assign_arg(t)
    }
    abi_map.dst_stack_size = align_up_inner(abi_map.dst_stack_size, goarch::PTR_SIZE)
    abi_map.ret_offset = abi_map.dst_stack_size
    if ft.out_slice().length() != 1 {
        panic("compileCallback: expected function with one uintptr-sized result")
    }
    if ft.out_slice()[0].size_ != goarch::PTR_SIZE {
        panic("compileCallback: expected function with one uintptr-sized result")
    }
    {
        let k = ft.out_slice()[0].kind()
        if k == abi::FLOAT32 or k == abi::FLOAT64 {
            panic("compileCallback: float results not supported")
        }
    }
    if int_arg_regs == 0 {
        abi_map.dst_stack_size += goarch::PTR_SIZE
    }
    let mutable frame_size = align_up_inner(abi_map.dst_stack_size, goarch::PTR_SIZE)
    frame_size += abi_map.dst_spill
    if frame_size > CALLBACK_MAX_FRAME {
        panic("compileCallback: function argument frame too large")
    }
    let mutable ret_pop: uintptr = 0
    if cdecl {
        ret_pop = abi_map.src_stack_size
    }
    let key = WinCallbackKey { fn: fn.data as &Funcval, cdecl: cdecl }
    cbs_lock()
    {
        let (n, ok) = cbs.index[key]
        if ok {
            cbs_unlock()
            return callbackasm_addr(n)
        }
    }
    if cbs.index == nil {
        cbs.index = ({WinCallbackKey: integer})::new()
    }
    let n = cbs.n
    if n >= cbs.ctxt.length() {
        cbs_unlock()
        throw("too many callback functions")
    }
    let c = WinCallback { fn: key.fn, ret_pop: ret_pop, abi_map: abi_map }
    cbs.ctxt[n] = c
    cbs.index[key] = n
    cbs.n += 1
    cbs_unlock()
    return callbackasm_addr(n)
}

struct CallbackArgs {
    index: uintptr,
    args: unsafe::Pointer,
    result: uintptr,
    ret_pop: uintptr,
}

//x:linkname callback_wrap runtime.callbackWrap
// callback_wrap is called by callbackasm to invoke a registered C callback.
function callback_wrap(mutable a: &CallbackArgs) {
    let c = cbs.ctxt[a.index]
    a.ret_pop = c.ret_pop
    let mutable regs = abi::RegArgs {}
    let mutable frame: [byte; CALLBACK_MAX_FRAME] = ([byte; 512])::zero()
    let go_args = (&frame) as unsafe::Pointer
    for part in c.abi_map.parts {
        when part.kind is {
            ABI_PART_STACK => {
                memmove_inner(add(go_args, part.dst_stack_offset), add(a.args, part.src_stack_offset), part.len)
            }
            ABI_PART_REG => {
                let go_reg = (&regs.ints[part.dst_register]) as unsafe::Pointer
                memmove_inner(go_reg, add(a.args, part.src_stack_offset), part.len)
            }
            _ => {
                panic("bad ABI description")
            }
        }
    }
    let mutable frame_size = align_up_inner(c.abi_map.dst_stack_size, goarch::PTR_SIZE)
    frame_size += c.abi_map.dst_spill
    reflectcall(nil, c.fn as unsafe::Pointer, noescape(go_args), c.abi_map.dst_stack_size as uint32, c.abi_map.ret_offset as uint32, frame_size as uint32, &regs)
    if c.abi_map.dst_stack_size != c.abi_map.ret_offset {
        a.result = *((&frame[c.abi_map.ret_offset]) as unsafe::Pointer as &uintptr)
    } else {
        let zero: integer = 0
        a.result = regs.ints[zero]
    }
}

// syscall_syscalln calls fn with args[:n].
// It is used to implement [syscall.SyscallN].
// It shouldn't be used in the runtime package,
// use `stdcall` instead.
//x:linkname syscall_syscalln syscall.syscalln
//x:nosplit
//x:uintptrkeepalive
function syscall_syscalln(fn: uintptr, n: uintptr, mutable args: [uintptr]...) -> (uintptr, uintptr, uintptr) {
    if n > args.length() as uintptr {
        panic("syscall: n > len(args)")
    }
    let mutable c = &getg_inner().m.winsyscall
    c.fn = fn
    c.n = n
    if c.n != 0 {
        c.args = noescape((&args[0]) as unsafe::Pointer) as uintptr
    }
    let errno = cgocall(asmstdcall_addr, c as unsafe::Pointer)
    c = &getg_inner().m.winsyscall
    return (c.r1, c.r2, errno as uint32 as uintptr)
}
