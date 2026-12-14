// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/symtab.go
module runtime

import internal.abi
import internal.goarch
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// Frames may be used to get function/file/line information for a
// slice of PC values returned by `callers`.
export struct Frames {
    callers: [uintptr],
    next_pc: uintptr,
    frames: [Frame],
    frame_store: [Frame; 2],
}

// Frame is the information returned by `Frames` for each call frame.
export struct Frame {
    export pc: uintptr,
    export func: &Func,
    export function: string,
    export file: string,
    export line: integer,
    start_line: integer,
    export entry: uintptr,
    func_info: FuncInfo,
}

//go:linkname callers_frames runtime.CallersFrames
// callers_frames takes a slice of PC values returned by `callers` and
// prepares to return function/file/line information.
// Do not change the slice until you are done with the `Frames`.
export function callers_frames(callers: [uintptr]) -> &Frames {
    let mutable f = &Frames { callers: callers }
    f.frames = f.frame_store[..<0]
    return f
}

// Frames.next returns a `Frame` representing the next call frame in the slice
// of PC values. If it has already returned all call frames, Next
// returns a zero `Frame`.
// The more result indicates whether the next call to Next will return
// a valid `Frame`. It does not necessarily indicate whether this call
// returned one.
// See the `Frames` example for idiomatic usage.
export function (mutable ci: &Frames).next() -> (Frame, boolean) {
    let mutable frame = Frame {}
    let mutable more: boolean = false
    while ci.frames.length() < 2 {
        if ci.callers.length() == 0 {
            break
        }
        let mutable pc: uintptr = 0
        if ci.next_pc != 0 {
            (pc, ci.next_pc) = (ci.next_pc, 0)
        } else {
            (pc, ci.callers) = (ci.callers[0], ci.callers[1..])
        }
        let func_info = findfunc(pc)
        if not func_info.valid() {
            if cgo_symbolizer_available() {
                ci.frames = ci.frames.extend(expand_cgo_frames(pc))
            }
            continue
        }
        let mutable f = func_info.func()
        let entry = f.entry()
        if pc > entry {
            pc -= 1
        }
        let (mutable u, uf) = new_inline_unwinder(func_info, pc)
        let sf = u.src_func(uf)
        if u.is_inlined(uf) {
            f = nil
            {
                let mutable unext = u.next(uf)
                while unext.valid() and ci.callers.length() > 0 and ci.callers[0] != unext.pc + 1 {
                    let snext = u.src_func(unext)
                    if snext.func_id == abi::FUNC_ID_WRAPPER and elide_wrapper_calling(sf.func_id) {
                        unext = u.next(unext)
                        continue
                    }
                    ci.next_pc = unext.pc + 1
                    break
                    unext = u.next(unext)
                }
            }
        }
        ci.frames = ci.frames.appending(Frame {
            pc: pc,
            func: f,
            function: func_name_for_print(sf.name()),
            entry: entry,
            start_line: sf.start_line as integer,
            func_info: func_info,
        })
    }
    when ci.frames.length() is {
        0 => {
            return (frame, more)
        }
        1 => {
            frame = ci.frames[0]
            ci.frames = ci.frame_store[..<0]
        }
        2 => {
            frame = ci.frames[0]
            ci.frame_store[0] = ci.frames[1]
            ci.frames = ci.frame_store[..<1]
        }
        _ => {
            frame = ci.frames[0]
            ci.frames = ci.frames[1..]
        }
    }
    more = ci.frames.length() > 0
    if frame.func_info.valid() {
        let (file, line) = funcline1(frame.func_info, frame.pc, false)
        (frame.file, frame.line) = (file, line as integer)
    }
    return (frame, more)
}

// runtime_frame_start_line returns the start line of the function in a Frame.
// runtime_FrameStartLine should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/grafana/pyroscope-go/godeltaprof
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname runtime_frame_start_line runtime/pprof.runtime_FrameStartLine
function runtime_frame_start_line(f: &Frame) -> integer {
    return f.start_line
}

// runtime_frame_symbol_name returns the full symbol name of the function in a Frame.
// For generic functions this differs from f.Function in that this doesn't replace
// the shape name to "...".
// runtime_FrameSymbolName should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/grafana/pyroscope-go/godeltaprof
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname runtime_frame_symbol_name runtime/pprof.runtime_FrameSymbolName
function runtime_frame_symbol_name(f: &Frame) -> string {
    if not f.func_info.valid() {
        return f.function
    }
    let (mutable u, uf) = new_inline_unwinder(f.func_info, f.pc)
    let sf = u.src_func(uf)
    return sf.name()
}

