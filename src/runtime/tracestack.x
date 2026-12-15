// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Trace stack table and acquisition.

// X 0.0.2 — src/runtime/tracestack.x
module runtime

import internal.abi
import internal.goarch
import internal.trace.tracev2
import unsafe

// LOGICAL_STACK_SENTINEL is a sentinel value at pcBuf[0] signifying that
// pcBuf[1:] holds a logical stack requiring no further processing. Any other
// value at pcBuf[0] represents a skip value to apply to the physical stack in
// pcBuf[1:] after inline expansion.
const LOGICAL_STACK_SENTINEL = ~(0 as uintptr)

//x:linkname trace_stack_inner runtime.traceStack
// trace_stack_inner captures a stack trace from a task and registers it in the trace
// stack table. It then returns its unique ID. If gp == nil, then traceStack will
// attempt to use the current execution context.
// skip controls the number of leaf frames to omit in order to hide tracer internals
// from stack traces, see CL 5523.
// Avoid calling this function directly. Prefer traceEventWriter.stack.
function trace_stack_inner(skip: integer, mutable gp: &G_inner, mutable tab: &TraceStackTable_inner) -> uint64 {
    let mutable pc_buf = getg_inner().m.prof_stack
    let mutable mp: &M_inner = nil
    if gp == nil {
        mp = getg_inner().m
        gp = mp.curg
    }
    if debug.trace_check_stack_ownership != 0 and gp != nil {
        let status = readgstatus(gp)
        if status & GSCAN == 0 {
            when go_status_to_trace_go_status(status, gp.waitreason) is {
                tracev2::GO_RUNNING | tracev2::GO_SYSCALL => {
                    if getg_inner() == gp or mp.curg == gp {
                        break
                    }
                    {
                        print("runtime: gp=", gp as unsafe::Pointer, " gp.goid=", gp.goid, " status=", g_status_strings[status], "\n")
                        throw("attempted to trace stack of a goroutine this thread does not own")
                    }
                }
                _ => {
                    print("runtime: gp=", gp as unsafe::Pointer, " gp.goid=", gp.goid, " status=", g_status_strings[status], "\n")
                    throw("attempted to trace stack of a goroutine this thread does not own")
                }
            }
        }
    }
    if gp != nil and mp == nil {
        mp = gp.lockedm.ptr()
    }
    let mutable nstk = 1
    if tracefpunwindoff() or (mp != nil and mp.has_cgo_on_stack()) {
        pc_buf[0] = LOGICAL_STACK_SENTINEL
        if getg_inner() == gp {
            nstk += callers_inner(skip + 1, pc_buf[1..])
        } else if gp != nil {
            nstk += gcallers(gp, skip, pc_buf[1..])
        }
    } else {
        pc_buf[0] = skip as uintptr
        if getg_inner() == gp {
            nstk += fp_traceback_p_cs(getfp() as unsafe::Pointer, pc_buf[1..])
        } else if gp != nil {
            if gp.syscallsp != 0 {
                pc_buf[1] = gp.syscallpc
                nstk += 1 + fp_traceback_p_cs(gp.syscallbp as unsafe::Pointer, pc_buf[2..])
            } else {
                pc_buf[1] = gp.sched.pc
                if gp.sync_safe_point {
                    if USES_LR {
                        pc_buf[2] = gp.sched.lr
                    } else {
                        pc_buf[2] = *(gp.sched.sp as unsafe::Pointer as &uintptr)
                    }
                    nstk += 2 + fp_traceback_p_cs(gp.sched.bp as unsafe::Pointer, pc_buf[3..])
                } else {
                    nstk += 1 + fp_traceback_p_cs(gp.sched.bp as unsafe::Pointer, pc_buf[2..])
                }
            }
        }
    }
    if nstk > 0 {
        nstk -= 1
    }
    if nstk > 0 and gp.goid == 1 {
        nstk -= 1
    }
    let id = tab.put(pc_buf[..<nstk])
    return id
}

// TraceStackTable_inner maps stack traces (arrays of PC's) to unique IDs.
// ID 0 is reserved for a zero-length stack.
struct TraceStackTable_inner {
    tab: TraceMap_inner,
}

