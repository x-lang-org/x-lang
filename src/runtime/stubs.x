// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/stubs.x
module runtime

import internal.abi
import unsafe

// Should be a built-in for unsafe.Pointer?
// add should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - fortio.org/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname add runtime.add
//x:nosplit
function add(p: unsafe::Pointer, x: uintptr) -> unsafe::Pointer {
    return ((p as uintptr) + x) as unsafe::Pointer
}

//x:linkname getg_inner runtime.getg
// getg_inner returns the pointer to the current g.
// The compiler rewrites calls to this function into instructions
// that fetch the g directly (from TLS or from the dedicated register).
extern function getg_inner() -> &G_inner

// mcall switches from the g to the g0 stack and invokes fn(g),
// where g is the task that made the call.
// mcall saves g's current PC/SP in g->sched so that it can be restored later.
// It is up to fn to arrange for that later execution, typically by recording
// g in a data structure, causing something to call ready(g) later.
// mcall returns to the original task g later, when g has been rescheduled.
// fn must not return at all; typically it ends by calling schedule, to let the m
// run other tasks.
// mcall can only be called from g stacks (not g0, not gsignal).
// This must NOT be go:noescape: if fn is a stack-allocated closure,
// fn puts g on a run queue, and g executes before fn returns, the
// closure will be invalidated while it is still executing.
extern function mcall(fn: (&G_inner) -> unit)

// systemstack runs fn on a system stack.
// If systemstack is called from the per-OS-thread (g0) stack, or
// if systemstack is called from the signal handling (gsignal) stack,
// systemstack calls fn directly and returns.
// Otherwise, systemstack is being called from the limited stack
// of an ordinary task. In this case, systemstack switches
// to the per-OS-thread stack, calls fn, and switches back.
// It is common to use a func literal as the argument, in order
// to share inputs and outputs with the code around the call
// to system stack:
// ... set up y ...
// systemstack(func() {
// x = bigcall(y)
// })
// ... use x ...
//x:noescape
extern function systemstack(fn: () -> unit)

//x:nosplit
//x:nowritebarrierrec
function badsystemstack() {
    write_err_str("fatal: systemstack called from unexpected goroutine")
}

// memclr_no_heap_pointers_inner clears n bytes starting at ptr.
// Usually you should use typedmemclr. memclrNoHeapPointers should be
// used only when the caller knows that *ptr contains no heap pointers
// because either:
// *ptr is initialized memory and its type is pointer-free, or
// *ptr is uninitialized memory (e.g., memory that's being reused
// for a new allocation) and hence contains only "junk".
// memclrNoHeapPointers ensures that if ptr is pointer-aligned, and n
// is a multiple of the pointer size, then any pointer-aligned,
// pointer-sized portion is cleared atomically. Despite the function
// name, this is necessary because this function is the underlying
// implementation of typedmemclr and memclrHasPointers. See the doc of
// memmove for more details.
// The (CPU-specific) implementations of this function are in memclr_*.s.
// memclrNoHeapPointers should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/chenzhuoyu/iasm
// - github.com/dgraph-io/ristretto
// - github.com/outcaste-io/ristretto
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname memclr_no_heap_pointers_inner runtime.memclrNoHeapPointers
//x:noescape
extern function memclr_no_heap_pointers_inner(ptr: unsafe::Pointer, n: uintptr)

//x:linkname reflect_memclr_no_heap_pointers reflect.memclrNoHeapPointers
function reflect_memclr_no_heap_pointers(ptr: unsafe::Pointer, n: uintptr) {
    memclr_no_heap_pointers_inner(ptr, n)
}

// memmove_inner copies n bytes from "from" to "to".
// memmove ensures that any pointer in "from" is written to "to" with
// an indivisible write, so that racy reads cannot observe a
// half-written pointer. This is necessary to prevent the garbage
// collector from observing invalid pointers, and differs from memmove
// in unmanaged languages. However, memmove is only required to do
// this if "from" and "to" may contain pointers, which can only be the
// case if "from", "to", and "n" are all be word-aligned.
// Implementations are in memmove_*.s.
// Outside assembly calls memmove.
// memmove should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/cloudwego/dynamicgo
// - github.com/ebitengine/purego
// - github.com/tetratelabs/wazero
// - github.com/ugorji/go/codec
// - gvisor.dev/gvisor
// - github.com/sagernet/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname memmove_inner runtime.memmove
//x:noescape
extern function memmove_inner(to: unsafe::Pointer, from: unsafe::Pointer, n: uintptr)

//x:linkname reflect_memmove reflect.memmove
function reflect_memmove(to: unsafe::Pointer, from: unsafe::Pointer, n: uintptr) {
    memmove_inner(to, from, n)
}

// exported value for testing
const HASH_LOAD_inner = (LOAD_FACTOR_NUM as float32) / (LOAD_FACTOR_DEN as float32)

// in internal/bytealg/equal_*.s
// memequal should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname memequal runtime.memequal
//x:noescape
extern function memequal(a: unsafe::Pointer, b: unsafe::Pointer, size: uintptr) -> boolean