// runtime_expand_final_inline_frame expands the final pc in stk to include all
// "callers" if pc is inline.
// runtime_expandFinalInlineFrame should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/grafana/pyroscope-go/godeltaprof
// - github.com/pyroscope-io/godeltaprof
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname runtime_expand_final_inline_frame runtime/pprof.runtime_expandFinalInlineFrame
function runtime_expand_final_inline_frame(mutable stk: [uintptr]) -> [uintptr] {
    if stk.length() == 0 {
        return stk
    }
    let pc = stk[stk.length() - 1]
    let tracepc = pc - 1
    let f = findfunc(tracepc)
    if not f.valid() {
        return stk
    }
    let (mutable u, mutable uf) = new_inline_unwinder(f, tracepc)
    if not u.is_inlined(uf) {
        return stk
    }
    let mutable callee_id = abi::FUNC_ID_NORMAL
    stk = stk[..<stk.length() - 1]
    while uf.valid() {
        let func_id = u.src_func(uf).func_id
        if func_id == abi::FUNC_ID_WRAPPER and elide_wrapper_calling(callee_id) {
        } else {
            stk = stk.appending(uf.pc + 1)
        }
        callee_id = func_id
        uf = u.next(uf)
    }
    return stk
}

//go:linkname expand_cgo_frames runtime.expandCgoFrames
// expand_cgo_frames expands frame information for pc, known to be
// a non-Go function, using the cgoSymbolizer hook. expandCgoFrames
// returns nil if pc could not be expanded.
// Preconditions: cgoSymbolizerAvailable returns true.
function expand_cgo_frames(pc: uintptr) -> [Frame] {
    let mutable arg = CgoSymbolizerArg { pc: pc }
    call_cgo_symbolizer(&arg)
    if arg.file == nil and arg.func_name == nil {
        return nil
    }
    let mutable frames: [Frame] = nil
    loop {
        frames = frames.appending(Frame {
            pc: pc,
            func: nil,
            function: gostring(arg.func_name),
            file: gostring(arg.file),
            line: arg.lineno as integer,
            entry: arg.entry,
        })
        if arg.more == 0 {
            break
        }
        call_cgo_symbolizer(&arg)
    }
    arg.pc = 0
    call_cgo_symbolizer(&arg)
    return frames
}

// A Func represents a Go function in the running binary.
export struct Func {
    opaque: struct {},
}

function (f: &Func).raw() -> &Func_inner {
    return f as unsafe::Pointer as &Func_inner
}

function (mutable f: &Func).func_info() -> FuncInfo {
    return f.raw().func_info()
}

function (f: &Func_inner).func_info() -> FuncInfo {
    let ptr = f as unsafe::Pointer as uintptr
    let mutable mod: &Moduledata = nil
    {
        let mutable datap = &firstmoduledata
        while datap != nil {
            if datap.pclntable.length() == 0 {
                datap = datap.next
                continue
            }
            let base = (&datap.pclntable[0]) as unsafe::Pointer as uintptr
            if base <= ptr and ptr < base + (datap.pclntable.length() as uintptr) {
                mod = datap
                break
            }
            datap = datap.next
        }
    }
    return FuncInfo { func_field: f, datap: mod }
}

// PcHeader holds data used by the pclntab lookups.
struct PcHeader {
    magic: abi::PCLnTabMagic,
    pad1: uint8,
    pad2: uint8,
    min_lc: uint8,
    ptr_size: uint8,
    nfunc: integer,
    nfiles: uint,
    _uintptr: uintptr,
    funcname_offset: uintptr,
    cu_offset: uintptr,
    filetab_offset: uintptr,
    pctab_offset: uintptr,
    pcln_offset: uintptr,
}

// Moduledata records information about the layout of the executable
// image. It is written by the linker. Any changes here must be
// matched changes to the code in cmd/link/internal/ld/symtab.go:symtab.
// moduledata is stored in statically allocated non-pointer memory;
// none of the pointers here are visible to the garbage collector.
struct Moduledata {
    export not_in_heap: sys::NotInHeap,
    pc_header: &PcHeader,
    funcnametab: [byte],
    cutab: [uint32],
    filetab: [byte],
    pctab: [byte],
    pclntable: [byte],
    ftab: [Functab],
    findfunctab: uintptr,
    minpc: uintptr,
    maxpc: uintptr,
    text: uintptr,
    etext: uintptr,
    noptrdata: uintptr,
    enoptrdata: uintptr,
    data: uintptr,
    edata: uintptr,
    bss: uintptr,
    ebss: uintptr,
    noptrbss: uintptr,
    enoptrbss: uintptr,
    covctrs: uintptr,
    ecovctrs: uintptr,
    end: uintptr,
    gcdata: uintptr,
    gcbss: uintptr,
    types: uintptr,
    typedesclen: uintptr,
    etypes: uintptr,
    itaboffset: uintptr,
    itabsize: uintptr,
    rodata: uintptr,
    gofunc: uintptr,
    epclntab: uintptr,
    textsectmap: [Textsect],
    ptab: [PtabEntry],
    pluginpath: string,
    pkghashes: [Modulehash],
    inittasks: [&InitTask],
    modulename: string,
    modulehashes: [Modulehash],
    hasmain: uint8,
    bad: boolean,
    gcdatamask: Bitvector,
    gcbssmask: Bitvector,
    typemap: {&Type: &Type},
    next: &Moduledata,
}