// TraceStackTable.put returns a unique id for the stack trace pcs and caches it in the table,
// if it sees the trace for the first time.
function (mutable t: &TraceStackTable_inner).put(mutable pcs: [uintptr]) -> uint64 {
    if pcs.length() == 0 {
        return 0
    }
    let (id, _) = t.tab.put(noescape((&pcs[0]) as unsafe::Pointer), (pcs.length() as uintptr) * unsafe::sizeof(0 as uintptr))
    return id
}

// TraceStackTable.dump writes all previously cached stacks to trace buffers,
// releases all memory and resets state. It must only be called once the caller
// can guarantee that there are no more writers to the table.
function (mutable t: &TraceStackTable_inner).dump(gen: uintptr) {
    let stack_buf = ([uintptr])::with_length(tracev2::MAX_FRAMES_PER_STACK)
    let mutable w = unsafe_trace_writer(gen, nil)
    {
        let root = t.tab.root.load() as &TraceMapNode
        if root != nil {
            w = dump_stacks_rec(root, w, stack_buf)
        }
    }
    w.flush().end()
    t.tab.reset()
}

//x:linkname dump_stacks_rec runtime.dumpStacksRec
function dump_stacks_rec(mutable node: &TraceMapNode, mutable w: TraceWriter, stack_buf: [uintptr]) -> TraceWriter {
    let stack = unsafe::slice((&node.data[0]) as unsafe::Pointer as &uintptr, (node.data.length() as uintptr) / unsafe::sizeof(0 as uintptr))
    let n = fpunwind_expand(stack_buf, stack)
    let frames = make_trace_frames(w.trace_locker.gen, stack_buf[..<n])
    let max_bytes = 1 + (2 + 4 * frames.length()) * TRACE_BYTES_PER_NUMBER
    let mutable flushed: boolean = false
    (w, flushed) = w.ensure(1 + max_bytes)
    if flushed {
        w.trace_buf.byte(tracev2::EV_STACKS as byte)
    }
    w.trace_buf.byte(tracev2::EV_STACK as byte)
    w.trace_buf.varint(node.id)
    w.trace_buf.varint(frames.length() as uint64)
    for frame in frames {
        w.trace_buf.varint(frame.pc as uint64)
        w.trace_buf.varint(frame.func_id)
        w.trace_buf.varint(frame.file_id)
        w.trace_buf.varint(frame.line)
    }
    for i in 0..<node.children.length() {
        let child = node.children[i].load()
        if child == nil {
            continue
        }
        w = dump_stacks_rec(child as &TraceMapNode, w, stack_buf)
    }
    return w
}

//x:linkname make_trace_frames runtime.makeTraceFrames
// make_trace_frames returns the frames corresponding to pcs. It may
// allocate and may emit trace events.
function make_trace_frames(gen: uintptr, pcs: [uintptr]) -> [TraceFrame] {
    let mutable frames = ([TraceFrame])::with_capacity(pcs.length())
    let mutable ci = callers_frames(pcs)
    loop {
        let (f, more) = ci.next()
        frames = frames.appending(make_trace_frame(gen, f))
        if not more {
            return frames
        }
    }
}

struct TraceFrame {
    export pc: uintptr,
    func_id: uint64,
    file_id: uint64,
    line: uint64,
}

//x:linkname make_trace_frame runtime.makeTraceFrame
// make_trace_frame sets up a traceFrame for a frame.
function make_trace_frame(gen: uintptr, f: Frame) -> TraceFrame {
    let mutable frame = TraceFrame {}
    frame.pc = f.pc
    let mutable fn = f.function
    const MAX_LEN = 1 << 10
    if fn.length() > MAX_LEN {
        fn = fn[fn.length() - MAX_LEN..]
    }
    frame.func_id = trace.string_tab[gen % 2].put(gen, fn)
    frame.line = f.line as uint64
    let mutable file = f.file
    if file.length() > MAX_LEN {
        file = file[file.length() - MAX_LEN..]
    }
    frame.file_id = trace.string_tab[gen % 2].put(gen, file)
    return frame
}

