// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/stkframe.go
module runtime

import internal.abi
import internal.goarch
import internal.runtime.sys
import unsafe

// A stkframe holds information about a single physical stack frame.
struct Stkframe {
    fn: FuncInfo,
    pc: uintptr,
    continpc: uintptr,
    lr: uintptr,
    sp: uintptr,
    fp: uintptr,
    varp: uintptr,
    argp: uintptr,
}

// ReflectMethodValue is a partial duplicate of reflect.makeFuncImpl
// and reflect.methodValue.
struct ReflectMethodValue {
    fn: uintptr,
    stack: &Bitvector,
    arg_len: uintptr,
}

// Stkframe.arg_bytes returns the argument frame size for a call to frame.fn.
function (mutable frame: &Stkframe).arg_bytes() -> uintptr {
    if frame.fn.func_field.args != abi::ARGS_SIZE_UNKNOWN {
        return frame.fn.func_field.args as uintptr
    }
    let (arg_map, _) = frame.arg_map_internal()
    return (arg_map.n as uintptr) * goarch::PTR_SIZE
}

// Stkframe.arg_map_internal is used internally by stkframe to fetch special
// argument maps.
// argMap.n is always populated with the size of the argument map.
// argMap.bytedata is only populated for dynamic argument maps (used
// by reflect). If the caller requires the argument map, it should use
// this if non-nil, and otherwise fetch the argument map using the
// current PC.
// hasReflectStackObj indicates that this frame also has a reflect
// function stack object, which the caller must synthesize.
function (frame: &Stkframe).arg_map_internal() -> (Bitvector, boolean) {
    let mutable arg_map = Bitvector {}
    let mutable has_reflect_stack_obj: boolean = false
    let f = frame.fn
    if f.func_field.args != abi::ARGS_SIZE_UNKNOWN {
        arg_map.n = f.func_field.args / goarch::PTR_SIZE
        return (arg_map, has_reflect_stack_obj)
    }
    when funcname(f) is {
        "reflect.makeFuncStub" | "reflect.methodValueCall" => {
            let arg0 = frame.sp + sys::MIN_FRAME_SIZE
            let mutable min_sp = frame.fp
            if not USES_LR {
                min_sp -= goarch::PTR_SIZE
            }
            if arg0 >= min_sp {
                if frame.pc != f.entry() {
                    print("runtime: confused by ", funcname(f), ": no frame (sp=", frame.sp as Hex, " fp=", frame.fp as Hex, ") at entry+", (frame.pc - f.entry()) as Hex, "\n")
                    throw("reflect mismatch")
                }
                return (Bitvector {}, false)
            }
            has_reflect_stack_obj = true
            let mv = *(arg0 as unsafe::Pointer as &&ReflectMethodValue)
            let ret_valid = *((arg0 + 4 * goarch::PTR_SIZE) as unsafe::Pointer as &boolean)
            if mv.fn != f.entry() {
                print("runtime: confused by ", funcname(f), "\n")
                throw("reflect mismatch")
            }
            arg_map = *mv.stack
            if not ret_valid {
                let n = ((mv.arg_len & ~((goarch::PTR_SIZE - 1) as uintptr)) / goarch::PTR_SIZE) as int32
                if n < arg_map.n {
                    arg_map.n = n
                }
            }
        }
    }
    return (arg_map, has_reflect_stack_obj)
}