// A modulehash is used to compare the ABI of a new module or a
// package in a new module with the loaded program.
// For each shared library a module links against, the linker creates an entry in the
// moduledata.modulehashes slice containing the name of the module, the abi hash seen
// at link time and a pointer to the runtime abi hash. These are checked in
// moduledataverify1 below.
// For each loaded plugin, the pkghashes slice has a modulehash of the
// newly loaded package that can be used to check the plugin's version of
// a package against any previously loaded version of the package.
// This is done in plugin.lastmoduleinit.
struct Modulehash {
    modulename: string,
    linktimehash: string,
    runtimehash: &string,
}

//go:linkname pinned_typemaps runtime.pinnedTypemaps
// pinned_typemaps are the map`&Type`*_type from the moduledata objects.
// These typemap objects are allocated at run time on the heap, but the
// only direct reference to them is in the moduledata, created by the
// linker and marked SNOPTRDATA so it is ignored by the GC.
// To make sure the map isn't collected, we keep a second reference here.
let mutable pinned_typemaps: [{&Type: &Type}]

//go:linkname aix_static_data_base runtime.aixStaticDataBase
// aix_static_data_base (used only on AIX) holds the unrelocated address
// of the data section, set by the linker.
// On AIX, an R_ADDR relocation from an RODATA symbol to a DATA symbol
// does not work, as the dynamic loader can change the address of the
// data section, and it is not possible to apply a dynamic relocation
// to RODATA. In order to get the correct address, we need to apply
// the delta between unrelocated and relocated data section addresses.
// aixStaticDataBase is the unrelocated address, and moduledata.data is
// the relocated one.
let mutable aix_static_data_base: uintptr

let mutable firstmoduledata: Moduledata

// lastmoduledatap should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issues/67401.
// See go.dev/issues/71672.
//go:linkname lastmoduledatap runtime.lastmoduledatap
let mutable lastmoduledatap: &Moduledata

//go:linkname modules_slice runtime.modulesSlice
let mutable modules_slice: &[&Moduledata]

//go:linkname active_modules runtime.activeModules
// active_modules returns a slice of active modules.
// A module is active once its gcdatamask and gcbssmask have been
// assembled and it is usable by the GC.
// This is nosplit/nowritebarrier because it is called by the
// cgo pointer checking code.
//go:nosplit
//go:nowritebarrier
function active_modules() -> [&Moduledata] {
    let p = atomic::loadp((&modules_slice) as unsafe::Pointer) as &[&Moduledata]
    if p == nil {
        return nil
    }
    return *p
}

// modulesinit creates the active modules slice out of all loaded modules.
// When a module is first loaded by the dynamic linker, an .init_array
// function (written by cmd/link) is invoked to call addmoduledata,
// appending to the module to the linked list that starts with
// firstmoduledata.
// There are two times this can happen in the lifecycle of a Go
// program. First, if compiled with -linkshared, a number of modules
// built with -buildmode=shared can be loaded at program initialization.
// Second, a Go program can load a module while running that was built
// with -buildmode=plugin.
// After loading, this function is called which initializes the
// moduledata so it is usable by the GC and creates a new activeModules
// list.
// Only one task may call modulesinit at a time.
function modulesinit() {
    let mutable modules = &([&Moduledata])::zero()
    {
        let mutable md = &firstmoduledata
        while md != nil {
            if md.bad {
                md = md.next
                continue
            }
            *modules = (*modules).appending(md)
            if md.gcdatamask == Bitvector {} {
                let scan_data_size = md.edata - md.data
                md.gcdatamask = prog_to_pointer_mask(md.gcdata as unsafe::Pointer as &byte, scan_data_size)
                let scan_bss_size = md.ebss - md.bss
                md.gcbssmask = prog_to_pointer_mask(md.gcbss as unsafe::Pointer as &byte, scan_bss_size)
                gc_controller.add_globals((scan_data_size + scan_bss_size) as int64)
            }
            md = md.next
        }
    }
    for (i, md) in *modules {
        if md.hasmain != 0 {
            (*modules)[0] = md
            (*modules)[i] = &firstmoduledata
            break
        }
    }
    atomicstorep((&modules_slice) as unsafe::Pointer, modules as unsafe::Pointer)
}

struct Functab {
    entryoff: uint32,
    funcoff: uint32,
}

struct Textsect {
    vaddr: uintptr,
    end: uintptr,
    baseaddr: uintptr,
}