// tracefpunwindoff returns true if frame pointer unwinding for the tracer is
// disabled via GODEBUG or not supported by the architecture.
function tracefpunwindoff() -> boolean {
    return debug.tracefpunwindoff != 0 or (goarch::ARCH_FAMILY != goarch::AMD64 and goarch::ARCH_FAMILY != goarch::ARM64)
}

//x:linkname fp_traceback_p_cs runtime.fpTracebackPCs
// fp_traceback_p_cs populates pcBuf with the return addresses for each frame and
// returns the number of PCs written to pcBuf. The returned PCs correspond to
// "physical frames" rather than "logical frames"; that is if A is inlined into
// B, this will return a PC for only B.
function fp_traceback_p_cs(mutable fp: unsafe::Pointer, mutable pc_buf: [uintptr]) -> integer {
    let mutable i: integer = 0
    {
        i = 0
        while i < pc_buf.length() and fp != nil {
            pc_buf[i] = *(((fp as uintptr) + goarch::PTR_SIZE) as unsafe::Pointer as &uintptr)
            fp = (*(fp as &uintptr)) as unsafe::Pointer
            i += 1
        }
    }
    return i
}

//x:linkname pprof_fpunwind_expand runtime.pprof_fpunwindExpand
function pprof_fpunwind_expand(dst: [uintptr], src: [uintptr]) -> integer {
    return fpunwind_expand(dst, src)
}

//x:linkname fpunwind_expand runtime.fpunwindExpand
// fpunwind_expand expands a call stack from pcBuf into dst,
// returning the number of PCs written to dst.
// pcBuf and dst should not overlap.
// fpunwindExpand checks if pcBuf contains logical frames (which include inlined
// frames) or physical frames (produced by frame pointer unwinding) using a
// sentinel value in pcBuf[0]. Logical frames are simply returned without the
// sentinel. Physical frames are turned into logical frames via inline unwinding
// and by applying the skip value that's stored in pcBuf[0].
function fpunwind_expand(mutable dst: [uintptr], pc_buf: [uintptr]) -> integer {
    if pc_buf.length() == 0 {
        return 0
    } else if pc_buf.length() > 0 and pc_buf[0] == LOGICAL_STACK_SENTINEL {
        return dst.copy_from(pc_buf[1..])
    }
    let mutable n: integer = 0
    let mutable last_func_id = abi::FUNC_ID_NORMAL
    let mutable skip = pc_buf[0]
    let skip_or_add = function(ret_pc: uintptr) -> boolean {
        if skip > 0 {
            skip -= 1
        } else if n < dst.length() {
            dst[n] = ret_pc
            n += 1
        }
        return n < dst.length()
    }
    label 'outer:
    for ret_pc in pc_buf[1..] {
        let call_pc = ret_pc - 1
        let fi = findfunc(call_pc)
        if not fi.valid() {
            {
                let more = skip_or_add(ret_pc)
                if not more {
                    break 'outer
                }
            }
            continue
        }
        let (mutable u, mutable uf) = new_inline_unwinder(fi, call_pc)
        while uf.valid() {
            let sf = u.src_func(uf)
            if sf.func_id == abi::FUNC_ID_WRAPPER and elide_wrapper_calling(last_func_id) {
            } else {
                {
                    let more = skip_or_add(uf.pc + 1)
                    if not more {
                        break 'outer
                    }
                }
            }
            last_func_id = sf.func_id
            uf = u.next(uf)
        }
    }
    return n
}

//x:linkname start_pc_for_trace runtime.startPCForTrace
// start_pc_for_trace returns the start PC of a task for tracing purposes.
// If pc is a wrapper, it returns the PC of the wrapped function. Otherwise it
// returns pc.
function start_pc_for_trace(pc: uintptr) -> uintptr {
    let mutable f = findfunc(pc)
    if not f.valid() {
        return pc
    }
    let w = funcdata(f, abi::FUNCDATA_WRAP_INFO)
    if w == nil {
        return pc
    }
    return f.datap.text_addr(*(w as &uint32))
}