// noescape hides a pointer from escape analysis.  noescape is
// the identity function but escape analysis doesn't think the
// output depends on the input.  noescape is inlined and currently
// compiles down to zero instructions.
// USE CAREFULLY!
// noescape should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/ebitengine/purego
// - github.com/hamba/avro/v2
// - github.com/puzpuzpuz/xsync/v3
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname noescape runtime.noescape
//x:nosplit
function noescape(p: unsafe::Pointer) -> unsafe::Pointer {
    let x = p as uintptr
    return (x ^ 0) as unsafe::Pointer
}

// no_escape_ptr hides a pointer from escape analysis. See noescape.
// USE CAREFULLY!
//x:nosplit
function no_escape_ptr<T>(p: &T) -> &T {
    let x = p as unsafe::Pointer as uintptr
    return (x ^ 0) as unsafe::Pointer as &T
}

// Not all cgocallback frames are actually cgocallback,
// so not all have these arguments. Mark them uintptr so that the GC
// does not misinterpret memory when the arguments are not present.
// cgocallback is not called from Go, only from crosscall2 in runtime/cgo.
// This in turn calls cgocallbackg, which is where we'll find
// pointer-declared arguments.
// When fn is nil (frame is saved g), call dropm instead,
// this is used when the C thread is exiting.
// cgocallback should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
//x:linkname cgocallback runtime.cgocallback
extern function cgocallback(fn: uintptr, frame: uintptr, ctxt: uintptr)

extern function gogo(buf: &Gobuf)

extern function asminit()

extern function setg(gg: &G_inner)

//x:linkname breakpoint_inner runtime.breakpoint
extern function breakpoint_inner()