// Findfuncbucket is an array of these structures.
// Each bucket represents 4096 bytes of the text segment.
// Each subbucket represents 256 bytes of the text segment.
// To find a function given a pc, locate the bucket and subbucket for
// that pc. Add together the idx and subbucket value to obtain a
// function index. Then scan the functab array starting at that
// index to find the target function.
// This table uses 20 bytes for every 4096 bytes of code, or ~0.5% overhead.
struct Findfuncbucket {
    idx: uint32,
    subbuckets: [byte; 16],
}

function moduledataverify() {
    {
        let mutable datap = &firstmoduledata
        while datap != nil {
            moduledataverify1(datap)
            datap = datap.next
        }
    }
}

const DEBUG_PCLN = false

// moduledataverify1 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issues/67401.
// See go.dev/issues/71672.
//go:linkname moduledataverify1 runtime.moduledataverify1
function moduledataverify1(mutable datap: &Moduledata) {
    let hdr = datap.pc_header
    if hdr.magic != abi::CURRENT_PC_LN_TAB_MAGIC or hdr.pad1 != 0 or hdr.pad2 != 0 or hdr.min_lc != sys::PC_QUANTUM or hdr.ptr_size != goarch::PTR_SIZE {
        println("runtime: pcHeader: magic=", hdr.magic as Hex, "pad1=", hdr.pad1, "pad2=", hdr.pad2, "minLC=", hdr.min_lc, "ptrSize=", hdr.ptr_size, "pluginpath=", datap.pluginpath)
        throw("invalid function symbol table")
    }
    let nftab = datap.ftab.length() - 1
    {
        let mutable i = 0
        while i < nftab {
            if datap.ftab[i].entryoff > datap.ftab[i + 1].entryoff {
                let f1 = FuncInfo { func_field: (&datap.pclntable[datap.ftab[i].funcoff]) as unsafe::Pointer as &Func_inner, datap: datap }
                let f2 = FuncInfo { func_field: (&datap.pclntable[datap.ftab[i + 1].funcoff]) as unsafe::Pointer as &Func_inner, datap: datap }
                let mutable f2name = "end"
                if i + 1 < nftab {
                    f2name = funcname(f2)
                }
                println("function symbol table not sorted by PC offset:", datap.ftab[i].entryoff as Hex, funcname(f1), ">", datap.ftab[i + 1].entryoff as Hex, f2name, ", plugin:", datap.pluginpath)
                {
                    let mutable j = 0
                    while j <= i {
                        println("\t", datap.ftab[j].entryoff as Hex, funcname(FuncInfo { func_field: (&datap.pclntable[datap.ftab[j].funcoff]) as unsafe::Pointer as &Func_inner, datap: datap }))
                        j += 1
                    }
                }
                if GOOS == "aix" and isarchive {
                    println("-Wl,-bnoobjreorder is mandatory on aix/ppc64 with c-archive")
                }
                throw("invalid runtime symbol table")
            }
            i += 1
        }
    }
    let min = datap.text_addr(datap.ftab[0].entryoff)
    let max = datap.text_addr(datap.ftab[nftab].entryoff)
    let minpc = datap.minpc
    let mutable maxpc = datap.maxpc
    if GOARCH == "wasm" {
        maxpc = align_up(maxpc, 1 << 16)
    }
    if minpc != min or maxpc != max {
        println("minpc=", minpc as Hex, "min=", min as Hex, "maxpc=", maxpc as Hex, "max=", max as Hex)
        throw("minpc or maxpc invalid")
    }
    for modulehash in datap.modulehashes {
        if modulehash.linktimehash != *modulehash.runtimehash {
            println("abi mismatch detected between", datap.modulename, "and", modulehash.modulename)
            throw("abi mismatch")
        }
    }
}

// Moduledata.text_addr returns md.text + off, with special handling for multiple text sections.
// off is a (virtual) offset computed at internal linking time,
// before the external linker adjusts the sections' base addresses.
// The text, or instruction stream is generated as one large buffer.
// The off (offset) for a function is its offset within this buffer.
// If the total text size gets too large, there can be issues on platforms like ppc64
// if the target of calls are too far for the call instruction.
// To resolve the large text issue, the text is split into multiple text sections
// to allow the linker to generate long calls when necessary.
// When this happens, the vaddr for each text section is set to its offset within the text.
// Each function's offset is compared against the section vaddrs and ends to determine the containing section.
// Then the section relative offset is added to the section's
// relocated baseaddr to compute the function address.
// It is nosplit because it is part of the findfunc implementation.
//go:nosplit
function (md: &Moduledata).text_addr(off32: uint32) -> uintptr {
    let off = off32 as uintptr
    let mutable res = md.text + off
    if md.textsectmap.length() > 1 {
        for (i, sect) in md.textsectmap {
            if (off >= sect.vaddr and off < sect.end) or (i == md.textsectmap.length() - 1 and off == sect.end) {
                res = sect.baseaddr + off - sect.vaddr
                break
            }
        }
        if res > md.etext and GOARCH != "wasm" {
            println("runtime: textAddr", res as Hex, "out of range", md.text as Hex, "-", md.etext as Hex)
            throw("runtime: text offset out of range")
        }
    }
    if GOARCH == "wasm" {
        res <<= 16
    }
    return res
}