// Stkframe.get_stack_map returns the locals and arguments live pointer maps, and
// stack object list for frame.
function (mutable frame: &Stkframe).get_stack_map(debug: boolean) -> (Bitvector, Bitvector, [StackObjectRecord]) {
    let mutable locals = Bitvector {}
    let mutable args = Bitvector {}
    let mutable objs: [StackObjectRecord] = nil
    let mutable targetpc = frame.continpc
    if targetpc == 0 {
        return (locals, args, objs)
    }
    let f = frame.fn
    let mutable pcdata = (-1) as int32
    if targetpc != f.entry() {
        targetpc -= 1
        pcdata = pcdatavalue(f, abi::PCDATA_STACK_MAP_INDEX, targetpc)
    }
    if pcdata == -1 {
        pcdata = 0
    }
    let size = frame.varp - frame.sp
    let mutable minsize: uintptr = 0
    when goarch::ARCH_FAMILY is {
        goarch::ARM64 => {
            minsize = sys::STACK_ALIGN
        }
        _ => {
            minsize = sys::MIN_FRAME_SIZE
        }
    }
    if size > minsize {
        let stackid = pcdata
        let stkmap = funcdata(f, abi::FUNCDATA_LOCALS_POINTER_MAPS) as &Stackmap
        if stkmap == nil or stkmap.n <= 0 {
            print("runtime: frame ", funcname(f), " untyped locals ", (frame.varp - size) as Hex, "+", size as Hex, "\n")
            throw("missing stackmap")
        }
        if stkmap.nbit > 0 {
            if stackid < 0 or stackid >= stkmap.n {
                print("runtime: pcdata is ", stackid, " and ", stkmap.n, " locals stack map entries for ", funcname(f), " (targetpc=", targetpc as Hex, ")\n")
                throw("bad symbol table")
            }
            locals = stackmapdata(stkmap, stackid)
            if STACK_DEBUG >= 3 and debug {
                print("      locals ", stackid, "/", stkmap.n, " ", locals.n, " words ", locals.bytedata, "\n")
            }
        } else if STACK_DEBUG >= 3 and debug {
            print("      no locals to adjust\n")
        }
    }
    let mutable is_reflect: boolean = false
    (args, is_reflect) = frame.arg_map_internal()
    if args.n > 0 and args.bytedata == nil {
        let stackmap = funcdata(f, abi::FUNCDATA_ARGS_POINTER_MAPS) as &Stackmap
        if stackmap == nil or stackmap.n <= 0 {
            print("runtime: frame ", funcname(f), " untyped args ", frame.argp as Hex, "+", (args.n * goarch::PTR_SIZE) as Hex, "\n")
            throw("missing stackmap")
        }
        if pcdata < 0 or pcdata >= stackmap.n {
            print("runtime: pcdata is ", pcdata, " and ", stackmap.n, " args stack map entries for ", funcname(f), " (targetpc=", targetpc as Hex, ")\n")
            throw("bad symbol table")
        }
        if stackmap.nbit == 0 {
            args.n = 0
        } else {
            args = stackmapdata(stackmap, pcdata)
        }
    }
    if (GOARCH == "amd64" or GOARCH == "arm64" or GOARCH == "loong64" or GOARCH == "ppc64" or GOARCH == "ppc64le" or GOARCH == "riscv64" or GOARCH == "s390x") and unsafe::sizeof(abi::RegArgs {}) > 0 and is_reflect {
        objs = method_value_call_frame_objs[..]
    } else {
        let mutable p = funcdata(f, abi::FUNCDATA_STACK_OBJECTS)
        if p != nil {
            let n = *(p as &uintptr)
            p = add(p, goarch::PTR_SIZE)
            let r0 = noescape(p) as &StackObjectRecord
            objs = unsafe::slice(r0, n as integer)
        }
    }
    return (locals, args, objs)
}

//go:linkname method_value_call_frame_objs runtime.methodValueCallFrameObjs
let mutable method_value_call_frame_objs: [StackObjectRecord; 1]

function stkobjinit() {
    let mutable abi_reg_args_eface: any = abi::RegArgs {}
    let abi_reg_args_type = eface_of(&abi_reg_args_eface).type
    let ptr = (&method_value_call_frame_objs[0]) as unsafe::Pointer as uintptr
    let mutable mod: &Moduledata = nil
    {
        let mutable datap = &firstmoduledata
        while datap != nil {
            if datap.noptrbss <= ptr and ptr < datap.enoptrbss {
                mod = datap
                break
            }
            datap = datap.next
        }
    }
    if mod == nil {
        throw("methodValueCallFrameObjs is not in a module")
    }
    method_value_call_frame_objs[0] = StackObjectRecord {
        off: -(align_up(abi_reg_args_type.size_, 8) as int32),
        size: abi_reg_args_type.size_ as int32,
        ptr_bytes: abi_reg_args_type.ptr_bytes as int32,
        gcdataoff: ((get_gc_mask(abi_reg_args_type) as unsafe::Pointer as uintptr) - mod.rodata) as uint32,
    }
}