// reflectcall calls fn with arguments described by stackArgs, stackArgsSize,
// frameSize, and regArgs.
// Arguments passed on the stack and space for return values passed on the stack
// must be laid out at the space pointed to by stackArgs (with total length
// stackArgsSize) according to the ABI.
// stackRetOffset must be some value <= stackArgsSize that indicates the
// offset within stackArgs where the return value space begins.
// frameSize is the total size of the argument frame at stackArgs and must
// therefore be >= stackArgsSize. It must include additional space for spilling
// register arguments for stack growth and preemption.
// TODO(mknyszek): Once we don't need the additional spill space, remove frameSize,
// since frameSize will be redundant with stackArgsSize.
// Arguments passed in registers must be laid out in regArgs according to the ABI.
// regArgs will hold any return values passed in registers after the call.
// reflectcall copies stack arguments from stackArgs to the task stack, and
// then copies back stackArgsSize-stackRetOffset bytes back to the return space
// in stackArgs once fn has completed. It also "unspills" argument registers from
// regArgs before calling fn, and spills them back into regArgs immediately
// following the call to fn. If there are results being returned on the stack,
// the caller should pass the argument frame type as stackArgsType so that
// reflectcall can execute appropriate write barriers during the copy.
// reflectcall expects regArgs.ReturnIsPtr to be populated indicating which
// registers on the return path will contain Go pointers. It will then store
// these pointers in regArgs.Ptrs such that they are visible to the GC.
// Package reflect passes a frame type. In package runtime, there is only
// one call that copies results back, in callbackWrap in syscall_windows.go, and it
// does NOT pass a frame type, meaning there are no write barriers invoked. See that
// call site for justification.
// Package reflect accesses this symbol through a linkname.
// Arguments passed through to reflectcall do not escape. The type is used
// only in a very limited callee of reflectcall, the stackArgs are copied, and
// regArgs is only used in the reflectcall frame.
//x:linknamestd reflectcall runtime.reflectcall
//x:noescape
extern function reflectcall(stack_args_type: &Type, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

// procyield should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/sagernet/sing-tun
// - github.com/slackhq/nebula
// - golang.zx2c4.com/wireguard
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname procyield runtime.procyield
//x:nosplit
function procyield(cycles: uint32) {
    if cycles == 0 {
        return
    }
    procyield_asm(cycles)
}

//x:linkname procyield_asm runtime.procyieldAsm
// procyield_asm is the assembly implementation of procyield.
extern function procyield_asm(cycles: uint32)

struct NeverCallThisFunction {}

//x:linkname goexit_inner runtime.goexit
// goexit_inner is the return stub at the top of every task call stack.
// Each task stack is constructed as if goexit called the
// task's entry point function, so that when the entry point
// function returns, it will return to goexit, which will call goexit1
// to perform the actual exit.
// This function must never be called directly. Call goexit1 instead.
// gentraceback assumes that goexit terminates the stack. A direct
// call on the stack will cause gentraceback to stop walking the stack
// prematurely and if there is leftover state it may panic.
extern function goexit_inner(_: NeverCallThisFunction)

//x:linkname publication_barrier runtime.publicationBarrier
// publication_barrier performs a store/store barrier (a "publication"
// or "export" barrier). Some form of synchronization is required
// between initializing an object and making that object accessible to
// another processor. Without synchronization, the initialization
// writes and the "publication" write may be reordered, allowing the
// other processor to follow the pointer and observe an uninitialized
// object. In general, higher-level synchronization should be used,
// such as locking or an atomic pointer write. publicationBarrier is
// for when those aren't an option, such as in the implementation of
// the memory manager.
// There's no corresponding barrier for the read side because the read
// side naturally has a data dependency order. All architectures that
// Go supports or seems likely to ever support automatically enforce
// data dependency ordering.
extern function publication_barrier()

//x:noescape
extern function asmcgocall(fn: unsafe::Pointer, arg: unsafe::Pointer) -> int32

extern function morestack()

// morestack_noctxt should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issues/67401.
// See go.dev/issues/71672.
//x:linkname morestack_noctxt runtime.morestack_noctxt
extern function morestack_noctxt()

extern function rt0_go()

extern function rt0_lib_go()

// in asm_*.s
// not called directly; definitions here supply type information for traceback.
// These must have the same signature (arg pointer map) as reflectcall.
extern function call16(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call32(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call64(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call128(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call256(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call512(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call1024(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call2048(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call4096(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call8192(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call16384(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call32768(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call65536(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call131072(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call262144(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call524288(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call1048576(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call2097152(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call4194304(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call8388608(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call16777216(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call33554432(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call67108864(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call134217728(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call268435456(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call536870912(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function call1073741824(typ: unsafe::Pointer, fn: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

extern function systemstack_switch()

//x:linkname align_up_inner runtime.alignUp
// align_up_inner rounds n up to a multiple of a. a must be a power of 2.
//x:nosplit
function align_up_inner(n: uintptr, a: uintptr) -> uintptr {
    return (n + a - 1) & ~(a - 1)
}

//x:linkname align_down runtime.alignDown
// align_down rounds n down to a multiple of a. a must be a power of 2.
//x:nosplit
function align_down(n: uintptr, a: uintptr) -> uintptr {
    return n & ~(a - 1)
}

//x:linkname div_round_up runtime.divRoundUp
// div_round_up returns ceil(n / a).
//x:nosplit
function div_round_up(n: uintptr, a: uintptr) -> uintptr {
    return (n + a - 1) / a
}

extern function memequal_varlen(a: unsafe::Pointer, b: unsafe::Pointer) -> boolean

// bool2int returns 0 if x is false or 1 if x is true.
function bool2int(mutable x: boolean) -> integer {
    return (*((&x) as unsafe::Pointer as &uint8)) as integer
}

// abort crashes the runtime in situations where even throw might not
// work. In general it should do something a debugger will recognize
// (e.g., an INT3 on x86). A crash in abort is recognized by the
// signal handler, which will attempt to tear down the runtime
// immediately.
// Also called from runtime test.
//x:linkname abort runtime.abort
extern function abort()

//x:linkname gc_write_barrier1 runtime.gcWriteBarrier1
// Called from compiled code; declared for vet; do NOT call from Go.
extern function gc_write_barrier1()

// gc_write_barrier2 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname gc_write_barrier2 runtime.gcWriteBarrier2
extern function gc_write_barrier2()

//x:linkname gc_write_barrier3 runtime.gcWriteBarrier3
extern function gc_write_barrier3()

//x:linkname gc_write_barrier4 runtime.gcWriteBarrier4
extern function gc_write_barrier4()

//x:linkname gc_write_barrier5 runtime.gcWriteBarrier5
extern function gc_write_barrier5()

//x:linkname gc_write_barrier6 runtime.gcWriteBarrier6
extern function gc_write_barrier6()

//x:linkname gc_write_barrier7 runtime.gcWriteBarrier7
extern function gc_write_barrier7()

//x:linkname gc_write_barrier8 runtime.gcWriteBarrier8
extern function gc_write_barrier8()

extern function duffzero()

extern function duffcopy()

// Called from linker-generated .initarray; declared for go vet; do NOT call from Go.
extern function addmoduledata()

// Injected by the signal handler for panicking signals.
// Initializes any registers that have fixed meaning at calls but
// are scratch in bodies and calls sigpanic.
// On many platforms it just jumps to sigpanic.
extern function sigpanic0()

//x:linkname int_arg_regs runtime.intArgRegs
// int_arg_regs is used by the various register assignment
// algorithm implementations in the runtime. These include:.
// - Finalizers (mfinal.go)
// - Windows callbacks (syscall_windows.go)
// Both are stripped-down versions of the algorithm since they
// only have to deal with a subset of cases (finalizers only
// take a pointer or interface argument, Go Windows callbacks
// don't support floating point).
// It should be modified with care and are generally only
// modified when testing this package.
// It should never be set higher than its internal/abi
// constant counterparts, because the system relies on a
// structure that is at least large enough to hold the
// registers the system supports.
// Protected by finlock.
let int_arg_regs = abi::INT_ARG_REGS