// Moduledata.text_off is the opposite of textAddr. It converts a PC to a (virtual) offset
// to md.text, and returns if the PC is in any Go text section.
// It is nosplit because it is part of the findfunc implementation.
//go:nosplit
function (md: &Moduledata).text_off(pc: uintptr) -> (uint32, boolean) {
    let mutable off = pc - md.text
    if GOARCH == "wasm" {
        off >>= 16
    }
    let mutable res = off as uint32
    if md.textsectmap.length() > 1 {
        if GOARCH == "wasm" {
            fatal("unexpected multiple text sections on Wasm")
        }
        for (i, sect) in md.textsectmap {
            if sect.baseaddr > pc {
                return (0, false)
            }
            let mutable end = sect.baseaddr + sect.end - sect.vaddr
            if i == md.textsectmap.length() - 1 {
                end += 1
            }
            if pc < end {
                res = (pc - sect.baseaddr + sect.vaddr) as uint32
                break
            }
        }
    }
    return (res, true)
}

// Moduledata.func_name returns the string at nameOff in the function name table.
function (mutable md: &Moduledata).func_name(name_off: int32) -> string {
    if name_off == 0 {
        return ""
    }
    return gostringnocopy(&md.funcnametab[name_off])
}

// func_for_pc returns a *`Func` describing the function that contains the
// given program counter address, or else nil.
// If pc represents multiple functions because of inlining, it returns
// the *Func describing the innermost function, but with an entry of
// the outermost function.
export function func_for_pc(pc: uintptr) -> &Func {
    let f = findfunc(pc)
    if not f.valid() {
        return nil
    }
    let (mutable u, uf) = new_inline_unwinder(f, pc)
    if not u.is_inlined(uf) {
        return f.func()
    }
    let sf = u.src_func(uf)
    let (file, line) = u.file_line(uf)
    let fi = &Funcinl {
        ones: ~(0 as uint32),
        entry: f.entry(),
        name: sf.name(),
        file: file,
        line: line as int32,
        start_line: sf.start_line,
    }
    return fi as unsafe::Pointer as &Func
}

// Func.name returns the name of the function.
export function (mutable f: &Func).name() -> string {
    if f == nil {
        return ""
    }
    let mutable fn = f.raw()
    if fn.is_inlined() {
        let fi = fn as unsafe::Pointer as &Funcinl
        return func_name_for_print(fi.name)
    }
    return func_name_for_print(funcname(f.func_info()))
}

// Func.entry returns the entry address of the function.
export function (mutable f: &Func).entry() -> uintptr {
    let mutable fn = f.raw()
    if fn.is_inlined() {
        let fi = fn as unsafe::Pointer as &Funcinl
        return fi.entry
    }
    return fn.func_info().entry()
}

// Func.file_line returns the file name and line number of the
// source code corresponding to the program counter pc.
// The result will not be accurate if pc is not a program
// counter within f.
export function (mutable f: &Func).file_line(pc: uintptr) -> (string, integer) {
    let mutable file: string = ""
    let mutable fn = f.raw()
    if fn.is_inlined() {
        let fi = fn as unsafe::Pointer as &Funcinl
        return (fi.file, fi.line as integer)
    }
    let mutable line32: int32 = 0
    (file, line32) = funcline1(f.func_info(), pc, false)
    return (file, line32 as integer)
}

// Func.start_line returns the starting line number of the function. i.e., the line
// number of the func keyword.
function (mutable f: &Func).start_line() -> int32 {
    let mutable fn = f.raw()
    if fn.is_inlined() {
        let fi = fn as unsafe::Pointer as &Funcinl
        return fi.start_line
    }
    return fn.func_info().func_field.start_line
}

// findmoduledatap looks up the moduledata for a PC.
// It is nosplit because it's part of the isgoexception
// implementation.
//go:nosplit
function findmoduledatap(pc: uintptr) -> &Moduledata {
    {
        let mutable datap = &firstmoduledata
        while datap != nil {
            if datap.minpc <= pc and pc < datap.maxpc {
                return datap
            }
            datap = datap.next
        }
    }
    return nil
}

struct FuncInfo {
    export func_field: &Func_inner,
    datap: &Moduledata,
}

function (self_recv: FuncInfo).func_info() -> FuncInfo {
    return self_recv.func_field.func_info()
}

function (self_recv: FuncInfo).is_inlined() -> boolean {
    return self_recv.func_field.is_inlined()
}

function (f: FuncInfo).valid() -> boolean {
    return f.func_field != nil
}

function (f: FuncInfo).func() -> &Func {
    return f.func_field as unsafe::Pointer as &Func
}

// Func.is_inlined reports whether f should be re-interpreted as a *funcinl.
function (f: &Func_inner).is_inlined() -> boolean {
    return f.entry_off == ~(0 as uint32)
}

// FuncInfo.entry returns the entry PC for f.
// entry should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/phuslu/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
function (mutable f: FuncInfo).entry() -> uintptr {
    return f.datap.text_addr(f.func_field.entry_off)
}

//go:linkname bad_func_info_entry runtime.funcInfo.entry
extern function bad_func_info_entry(_: FuncInfo) -> uintptr

// findfunc looks up function metadata for a PC.
// It is nosplit because it's part of the isgoexception
// implementation.
// findfunc should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/phuslu/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:nosplit
//go:linkname findfunc runtime.findfunc
function findfunc(pc: uintptr) -> FuncInfo {
    let mutable datap = findmoduledatap(pc)
    if datap == nil {
        return FuncInfo {}
    }
    const NSUB = Findfuncbucket {}.subbuckets.length() as uintptr
    let (pc_off, ok) = datap.text_off(pc)
    if not ok {
        return FuncInfo {}
    }
    let mutable x = (pc_off as uintptr) + datap.text - datap.minpc
    if GOARCH == "wasm" {
        x = ((pc_off as uintptr) << 16) + datap.text - datap.minpc
    }
    let b = x / abi::FUNC_TAB_BUCKET_SIZE
    let i = x % abi::FUNC_TAB_BUCKET_SIZE / (abi::FUNC_TAB_BUCKET_SIZE / NSUB)
    let ffb = add(datap.findfunctab as unsafe::Pointer, b * unsafe::sizeof(Findfuncbucket {})) as &Findfuncbucket
    let mutable idx = ffb.idx + (ffb.subbuckets[i] as uint32)
    while datap.ftab[idx + 1].entryoff <= pc_off {
        idx += 1
    }
    let funcoff = datap.ftab[idx].funcoff
    return FuncInfo { func_field: (&datap.pclntable[funcoff]) as unsafe::Pointer as &Func_inner, datap: datap }
}

// A srcFunc represents a logical function in the source code. This may
// correspond to an actual symbol in the binary text, or it may correspond to a
// source function that has been inlined.
struct SrcFunc {
    datap: &Moduledata,
    name_off: int32,
    start_line: int32,
    func_id: abi::FuncID,
}

function (f: FuncInfo).src_func() -> SrcFunc {
    if not f.valid() {
        return SrcFunc {}
    }
    return SrcFunc {
        datap: f.datap,
        name_off: f.func_field.name_off,
        start_line: f.func_field.start_line,
        func_id: f.func_field.func_id,
    }
}

// SrcFunc.name should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/phuslu/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
function (mutable s: SrcFunc).name() -> string {
    if s.datap == nil {
        return ""
    }
    return s.datap.func_name(s.name_off)
}

//go:linkname bad_src_func_name runtime.srcFunc.name
extern function bad_src_func_name(_: SrcFunc) -> string

struct PcvalueCache {
    entries: [[PcvalueCacheEnt; 8]; 2],
    in_use: integer,
}

struct PcvalueCacheEnt {
    targetpc: uintptr,
    off: uint32,
    val: int32,
    val_pc: uintptr,
}

//go:linkname pcvalue_cache_key runtime.pcvalueCacheKey
// pcvalue_cache_key returns the outermost index in a pcvalueCache to use for targetpc.
// It must be very cheap to calculate.
// For now, align to goarch.PtrSize and reduce mod the number of entries.
// In practice, this appears to be fairly randomly and evenly distributed.
function pcvalue_cache_key(targetpc: uintptr) -> uintptr {
    return targetpc / goarch::PTR_SIZE % (PcvalueCache {}.entries.length() as uintptr)
}

// Returns the PCData value, and the PC where this value starts.
function pcvalue(f: FuncInfo, off: uint32, targetpc: uintptr, strict: boolean) -> (int32, uintptr) {
    // If true, when we get a cache hit, still look up the data and make sure it
    // matches the cached contents.
    const DEBUG_CHECK_CACHE = false
    // If true, skip checking the cache entirely.
    const SKIP_CACHE = false
    if off == 0 {
        return (-1, 0)
    }
    let mutable check_val: int32 = 0
    let mutable check_pc: uintptr = 0
    let ck = pcvalue_cache_key(targetpc)
    if not SKIP_CACHE {
        let mutable mp = acquirem()
        let mutable cache = &mp.pcvalue_cache
        cache.in_use += 1
        if cache.in_use == 1 {
            for i in 0..<cache.entries[ck].length() {
                let ent = &cache.entries[ck][i]
                if ent.off == off and ent.targetpc == targetpc {
                    let val = ent.val
                    let pc = ent.val_pc
                    if DEBUG_CHECK_CACHE {
                        (check_val, check_pc) = (ent.val, ent.val_pc)
                        break
                    } else {
                        cache.in_use -= 1
                        releasem(mp)
                        return (val, pc)
                    }
                }
            }
        } else if DEBUG_CHECK_CACHE and (cache.in_use < 1 or cache.in_use > 2) {
            throw("cache.inUse out of range")
        }
        cache.in_use -= 1
        releasem(mp)
    }
    if not f.valid() {
        if strict and panicking.load() == 0 {
            println("runtime: no module data for", f.entry() as Hex)
            throw("no module data")
        }
        return (-1, 0)
    }
    let datap = f.datap
    let mutable p = datap.pctab[off..]
    let mutable pc = f.entry()
    let mutable prevpc = pc
    let mutable val = (-1) as int32
    loop {
        let mutable ok: boolean = false
        (p, ok) = step(p, &pc, &val, pc == f.entry())
        if not ok {
            break
        }
        if targetpc < pc {
            if DEBUG_CHECK_CACHE and check_pc != 0 {
                if check_val != val or check_pc != prevpc {
                    print("runtime: table value ", val, "@", prevpc, " != cache value ", check_val, "@", check_pc, " at PC ", targetpc, " off ", off, "\n")
                    throw("bad pcvalue cache")
                }
            } else {
                let mutable mp = acquirem()
                let mutable cache = &mp.pcvalue_cache
                cache.in_use += 1
                if cache.in_use == 1 {
                    let mutable e = &cache.entries[ck]
                    let ci = cheaprandn(cache.entries[ck].length() as uint32)
                    e[ci] = e[0]
                    e[0] = PcvalueCacheEnt { targetpc: targetpc, off: off, val: val, val_pc: prevpc }
                }
                cache.in_use -= 1
                releasem(mp)
            }
            return (val, prevpc)
        }
        prevpc = pc
    }
    if panicking.load() != 0 or not strict {
        return (-1, 0)
    }
    print("runtime: invalid pc-encoded table f=", funcname(f), " pc=", pc as Hex, " targetpc=", targetpc as Hex, " tab=", p, "\n")
    p = datap.pctab[off..]
    pc = f.entry()
    val = -1
    loop {
        let mutable ok: boolean = false
        (p, ok) = step(p, &pc, &val, pc == f.entry())
        if not ok {
            break
        }
        print("\tvalue=", val, " until pc=", pc as Hex, "\n")
    }
    throw("invalid runtime symbol table")
    return (-1, 0)
}

function funcname(mutable f: FuncInfo) -> string {
    if not f.valid() {
        return ""
    }
    return f.datap.func_name(f.func_field.name_off)
}

function funcpkgpath(f: FuncInfo) -> string {
    let name = func_name_for_print(funcname(f))
    let mutable i = name.length() - 1
    while i > 0 {
        if name[i] == '/' {
            break
        }
        i -= 1
    }
    while i < name.length() {
        if name[i] == '.' {
            break
        }
        i += 1
    }
    return name[..<i]
}

function funcfile(f: FuncInfo, fileno: int32) -> string {
    let mutable datap = f.datap
    if not f.valid() {
        return "?"
    }
    {
        let fileoff = datap.cutab[f.func_field.cu_offset + (fileno as uint32)]
        if fileoff != ~(0 as uint32) {
            return gostringnocopy(&datap.filetab[fileoff])
        }
    }
    return "?"
}

// funcline1 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/phuslu/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname funcline1 runtime.funcline1
function funcline1(f: FuncInfo, targetpc: uintptr, strict: boolean) -> (string, int32) {
    let mutable file: string = ""
    let mutable line: int32 = 0
    let datap = f.datap
    if not f.valid() {
        return ("?", 0)
    }
    let (fileno, _) = pcvalue(f, f.func_field.pcfile, targetpc, strict)
    (line, _) = pcvalue(f, f.func_field.pcln, targetpc, strict)
    if fileno == -1 or line == -1 or fileno as integer >= datap.filetab.length() {
        return ("?", 0)
    }
    file = funcfile(f, fileno)
    return (file, line)
}

function funcline(f: FuncInfo, targetpc: uintptr) -> (string, int32) {
    return funcline1(f, targetpc, true)
}

function funcspdelta(f: FuncInfo, targetpc: uintptr) -> int32 {
    let (x, _) = pcvalue(f, f.func_field.pcsp, targetpc, true)
    if DEBUG_PCLN and x & (goarch::PTR_SIZE - 1) != 0 {
        print("invalid spdelta ", funcname(f), " ", f.entry() as Hex, " ", targetpc as Hex, " ", f.func_field.pcsp as Hex, " ", x, "\n")
        throw("bad spdelta")
    }
    return x
}

//go:linkname func_max_sp_delta runtime.funcMaxSPDelta
// func_max_sp_delta returns the maximum spdelta at any point in f.
function func_max_sp_delta(f: FuncInfo) -> int32 {
    let datap = f.datap
    let mutable p = datap.pctab[f.func_field.pcsp..]
    let mutable pc = f.entry()
    let mutable val = (-1) as int32
    let mutable most = 0 as int32
    loop {
        let mutable ok: boolean = false
        (p, ok) = step(p, &pc, &val, pc == f.entry())
        if not ok {
            return most
        }
        most = max(most, val)
    }
}

function pcdatastart(mutable f: FuncInfo, table: uint32) -> uint32 {
    return *(add((&f.func_field.nfuncdata) as unsafe::Pointer, unsafe::sizeof(f.func_field.nfuncdata) + (table as uintptr) * 4) as &uint32)
}

function pcdatavalue(f: FuncInfo, table: uint32, targetpc: uintptr) -> int32 {
    if table >= f.func_field.npcdata {
        return -1
    }
    let (r, _) = pcvalue(f, pcdatastart(f, table), targetpc, true)
    return r
}

function pcdatavalue1(f: FuncInfo, table: uint32, targetpc: uintptr, strict: boolean) -> int32 {
    if table >= f.func_field.npcdata {
        return -1
    }
    let (r, _) = pcvalue(f, pcdatastart(f, table), targetpc, strict)
    return r
}

// Like pcdatavalue, but also return the start PC of this PCData value.
function pcdatavalue2(f: FuncInfo, table: uint32, targetpc: uintptr) -> (int32, uintptr) {
    if table >= f.func_field.npcdata {
        return (-1, 0)
    }
    return pcvalue(f, pcdatastart(f, table), targetpc, true)
}

// funcdata returns a pointer to the ith funcdata for f.
// funcdata should be kept in sync with cmd/link:writeFuncs.
function funcdata(mutable f: FuncInfo, i: uint8) -> unsafe::Pointer {
    if i < 0 or i >= f.func_field.nfuncdata {
        return nil
    }
    let base = f.datap.gofunc
    let p = ((&f.func_field.nfuncdata) as unsafe::Pointer as uintptr) + unsafe::sizeof(f.func_field.nfuncdata) + (f.func_field.npcdata as uintptr) * 4 + (i as uintptr) * 4
    let off = *(p as unsafe::Pointer as &uint32)
    let mutable mask: uintptr = 0
    if off == ~(0 as uint32) {
        mask = 1
    }
    mask -= 1
    let raw = base + (off as uintptr)
    return (raw & mask) as unsafe::Pointer
}

// step advances to the next pc, value pair in the encoded table.
function step(mutable p: [byte], mutable pc: &uintptr, mutable val: &int32, first: boolean) -> ([byte], boolean) {
    let mutable uvdelta = p[0] as uint32
    if uvdelta == 0 and not first {
        return (nil, false)
    }
    let mutable n = 1 as uint32
    if uvdelta & 0x80 != 0 {
        (n, uvdelta) = readvarint(p)
    }
    *val += (-(uvdelta & 1) ^ (uvdelta >> 1)) as int32
    p = p[n..]
    let mutable pcdelta = p[0] as uint32
    n = 1
    if pcdelta & 0x80 != 0 {
        (n, pcdelta) = readvarint(p)
    }
    p = p[n..]
    *pc += (pcdelta * sys::PC_QUANTUM) as uintptr
    return (p, true)
}

// readvarint reads a varint from p.
function readvarint(p: [byte]) -> (uint32, uint32) {
    let mutable v: uint32 = 0
    let mutable shift: uint32 = 0
    let mutable n: uint32 = 0
    loop {
        let b = p[n]
        n += 1
        v |= ((b & 0x7F) as uint32) << (shift & 31)
        if b & 0x80 == 0 {
            break
        }
        shift += 7
    }
    return (n, v)
}

struct Stackmap {
    n: int32,
    nbit: int32,
    bytedata: [byte; 1],
}

//go:nowritebarrier
function stackmapdata(mutable stkmap: &Stackmap, n: int32) -> Bitvector {
    if STACK_DEBUG > 0 and (n < 0 or n >= stkmap.n) {
        throw("stackmapdata: index out of range")
    }
    return Bitvector { n: stkmap.nbit, bytedata: addb(&stkmap.bytedata[0], (n * ((stkmap.nbit + 7) >> 3)) as uintptr) }
}

//go:linkname func_for_pc runtime.FuncForPC
