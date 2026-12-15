// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/ssagen/intrinsics.x
module ssagen

import fmt
import internal.abi
import internal.buildcfg
import strings
import unicode
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.ssa
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.sys

let mutable intrinsics: IntrinsicBuilders

// An intrinsicBuilder converts a call node n into an ssa value that
// implements that call as an intrinsic. args is a list of arguments to the func.
type IntrinsicBuilder = (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value

struct IntrinsicKey {
    arch: &sys::Arch,
    pkg: string,
    fn: string,
}

// IntrinsicBuildConfig specifies the config to use for intrinsic building.
struct IntrinsicBuildConfig {
    instrumenting: boolean,
    go386: string,
    goamd64: integer,
    goarm: buildcfg::GoarmFeatures,
    goarm64: buildcfg::Goarm64Features,
    gomips: string,
    gomips64: string,
    goppc64: integer,
    goriscv64: integer,
}

type IntrinsicBuilders = {IntrinsicKey: IntrinsicBuilder}

// IntrinsicBuilders.add adds the intrinsic builder b for pkg.fn for the given architecture.
function (mutable ib: IntrinsicBuilders).add(arch: &sys::Arch, pkg: string, fn: string, b: IntrinsicBuilder) {
    {
        let (_, found) = ib[IntrinsicKey { arch: arch, pkg: pkg, fn: fn }]
        if found {
            panic(fmt::sprintf("intrinsic already exists for %v.%v on %v", pkg, fn, arch.name))
        }
    }
    ib[IntrinsicKey { arch: arch, pkg: pkg, fn: fn }] = b
}

// IntrinsicBuilders.add_for_archs adds the intrinsic builder b for pkg.fn for the given architectures.
function (mutable ib: IntrinsicBuilders).add_for_archs(pkg: string, fn: string, b: IntrinsicBuilder, archs: [&sys::Arch]...) {
    let fn_snake = x_snake_intrinsic_name(fn)
    for arch in archs {
        ib.add(arch, pkg, fn, b)
        if fn_snake != fn {
            {
                let (_, found) = ib[IntrinsicKey { arch: arch, pkg: pkg, fn: fn_snake }]
                if not found {
                    ib[IntrinsicKey { arch: arch, pkg: pkg, fn: fn_snake }] = b
                }
            }
        }
    }
}

// IntrinsicBuilders.add_for_families does the same as addForArchs but operates on architecture families.
function (ib: IntrinsicBuilders).add_for_families(pkg: string, fn: string, b: IntrinsicBuilder, arch_families: [sys::ArchFamily]...) {
    let fn_snake = x_snake_intrinsic_name(fn)
    for arch in sys::archs {
        if arch.in_family(arch_families...) {
            intrinsics.add(arch, pkg, fn, b)
            if fn_snake != fn {
                {
                    let (_, found) = intrinsics[IntrinsicKey { arch: arch, pkg: pkg, fn: fn_snake }]
                    if not found {
                        intrinsics[IntrinsicKey { arch: arch, pkg: pkg, fn: fn_snake }] = b
                    }
                }
            }
        }
    }
}

// IntrinsicBuilders.alias aliases pkg.fn to targetPkg.targetFn for all architectures in archs
// for which targetPkg.targetFn already exists.
function (mutable ib: IntrinsicBuilders).alias(pkg: string, fn: string, target_pkg: string, target_fn: string, archs: [&sys::Arch]...) {
    let mutable aliased = false
    let fn_snake = x_snake_intrinsic_name(fn)
    for arch in archs {
        {
            let b = intrinsics.lookup(arch, target_pkg, target_fn)
            if b != nil {
                intrinsics.add(arch, pkg, fn, b)
                if fn_snake != fn {
                    {
                        let (_, found) = ib[IntrinsicKey { arch: arch, pkg: pkg, fn: fn_snake }]
                        if not found {
                            ib[IntrinsicKey { arch: arch, pkg: pkg, fn: fn_snake }] = b
                        }
                    }
                }
                aliased = true
            }
        }
    }
    if not aliased {
        panic(fmt::sprintf("attempted to alias undefined intrinsic: %s.%s", pkg, fn))
    }
}

function x_snake_intrinsic_name(fn: string) -> string {
    {
        let i = strings::last_index_byte(fn, '.')
        if i >= 0 {
            return fn[..<i + 1] + x_to_snake(fn[i + 1..])
        }
    }
    return x_to_snake(fn)
}

function x_to_snake(name: string) -> string {
    if name == "" or name == "_" {
        return name
    }
    let runes = name as [character]
    let mutable b = strings::Builder {}
    for (i, r) in runes {
        if r == '_' {
            if b.len() > 0 and not strings::has_suffix(b.string(), "_") {
                b.write_rune('_')
            }
            continue
        }
        if unicode::is_upper(r) {
            if i > 0 {
                let prev = runes[i - 1]
                let has_next_lower = i + 1 < runes.length() and unicode::is_lower(runes[i + 1])
                if prev != '_' and (unicode::is_lower(prev) or unicode::is_digit(prev) or (unicode::is_upper(prev) and has_next_lower)) {
                    if not strings::has_suffix(b.string(), "_") {
                        b.write_rune('_')
                    }
                }
            }
            b.write_rune(unicode::to_lower(r))
        } else {
            b.write_rune(r)
        }
    }
    let mutable out = strings::trim(b.string(), "_")
    while strings::contains(out, "__") {
        out = strings::replace_all(out, "__", "_")
    }
    out = strings::replace_all(out, "_na_n_", "_nan_")
    if strings::has_suffix(out, "_na_n") {
        out = strings::trim_suffix(out, "_na_n") + "_nan"
    } else if out == "na_n" {
        out = "nan"
    }
    return out
}

// IntrinsicBuilders.lookup looks up the intrinsic for a pkg.fn on the specified architecture.
function (ib: IntrinsicBuilders).lookup(arch: &sys::Arch, pkg: string, fn: string) -> IntrinsicBuilder {
    return intrinsics[IntrinsicKey { arch: arch, pkg: pkg, fn: fn }]
}

function init_intrinsics(mutable cfg: &IntrinsicBuildConfig) {
    if cfg == nil {
        cfg = &IntrinsicBuildConfig {
            instrumenting: base::flag.cfg.instrumenting,
            go386: buildcfg::go386,
            goamd64: buildcfg::goamd64,
            goarm: buildcfg::goarm,
            goarm64: buildcfg::goarm64,
            gomips: buildcfg::gomips,
            gomips64: buildcfg::gomips64,
            goppc64: buildcfg::goppc64,
            goriscv64: buildcfg::goriscv64,
        }
    }
    intrinsics = IntrinsicBuilders::new()
    let mutable p4: [&sys::Arch] = nil
    let mutable p8: [&sys::Arch] = nil
    let mutable lwatomics: [&sys::Arch] = nil
    for a in sys::archs {
        if a.ptr_size == 4 {
            p4 = p4.appending(a)
        } else {
            p8 = p8.appending(a)
        }
        if a.family != sys::PPC64 {
            lwatomics = lwatomics.appending(a)
        }
    }
    let all = sys::archs[..]
    let add = function(pkg: string, fn: string, b: IntrinsicBuilder, archs: [&sys::Arch]...) {
        intrinsics.add_for_archs(pkg, fn, b, archs...)
    }
    let add_f = function(pkg: string, fn: string, b: IntrinsicBuilder, arch_families: [sys::ArchFamily]...) {
        intrinsics.add_for_families(pkg, fn, b, arch_families...)
    }
    let alias = function(pkg: string, fn: string, pkg2: string, fn2: string, archs: [&sys::Arch]...) {
        intrinsics.alias(pkg, fn, pkg2, fn2, archs...)
    }
    if not cfg.instrumenting {
        add("runtime", "slicebytetostringtmp", function(mutable s: &State_inner, mutable n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value2(ssa::OP_STRING_MAKE, n.type(), args[0], args[1])
        }, all...)
    }
    add_f("internal/runtime/math", "MulUintptr", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if s.config.ptr_size == 4 {
            return s.new_value2(ssa::OP_MUL32UOVER, types::new_tuple(types::types[types::TUINT], types::types[types::TUINT]), args[0], args[1])
        }
        return s.new_value2(ssa::OP_MUL64UOVER, types::new_tuple(types::types[types::TUINT], types::types[types::TUINT]), args[0], args[1])
    }, sys::AMD64, sys::I386, sys::LOONG64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::ARM64)
    add("runtime", "KeepAlive", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let data = s.new_value1(ssa::OP_I_DATA, s.f.config.types.byte_ptr, args[0])
        s.vars[mem_var] = s.new_value2(ssa::OP_KEEP_ALIVE, types::type_mem, data, s.mem())
        return nil
    }, all...)
    add_f("runtime", "publicationBarrier", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value1(ssa::OP_PUB_BARRIER, types::type_mem, s.mem())
        return nil
    }, sys::ARM64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64)
    add("internal/runtime/sys", "GetCallerPC", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value0(ssa::OP_GET_CALLER_PC, s.f.config.types.uintptr)
    }, all...)
    add("internal/runtime/sys", "GetCallerSP", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_GET_CALLER_SP, s.f.config.types.uintptr, s.mem())
    }, all...)
    add("internal/runtime/sys", "GetClosurePtr", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value0(ssa::OP_GET_CLOSURE_PTR, s.f.config.types.uintptr)
    }, all...)
    add_f("internal/runtime/sys", "Bswap32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BSWAP32, types::types[types::TUINT32], args[0])
    }, sys::AMD64, sys::I386, sys::ARM64, sys::ARM, sys::LOONG64, sys::S390_X)
    add_f("internal/runtime/sys", "Bswap64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BSWAP64, types::types[types::TUINT64], args[0])
    }, sys::AMD64, sys::I386, sys::ARM64, sys::ARM, sys::LOONG64, sys::S390_X)
    add_f("runtime", "memequal", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value4(ssa::OP_MEM_EQ, s.f.config.types.bool, args[0], args[1], args[2], s.mem())
    }, sys::ARM64)
    if cfg.goppc64 >= 10 {
        add_f("internal/runtime/sys", "Bswap32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BSWAP32, types::types[types::TUINT32], args[0])
        }, sys::PPC64)
        add_f("internal/runtime/sys", "Bswap64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BSWAP64, types::types[types::TUINT64], args[0])
        }, sys::PPC64)
    }
    if cfg.goriscv64 >= 22 {
        add_f("internal/runtime/sys", "Bswap32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BSWAP32, types::types[types::TUINT32], args[0])
        }, sys::RISCV64)
        add_f("internal/runtime/sys", "Bswap64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BSWAP64, types::types[types::TUINT64], args[0])
        }, sys::RISCV64)
    }
    let make_prefetch_func = function(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            s.vars[mem_var] = s.new_value2(op, types::type_mem, args[0], s.mem())
            return nil
        }
    }
    add_f("internal/runtime/sys", "Prefetch", make_prefetch_func(ssa::OP_PREFETCH_CACHE), sys::AMD64, sys::ARM64, sys::LOONG64, sys::PPC64)
    add_f("internal/runtime/sys", "PrefetchStreamed", make_prefetch_func(ssa::OP_PREFETCH_CACHE_STREAMED), sys::AMD64, sys::ARM64, sys::LOONG64, sys::PPC64)
    // ****** internal/runtime/atomic *******
    type AtomicOpEmitter = (&State_inner, &ir::CallExpr, [&ssa::Value], ssa::Op, types::Kind, boolean) -> unit
    add_f("internal/runtime/atomic", "Load", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value2(ssa::OP_ATOMIC_LOAD32, types::new_tuple(types::types[types::TUINT32], types::type_mem), args[0], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT32], v)
    }, sys::AMD64, sys::ARM64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Load8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value2(ssa::OP_ATOMIC_LOAD8, types::new_tuple(types::types[types::TUINT8], types::type_mem), args[0], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT8], v)
    }, sys::AMD64, sys::ARM64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Load64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value2(ssa::OP_ATOMIC_LOAD64, types::new_tuple(types::types[types::TUINT64], types::type_mem), args[0], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT64], v)
    }, sys::AMD64, sys::ARM64, sys::LOONG64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "LoadAcq", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value2(ssa::OP_ATOMIC_LOAD_ACQ32, types::new_tuple(types::types[types::TUINT32], types::type_mem), args[0], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT32], v)
    }, sys::PPC64)
    add_f("internal/runtime/atomic", "LoadAcq64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value2(ssa::OP_ATOMIC_LOAD_ACQ64, types::new_tuple(types::types[types::TUINT64], types::type_mem), args[0], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT64], v)
    }, sys::PPC64)
    add_f("internal/runtime/atomic", "Loadp", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value2(ssa::OP_ATOMIC_LOAD_PTR, types::new_tuple(s.f.config.types.byte_ptr, types::type_mem), args[0], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, s.f.config.types.byte_ptr, v)
    }, sys::AMD64, sys::ARM64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Store", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_STORE32, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::ARM64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Store8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_STORE8, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::ARM64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Store64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_STORE64, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::ARM64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "StorepNoWB", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_STORE_PTR_NO_WB, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::ARM64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "StoreRel", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_STORE_REL32, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::PPC64)
    add_f("internal/runtime/atomic", "StoreRel64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_STORE_REL64, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::PPC64)
    let make_atomic_store_guarded_intrinsic_loong64 = function(op0: ssa::Op, op1: ssa::Op, typ: types::Kind, emit: AtomicOpEmitter) -> IntrinsicBuilder {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.loong64_has_dbar_hints, s.sb)
            let v = s.load(types::types[types::TBOOL], addr)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            emit(s, n, args, op0, typ, false)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            emit(s, n, args, op1, typ, false)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return nil
        }
    }
    let atomic_store_emitter_loong64 = function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value], op: ssa::Op, typ: types::Kind, need_return: boolean) {
        let v = s.new_value3(op, types::new_tuple(types::types[typ], types::type_mem), args[0], args[1], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        if need_return {
            s.vars[n] = s.new_value1(ssa::OP_SELECT0, types::types[typ], v)
        }
    }
    add_f("internal/runtime/atomic", "Store", make_atomic_store_guarded_intrinsic_loong64(ssa::OP_ATOMIC_STORE32, ssa::OP_ATOMIC_STORE32_VARIANT, types::TUINT8, atomic_store_emitter_loong64), sys::LOONG64)
    add_f("internal/runtime/atomic", "Store64", make_atomic_store_guarded_intrinsic_loong64(ssa::OP_ATOMIC_STORE64, ssa::OP_ATOMIC_STORE64_VARIANT, types::TUINT8, atomic_store_emitter_loong64), sys::LOONG64)
    add_f("internal/runtime/atomic", "Xchg8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_EXCHANGE8, types::new_tuple(types::types[types::TUINT8], types::type_mem), args[0], args[1], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT8], v)
    }, sys::AMD64, sys::PPC64)
    add_f("internal/runtime/atomic", "Xchg", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_EXCHANGE32, types::new_tuple(types::types[types::TUINT32], types::type_mem), args[0], args[1], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT32], v)
    }, sys::AMD64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Xchg64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_EXCHANGE64, types::new_tuple(types::types[types::TUINT64], types::type_mem), args[0], args[1], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT64], v)
    }, sys::AMD64, sys::LOONG64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    let make_atomic_guarded_intrinsic_arm64common = function(op0: ssa::Op, op1: ssa::Op, typ: types::Kind, emit: AtomicOpEmitter, need_return: boolean) -> IntrinsicBuilder {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            if cfg.goarm64.lse {
                emit(s, n, args, op1, typ, need_return)
            } else {
                let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.arm64_has_atomics, s.sb)
                let v = s.load(types::types[types::TBOOL], addr)
                let mutable b = s.end_block()
                b.kind = ssa::BLOCK_IF
                b.set_control(v)
                let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
                let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
                let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
                b.add_edge_to(b_true)
                b.add_edge_to(b_false)
                b.likely = ssa::BRANCH_LIKELY
                s.start_block(b_true)
                emit(s, n, args, op1, typ, need_return)
                s.end_block().add_edge_to(b_end)
                s.start_block(b_false)
                emit(s, n, args, op0, typ, need_return)
                s.end_block().add_edge_to(b_end)
                s.start_block(b_end)
            }
            if need_return {
                return s.variable(n, types::types[typ])
            } else {
                return nil
            }
        }
    }
    let make_atomic_guarded_intrinsic_arm64 = function(op0: ssa::Op, op1: ssa::Op, typ: types::Kind, emit: AtomicOpEmitter) -> IntrinsicBuilder {
        return make_atomic_guarded_intrinsic_arm64common(op0, op1, typ, emit, true)
    }
    let make_atomic_guarded_intrinsic_arm64old = function(op0: ssa::Op, op1: ssa::Op, typ: types::Kind, emit: AtomicOpEmitter) -> IntrinsicBuilder {
        return make_atomic_guarded_intrinsic_arm64common(op0, op1, typ, emit, false)
    }
    let atomic_emitter_arm64 = function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value], op: ssa::Op, typ: types::Kind, need_return: boolean) {
        let v = s.new_value3(op, types::new_tuple(types::types[typ], types::type_mem), args[0], args[1], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        if need_return {
            s.vars[n] = s.new_value1(ssa::OP_SELECT0, types::types[typ], v)
        }
    }
    add_f("internal/runtime/atomic", "Xchg8", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_EXCHANGE8, ssa::OP_ATOMIC_EXCHANGE8_VARIANT, types::TUINT8, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Xchg", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_EXCHANGE32, ssa::OP_ATOMIC_EXCHANGE32_VARIANT, types::TUINT32, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Xchg64", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_EXCHANGE64, ssa::OP_ATOMIC_EXCHANGE64_VARIANT, types::TUINT64, atomic_emitter_arm64), sys::ARM64)
    let make_atomic_xchg8_guarded_intrinsic_loong64 = function(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.loong64_has_lam_bh, s.sb)
            let v = s.load(types::types[types::TBOOL], addr)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            s.vars[n] = s.new_value3(op, types::new_tuple(types::types[types::TUINT8], types::type_mem), args[0], args[1], s.mem())
            s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, s.vars[n])
            s.vars[n] = s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT8], s.vars[n])
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            s.vars[n] = s.call_result(n, CALL_NORMAL)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return s.variable(n, types::types[types::TUINT8])
        }
    }
    add_f("internal/runtime/atomic", "Xchg8", make_atomic_xchg8_guarded_intrinsic_loong64(ssa::OP_ATOMIC_EXCHANGE8_VARIANT), sys::LOONG64)
    add_f("internal/runtime/atomic", "Xadd", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_ADD32, types::new_tuple(types::types[types::TUINT32], types::type_mem), args[0], args[1], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT32], v)
    }, sys::AMD64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Xadd64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_ADD64, types::new_tuple(types::types[types::TUINT64], types::type_mem), args[0], args[1], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TUINT64], v)
    }, sys::AMD64, sys::LOONG64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Xadd", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_ADD32, ssa::OP_ATOMIC_ADD32_VARIANT, types::TUINT32, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Xadd64", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_ADD64, ssa::OP_ATOMIC_ADD64_VARIANT, types::TUINT64, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Cas", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value4(ssa::OP_ATOMIC_COMPARE_AND_SWAP32, types::new_tuple(types::types[types::TBOOL], types::type_mem), args[0], args[1], args[2], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TBOOL], v)
    }, sys::AMD64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Cas64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value4(ssa::OP_ATOMIC_COMPARE_AND_SWAP64, types::new_tuple(types::types[types::TBOOL], types::type_mem), args[0], args[1], args[2], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TBOOL], v)
    }, sys::AMD64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "CasRel", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value4(ssa::OP_ATOMIC_COMPARE_AND_SWAP32, types::new_tuple(types::types[types::TBOOL], types::type_mem), args[0], args[1], args[2], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        return s.new_value1(ssa::OP_SELECT0, types::types[types::TBOOL], v)
    }, sys::PPC64)
    let atomic_cas_emitter_arm64 = function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value], op: ssa::Op, typ: types::Kind, need_return: boolean) {
        let v = s.new_value4(op, types::new_tuple(types::types[types::TBOOL], types::type_mem), args[0], args[1], args[2], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        if need_return {
            s.vars[n] = s.new_value1(ssa::OP_SELECT0, types::types[typ], v)
        }
    }
    add_f("internal/runtime/atomic", "Cas", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_COMPARE_AND_SWAP32, ssa::OP_ATOMIC_COMPARE_AND_SWAP32_VARIANT, types::TBOOL, atomic_cas_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Cas64", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_COMPARE_AND_SWAP64, ssa::OP_ATOMIC_COMPARE_AND_SWAP64_VARIANT, types::TBOOL, atomic_cas_emitter_arm64), sys::ARM64)
    let atomic_cas_emitter_loong64 = function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value], op: ssa::Op, typ: types::Kind, need_return: boolean) {
        let v = s.new_value4(op, types::new_tuple(types::types[types::TBOOL], types::type_mem), args[0], args[1], args[2], s.mem())
        s.vars[mem_var] = s.new_value1(ssa::OP_SELECT1, types::type_mem, v)
        if need_return {
            s.vars[n] = s.new_value1(ssa::OP_SELECT0, types::types[typ], v)
        }
    }
    let make_atomic_cas_guarded_intrinsic_loong64 = function(op0: ssa::Op, op1: ssa::Op, emit: AtomicOpEmitter) -> IntrinsicBuilder {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.loong64_has_lamcas, s.sb)
            let v = s.load(types::types[types::TBOOL], addr)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            emit(s, n, args, op1, types::TBOOL, true)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            emit(s, n, args, op0, types::TBOOL, true)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return s.variable(n, types::types[types::TBOOL])
        }
    }
    add_f("internal/runtime/atomic", "Cas", make_atomic_cas_guarded_intrinsic_loong64(ssa::OP_ATOMIC_COMPARE_AND_SWAP32, ssa::OP_ATOMIC_COMPARE_AND_SWAP32_VARIANT, atomic_cas_emitter_loong64), sys::LOONG64)
    add_f("internal/runtime/atomic", "Cas64", make_atomic_cas_guarded_intrinsic_loong64(ssa::OP_ATOMIC_COMPARE_AND_SWAP64, ssa::OP_ATOMIC_COMPARE_AND_SWAP64_VARIANT, atomic_cas_emitter_loong64), sys::LOONG64)
    add_f("internal/runtime/atomic", "And8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_AND8, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "And", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_AND32, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Or8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_OR8, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "Or", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value3(ssa::OP_ATOMIC_OR32, types::type_mem, args[0], args[1], s.mem())
        return nil
    }, sys::AMD64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("internal/runtime/atomic", "And8", make_atomic_guarded_intrinsic_arm64old(ssa::OP_ATOMIC_AND8VALUE, ssa::OP_ATOMIC_AND8VALUE_VARIANT, types::TUINT8, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Or8", make_atomic_guarded_intrinsic_arm64old(ssa::OP_ATOMIC_OR8VALUE, ssa::OP_ATOMIC_OR8VALUE_VARIANT, types::TUINT8, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "And64", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_AND64VALUE, ssa::OP_ATOMIC_AND64VALUE_VARIANT, types::TUINT64, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "And32", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_AND32VALUE, ssa::OP_ATOMIC_AND32VALUE_VARIANT, types::TUINT32, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "And", make_atomic_guarded_intrinsic_arm64old(ssa::OP_ATOMIC_AND32VALUE, ssa::OP_ATOMIC_AND32VALUE_VARIANT, types::TUINT32, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Or64", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_OR64VALUE, ssa::OP_ATOMIC_OR64VALUE_VARIANT, types::TUINT64, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Or32", make_atomic_guarded_intrinsic_arm64(ssa::OP_ATOMIC_OR32VALUE, ssa::OP_ATOMIC_OR32VALUE_VARIANT, types::TUINT32, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "Or", make_atomic_guarded_intrinsic_arm64old(ssa::OP_ATOMIC_OR32VALUE, ssa::OP_ATOMIC_OR32VALUE_VARIANT, types::TUINT32, atomic_emitter_arm64), sys::ARM64)
    add_f("internal/runtime/atomic", "And64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_AND64VALUE, types::new_tuple(types::types[types::TUINT64], types::type_mem), args[0], args[1], s.mem())
        let (p0, p1) = s.split(v)
        s.vars[mem_var] = p1
        return p0
    }, sys::AMD64, sys::LOONG64)
    add_f("internal/runtime/atomic", "And32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_AND32VALUE, types::new_tuple(types::types[types::TUINT32], types::type_mem), args[0], args[1], s.mem())
        let (p0, p1) = s.split(v)
        s.vars[mem_var] = p1
        return p0
    }, sys::AMD64, sys::LOONG64)
    add_f("internal/runtime/atomic", "Or64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_OR64VALUE, types::new_tuple(types::types[types::TUINT64], types::type_mem), args[0], args[1], s.mem())
        let (p0, p1) = s.split(v)
        s.vars[mem_var] = p1
        return p0
    }, sys::AMD64, sys::LOONG64)
    add_f("internal/runtime/atomic", "Or32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = s.new_value3(ssa::OP_ATOMIC_OR32VALUE, types::new_tuple(types::types[types::TUINT32], types::type_mem), args[0], args[1], s.mem())
        let (p0, p1) = s.split(v)
        s.vars[mem_var] = p1
        return p0
    }, sys::AMD64, sys::LOONG64)
    alias("internal/runtime/atomic", "Loadint32", "internal/runtime/atomic", "Load", all...)
    alias("internal/runtime/atomic", "Loadint64", "internal/runtime/atomic", "Load64", all...)
    alias("internal/runtime/atomic", "Loaduintptr", "internal/runtime/atomic", "Load", p4...)
    alias("internal/runtime/atomic", "Loaduintptr", "internal/runtime/atomic", "Load64", p8...)
    alias("internal/runtime/atomic", "Loaduint", "internal/runtime/atomic", "Load", p4...)
    alias("internal/runtime/atomic", "Loaduint", "internal/runtime/atomic", "Load64", p8...)
    alias("internal/runtime/atomic", "LoadAcq", "internal/runtime/atomic", "Load", lwatomics...)
    alias("internal/runtime/atomic", "LoadAcq64", "internal/runtime/atomic", "Load64", lwatomics...)
    alias("internal/runtime/atomic", "LoadAcquintptr", "internal/runtime/atomic", "LoadAcq", p4...)
    alias("internal/runtime/atomic", "LoadAcquintptr", "internal/runtime/atomic", "LoadAcq64", p8...)
    alias("internal/runtime/atomic", "Storeint32", "internal/runtime/atomic", "Store", all...)
    alias("internal/runtime/atomic", "Storeint64", "internal/runtime/atomic", "Store64", all...)
    alias("internal/runtime/atomic", "Storeuintptr", "internal/runtime/atomic", "Store", p4...)
    alias("internal/runtime/atomic", "Storeuintptr", "internal/runtime/atomic", "Store64", p8...)
    alias("internal/runtime/atomic", "StoreRel", "internal/runtime/atomic", "Store", lwatomics...)
    alias("internal/runtime/atomic", "StoreRel64", "internal/runtime/atomic", "Store64", lwatomics...)
    alias("internal/runtime/atomic", "StoreReluintptr", "internal/runtime/atomic", "StoreRel", p4...)
    alias("internal/runtime/atomic", "StoreReluintptr", "internal/runtime/atomic", "StoreRel64", p8...)
    alias("internal/runtime/atomic", "Xchgint32", "internal/runtime/atomic", "Xchg", all...)
    alias("internal/runtime/atomic", "Xchgint64", "internal/runtime/atomic", "Xchg64", all...)
    alias("internal/runtime/atomic", "Xchguintptr", "internal/runtime/atomic", "Xchg", p4...)
    alias("internal/runtime/atomic", "Xchguintptr", "internal/runtime/atomic", "Xchg64", p8...)
    alias("internal/runtime/atomic", "Xaddint32", "internal/runtime/atomic", "Xadd", all...)
    alias("internal/runtime/atomic", "Xaddint64", "internal/runtime/atomic", "Xadd64", all...)
    alias("internal/runtime/atomic", "Xadduintptr", "internal/runtime/atomic", "Xadd", p4...)
    alias("internal/runtime/atomic", "Xadduintptr", "internal/runtime/atomic", "Xadd64", p8...)
    alias("internal/runtime/atomic", "Casint32", "internal/runtime/atomic", "Cas", all...)
    alias("internal/runtime/atomic", "Casint64", "internal/runtime/atomic", "Cas64", all...)
    alias("internal/runtime/atomic", "Casuintptr", "internal/runtime/atomic", "Cas", p4...)
    alias("internal/runtime/atomic", "Casuintptr", "internal/runtime/atomic", "Cas64", p8...)
    alias("internal/runtime/atomic", "Casp1", "internal/runtime/atomic", "Cas", p4...)
    alias("internal/runtime/atomic", "Casp1", "internal/runtime/atomic", "Cas64", p8...)
    alias("internal/runtime/atomic", "CasRel", "internal/runtime/atomic", "Cas", lwatomics...)
    alias("internal/runtime/atomic", "Anduintptr", "internal/runtime/atomic", "And64", sys::arch_arm64, sys::arch_loong64)
    alias("internal/runtime/atomic", "Oruintptr", "internal/runtime/atomic", "Or64", sys::arch_arm64, sys::arch_loong64)
    add_f("math", "sqrt", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_SQRT, types::types[types::TFLOAT64], args[0])
    }, sys::I386, sys::AMD64, sys::ARM, sys::ARM64, sys::LOONG64, sys::MIPS, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X, sys::WASM)
    add_f("math", "Trunc", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_TRUNC, types::types[types::TFLOAT64], args[0])
    }, sys::ARM64, sys::PPC64, sys::S390_X, sys::WASM)
    add_f("math", "Ceil", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_CEIL, types::types[types::TFLOAT64], args[0])
    }, sys::ARM64, sys::PPC64, sys::S390_X, sys::WASM)
    add_f("math", "Floor", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_FLOOR, types::types[types::TFLOAT64], args[0])
    }, sys::ARM64, sys::PPC64, sys::S390_X, sys::WASM)
    add_f("math", "Round", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_ROUND, types::types[types::TFLOAT64], args[0])
    }, sys::ARM64, sys::PPC64, sys::S390_X)
    add_f("math", "RoundToEven", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_ROUND_TO_EVEN, types::types[types::TFLOAT64], args[0])
    }, sys::ARM64, sys::S390_X, sys::WASM)
    add_f("math", "Abs", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_ABS, types::types[types::TFLOAT64], args[0])
    }, sys::ARM64, sys::ARM, sys::LOONG64, sys::PPC64, sys::RISCV64, sys::WASM, sys::MIPS, sys::MIPS64)
    add_f("math", "Copysign", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(ssa::OP_COPYSIGN, types::types[types::TFLOAT64], args[0], args[1])
    }, sys::LOONG64, sys::PPC64, sys::RISCV64, sys::WASM)
    add_f("math", "FMA", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value3(ssa::OP_FMA, types::types[types::TFLOAT64], args[0], args[1], args[2])
    }, sys::ARM64, sys::LOONG64, sys::PPC64, sys::RISCV64, sys::S390_X)
    add_f("math", "FMA", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if cfg.goamd64 >= 3 {
            return s.new_value3(ssa::OP_FMA, types::types[types::TFLOAT64], args[0], args[1], args[2])
        }
        let v = s.entry_new_value0_a(ssa::OP_HAS_CPU_FEATURE, types::types[types::TBOOL], ir::syms.x86_has_fma)
        let mutable b = s.end_block()
        b.kind = ssa::BLOCK_IF
        b.set_control(v)
        let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
        let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
        let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
        b.add_edge_to(b_true)
        b.add_edge_to(b_false)
        b.likely = ssa::BRANCH_LIKELY
        s.start_block(b_true)
        s.vars[n] = s.new_value3(ssa::OP_FMA, types::types[types::TFLOAT64], args[0], args[1], args[2])
        s.end_block().add_edge_to(b_end)
        s.start_block(b_false)
        s.vars[n] = s.call_result(n, CALL_NORMAL)
        s.end_block().add_edge_to(b_end)
        s.start_block(b_end)
        return s.variable(n, types::types[types::TFLOAT64])
    }, sys::AMD64)
    add_f("math", "FMA", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.arm_has_vf_pv4, s.sb)
        let v = s.load(types::types[types::TBOOL], addr)
        let mutable b = s.end_block()
        b.kind = ssa::BLOCK_IF
        b.set_control(v)
        let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
        let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
        let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
        b.add_edge_to(b_true)
        b.add_edge_to(b_false)
        b.likely = ssa::BRANCH_LIKELY
        s.start_block(b_true)
        s.vars[n] = s.new_value3(ssa::OP_FMA, types::types[types::TFLOAT64], args[0], args[1], args[2])
        s.end_block().add_edge_to(b_end)
        s.start_block(b_false)
        s.vars[n] = s.call_result(n, CALL_NORMAL)
        s.end_block().add_edge_to(b_end)
        s.start_block(b_end)
        return s.variable(n, types::types[types::TFLOAT64])
    }, sys::ARM)
    let make_round_amd64 = function(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            if cfg.goamd64 >= 2 {
                return s.new_value1(op, types::types[types::TFLOAT64], args[0])
            }
            let v = s.entry_new_value0_a(ssa::OP_HAS_CPU_FEATURE, types::types[types::TBOOL], ir::syms.x86_has_sse41)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            s.vars[n] = s.new_value1(op, types::types[types::TFLOAT64], args[0])
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            s.vars[n] = s.call_result(n, CALL_NORMAL)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return s.variable(n, types::types[types::TFLOAT64])
        }
    }
    add_f("math", "RoundToEven", make_round_amd64(ssa::OP_ROUND_TO_EVEN), sys::AMD64)
    add_f("math", "Floor", make_round_amd64(ssa::OP_FLOOR), sys::AMD64)
    add_f("math", "Ceil", make_round_amd64(ssa::OP_CEIL), sys::AMD64)
    add_f("math", "Trunc", make_round_amd64(ssa::OP_TRUNC), sys::AMD64)
    let make_round_loong64 = function(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.loong64_has_lsx, s.sb)
            let v = s.load(types::types[types::TBOOL], addr)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            s.vars[n] = s.new_value1(op, types::types[types::TFLOAT64], args[0])
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            s.vars[n] = s.call_result(n, CALL_NORMAL)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return s.variable(n, types::types[types::TFLOAT64])
        }
    }
    add_f("math", "RoundToEven", make_round_loong64(ssa::OP_ROUND_TO_EVEN), sys::LOONG64)
    add_f("math", "Floor", make_round_loong64(ssa::OP_FLOOR), sys::LOONG64)
    add_f("math", "Ceil", make_round_loong64(ssa::OP_CEIL), sys::LOONG64)
    add_f("math", "Trunc", make_round_loong64(ssa::OP_TRUNC), sys::LOONG64)
    add_f("math/bits", "TrailingZeros64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_CTZ64, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::ARM64, sys::ARM, sys::LOONG64, sys::S390_X, sys::MIPS, sys::PPC64, sys::WASM)
    add_f("math/bits", "TrailingZeros64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let lo = s.new_value1(ssa::OP_INT64_LO, types::types[types::TUINT32], args[0])
        let hi = s.new_value1(ssa::OP_INT64_HI, types::types[types::TUINT32], args[0])
        return s.new_value2(ssa::OP_CTZ64_ON32, types::types[types::TINT], lo, hi)
    }, sys::I386)
    add_f("math/bits", "TrailingZeros32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_CTZ32, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::I386, sys::ARM64, sys::ARM, sys::LOONG64, sys::S390_X, sys::MIPS, sys::PPC64, sys::WASM)
    add_f("math/bits", "TrailingZeros16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_CTZ16, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::ARM, sys::ARM64, sys::I386, sys::MIPS, sys::LOONG64, sys::PPC64, sys::S390_X, sys::WASM)
    add_f("math/bits", "TrailingZeros8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_CTZ8, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::ARM, sys::ARM64, sys::I386, sys::MIPS, sys::LOONG64, sys::PPC64, sys::S390_X, sys::WASM)
    if cfg.goriscv64 >= 22 {
        add_f("math/bits", "TrailingZeros64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_CTZ64, types::types[types::TINT], args[0])
        }, sys::RISCV64)
        add_f("math/bits", "TrailingZeros32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_CTZ32, types::types[types::TINT], args[0])
        }, sys::RISCV64)
        add_f("math/bits", "TrailingZeros16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_CTZ16, types::types[types::TINT], args[0])
        }, sys::RISCV64)
        add_f("math/bits", "TrailingZeros8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_CTZ8, types::types[types::TINT], args[0])
        }, sys::RISCV64)
    }
    alias("math/bits", "ReverseBytes64", "internal/runtime/sys", "Bswap64", all...)
    alias("math/bits", "ReverseBytes32", "internal/runtime/sys", "Bswap32", all...)
    add_f("math/bits", "ReverseBytes16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BSWAP16, types::types[types::TUINT16], args[0])
    }, sys::LOONG64)
    if cfg.goppc64 >= 10 {
        add_f("math/bits", "ReverseBytes16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BSWAP16, types::types[types::TUINT], args[0])
        }, sys::PPC64)
    }
    if cfg.goriscv64 >= 22 {
        add_f("math/bits", "ReverseBytes16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BSWAP16, types::types[types::TUINT16], args[0])
        }, sys::RISCV64)
    }
    add_f("math/bits", "Len64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_LEN64, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::ARM, sys::ARM64, sys::LOONG64, sys::MIPS, sys::PPC64, sys::S390_X, sys::WASM)
    add_f("math/bits", "Len32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_LEN32, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::ARM, sys::ARM64, sys::LOONG64, sys::MIPS, sys::PPC64, sys::S390_X, sys::WASM)
    add_f("math/bits", "Len16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_LEN16, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::ARM, sys::ARM64, sys::LOONG64, sys::MIPS, sys::PPC64, sys::S390_X, sys::WASM)
    add_f("math/bits", "Len8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_LEN8, types::types[types::TINT], args[0])
    }, sys::AMD64, sys::ARM, sys::ARM64, sys::LOONG64, sys::MIPS, sys::PPC64, sys::S390_X, sys::WASM)
    if cfg.goriscv64 >= 22 {
        add_f("math/bits", "Len64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BIT_LEN64, types::types[types::TINT], args[0])
        }, sys::RISCV64)
        add_f("math/bits", "Len32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BIT_LEN32, types::types[types::TINT], args[0])
        }, sys::RISCV64)
        add_f("math/bits", "Len16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BIT_LEN16, types::types[types::TINT], args[0])
        }, sys::RISCV64)
        add_f("math/bits", "Len8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            return s.new_value1(ssa::OP_BIT_LEN8, types::types[types::TINT], args[0])
        }, sys::RISCV64)
    }
    alias("math/bits", "Len", "math/bits", "Len64", p8...)
    alias("math/bits", "Len", "math/bits", "Len32", p4...)
    add_f("math/bits", "Reverse64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_REV64, types::types[types::TUINT64], args[0])
    }, sys::ARM64, sys::LOONG64)
    add_f("math/bits", "Reverse32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_REV32, types::types[types::TUINT32], args[0])
    }, sys::ARM64, sys::LOONG64)
    add_f("math/bits", "Reverse16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_REV16, types::types[types::TUINT16], args[0])
    }, sys::ARM64, sys::LOONG64)
    add_f("math/bits", "Reverse8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_REV8, types::types[types::TUINT8], args[0])
    }, sys::ARM64, sys::LOONG64)
    add_f("math/bits", "Reverse", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_BIT_REV64, types::types[types::TUINT], args[0])
    }, sys::ARM64, sys::LOONG64)
    add_f("math/bits", "RotateLeft8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(ssa::OP_ROTATE_LEFT8, types::types[types::TUINT8], args[0], args[1])
    }, sys::AMD64, sys::RISCV64)
    add_f("math/bits", "RotateLeft16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(ssa::OP_ROTATE_LEFT16, types::types[types::TUINT16], args[0], args[1])
    }, sys::AMD64, sys::RISCV64)
    add_f("math/bits", "RotateLeft32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(ssa::OP_ROTATE_LEFT32, types::types[types::TUINT32], args[0], args[1])
    }, sys::AMD64, sys::ARM, sys::ARM64, sys::LOONG64, sys::PPC64, sys::RISCV64, sys::S390_X, sys::WASM)
    add_f("math/bits", "RotateLeft64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(ssa::OP_ROTATE_LEFT64, types::types[types::TUINT64], args[0], args[1])
    }, sys::AMD64, sys::ARM64, sys::LOONG64, sys::PPC64, sys::RISCV64, sys::S390_X, sys::WASM)
    alias("math/bits", "RotateLeft", "math/bits", "RotateLeft64", p8...)
    let make_ones_count_amd64 = function(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            if cfg.goamd64 >= 2 {
                return s.new_value1(op, types::types[types::TINT], args[0])
            }
            let v = s.entry_new_value0_a(ssa::OP_HAS_CPU_FEATURE, types::types[types::TBOOL], ir::syms.x86_has_popcnt)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            s.vars[n] = s.new_value1(op, types::types[types::TINT], args[0])
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            s.vars[n] = s.call_result(n, CALL_NORMAL)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return s.variable(n, types::types[types::TINT])
        }
    }
    let make_ones_count_loong64 = function(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.loong64_has_lsx, s.sb)
            let v = s.load(types::types[types::TBOOL], addr)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            s.vars[n] = s.new_value1(op, types::types[types::TINT], args[0])
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            s.vars[n] = s.call_result(n, CALL_NORMAL)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return s.variable(n, types::types[types::TINT])
        }
    }
    let make_ones_count_riscv64 = function(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
        return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            if cfg.goriscv64 >= 22 {
                return s.new_value1(op, types::types[types::TINT], args[0])
            }
            let addr = s.entry_new_value1_a(ssa::OP_ADDR, types::types[types::TBOOL].ptr_to(), ir::syms.riscv64_has_zbb, s.sb)
            let v = s.load(types::types[types::TBOOL], addr)
            let mutable b = s.end_block()
            b.kind = ssa::BLOCK_IF
            b.set_control(v)
            let b_true = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_false = s.f.new_block(ssa::BLOCK_PLAIN)
            let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
            b.add_edge_to(b_true)
            b.add_edge_to(b_false)
            b.likely = ssa::BRANCH_LIKELY
            s.start_block(b_true)
            s.vars[n] = s.new_value1(op, types::types[types::TINT], args[0])
            s.end_block().add_edge_to(b_end)
            s.start_block(b_false)
            s.vars[n] = s.call_result(n, CALL_NORMAL)
            s.end_block().add_edge_to(b_end)
            s.start_block(b_end)
            return s.variable(n, types::types[types::TINT])
        }
    }
    add_f("math/bits", "OnesCount64", make_ones_count_amd64(ssa::OP_POP_COUNT64), sys::AMD64)
    add_f("math/bits", "OnesCount64", make_ones_count_loong64(ssa::OP_POP_COUNT64), sys::LOONG64)
    add_f("math/bits", "OnesCount64", make_ones_count_riscv64(ssa::OP_POP_COUNT64), sys::RISCV64)
    add_f("math/bits", "OnesCount64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_POP_COUNT64, types::types[types::TINT], args[0])
    }, sys::PPC64, sys::ARM64, sys::S390_X, sys::WASM)
    add_f("math/bits", "OnesCount32", make_ones_count_amd64(ssa::OP_POP_COUNT32), sys::AMD64)
    add_f("math/bits", "OnesCount32", make_ones_count_loong64(ssa::OP_POP_COUNT32), sys::LOONG64)
    add_f("math/bits", "OnesCount32", make_ones_count_riscv64(ssa::OP_POP_COUNT32), sys::RISCV64)
    add_f("math/bits", "OnesCount32", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_POP_COUNT32, types::types[types::TINT], args[0])
    }, sys::PPC64, sys::ARM64, sys::S390_X, sys::WASM)
    add_f("math/bits", "OnesCount16", make_ones_count_amd64(ssa::OP_POP_COUNT16), sys::AMD64)
    add_f("math/bits", "OnesCount16", make_ones_count_loong64(ssa::OP_POP_COUNT16), sys::LOONG64)
    add_f("math/bits", "OnesCount16", make_ones_count_riscv64(ssa::OP_POP_COUNT16), sys::RISCV64)
    add_f("math/bits", "OnesCount16", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_POP_COUNT16, types::types[types::TINT], args[0])
    }, sys::ARM64, sys::S390_X, sys::PPC64, sys::WASM)
    add_f("math/bits", "OnesCount8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_POP_COUNT8, types::types[types::TINT], args[0])
    }, sys::S390_X, sys::PPC64, sys::WASM)
    if cfg.goriscv64 >= 22 {
        add_f("math/bits", "OnesCount8", make_ones_count_riscv64(ssa::OP_POP_COUNT8), sys::RISCV64)
    }
    alias("math/bits", "OnesCount", "math/bits", "OnesCount64", p8...)
    add("math/bits", "Mul64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(ssa::OP_MUL64UHILO, types::new_tuple(types::types[types::TUINT64], types::types[types::TUINT64]), args[0], args[1])
    }, all...)
    alias("math/bits", "Mul", "math/bits", "Mul64", p8...)
    add_f("math/bits", "Add64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value3(ssa::OP_ADD64CARRY, types::new_tuple(types::types[types::TUINT64], types::types[types::TUINT64]), args[0], args[1], args[2])
    }, sys::AMD64, sys::ARM64, sys::PPC64, sys::S390_X, sys::RISCV64, sys::LOONG64, sys::MIPS64)
    alias("math/bits", "Add", "math/bits", "Add64", p8...)
    alias("internal/runtime/math", "Add64", "math/bits", "Add64", all...)
    add_f("math/bits", "Sub64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value3(ssa::OP_SUB64BORROW, types::new_tuple(types::types[types::TUINT64], types::types[types::TUINT64]), args[0], args[1], args[2])
    }, sys::AMD64, sys::ARM64, sys::PPC64, sys::S390_X, sys::RISCV64, sys::LOONG64, sys::MIPS64)
    alias("math/bits", "Sub", "math/bits", "Sub64", p8...)
    add_f("math/bits", "Div64", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let cmp_zero = s.new_value2(s.ssa_op(ir::ONE, types::types[types::TUINT64]), types::types[types::TBOOL], args[2], s.zero_val(types::types[types::TUINT64]))
        s.check(cmp_zero, ir::syms.panicdivide)
        let cmp_overflow = s.new_value2(s.ssa_op(ir::OLT, types::types[types::TUINT64]), types::types[types::TBOOL], args[0], args[2])
        s.check(cmp_overflow, ir::syms.panicoverflow)
        return s.new_value3(ssa::OP_DIV128U, types::new_tuple(types::types[types::TUINT64], types::types[types::TUINT64]), args[0], args[1], args[2])
    }, sys::AMD64)
    alias("math/bits", "Div", "math/bits", "Div64", sys::arch_amd64)
    alias("internal/runtime/sys", "TrailingZeros8", "math/bits", "TrailingZeros8", all...)
    alias("internal/runtime/sys", "TrailingZeros32", "math/bits", "TrailingZeros32", all...)
    alias("internal/runtime/sys", "TrailingZeros64", "math/bits", "TrailingZeros64", all...)
    alias("internal/runtime/sys", "Len8", "math/bits", "Len8", all...)
    alias("internal/runtime/sys", "Len64", "math/bits", "Len64", all...)
    alias("internal/runtime/sys", "OnesCount64", "math/bits", "OnesCount64", all...)
    alias("sync/atomic", "LoadInt32", "internal/runtime/atomic", "Load", all...)
    alias("sync/atomic", "LoadInt64", "internal/runtime/atomic", "Load64", all...)
    alias("sync/atomic", "LoadPointer", "internal/runtime/atomic", "Loadp", all...)
    alias("sync/atomic", "LoadUint32", "internal/runtime/atomic", "Load", all...)
    alias("sync/atomic", "LoadUint64", "internal/runtime/atomic", "Load64", all...)
    alias("sync/atomic", "LoadUintptr", "internal/runtime/atomic", "Load", p4...)
    alias("sync/atomic", "LoadUintptr", "internal/runtime/atomic", "Load64", p8...)
    alias("sync/atomic", "StoreInt32", "internal/runtime/atomic", "Store", all...)
    alias("sync/atomic", "StoreInt64", "internal/runtime/atomic", "Store64", all...)
    alias("sync/atomic", "StoreUint32", "internal/runtime/atomic", "Store", all...)
    alias("sync/atomic", "StoreUint64", "internal/runtime/atomic", "Store64", all...)
    alias("sync/atomic", "StoreUintptr", "internal/runtime/atomic", "Store", p4...)
    alias("sync/atomic", "StoreUintptr", "internal/runtime/atomic", "Store64", p8...)
    alias("sync/atomic", "SwapInt32", "internal/runtime/atomic", "Xchg", all...)
    alias("sync/atomic", "SwapInt64", "internal/runtime/atomic", "Xchg64", all...)
    alias("sync/atomic", "SwapUint32", "internal/runtime/atomic", "Xchg", all...)
    alias("sync/atomic", "SwapUint64", "internal/runtime/atomic", "Xchg64", all...)
    alias("sync/atomic", "SwapUintptr", "internal/runtime/atomic", "Xchg", p4...)
    alias("sync/atomic", "SwapUintptr", "internal/runtime/atomic", "Xchg64", p8...)
    alias("sync/atomic", "CompareAndSwapInt32", "internal/runtime/atomic", "Cas", all...)
    alias("sync/atomic", "CompareAndSwapInt64", "internal/runtime/atomic", "Cas64", all...)
    alias("sync/atomic", "CompareAndSwapUint32", "internal/runtime/atomic", "Cas", all...)
    alias("sync/atomic", "CompareAndSwapUint64", "internal/runtime/atomic", "Cas64", all...)
    alias("sync/atomic", "CompareAndSwapUintptr", "internal/runtime/atomic", "Cas", p4...)
    alias("sync/atomic", "CompareAndSwapUintptr", "internal/runtime/atomic", "Cas64", p8...)
    alias("sync/atomic", "AddInt32", "internal/runtime/atomic", "Xadd", all...)
    alias("sync/atomic", "AddInt64", "internal/runtime/atomic", "Xadd64", all...)
    alias("sync/atomic", "AddUint32", "internal/runtime/atomic", "Xadd", all...)
    alias("sync/atomic", "AddUint64", "internal/runtime/atomic", "Xadd64", all...)
    alias("sync/atomic", "AddUintptr", "internal/runtime/atomic", "Xadd", p4...)
    alias("sync/atomic", "AddUintptr", "internal/runtime/atomic", "Xadd64", p8...)
    alias("sync/atomic", "AndInt32", "internal/runtime/atomic", "And32", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "AndUint32", "internal/runtime/atomic", "And32", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "AndInt64", "internal/runtime/atomic", "And64", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "AndUint64", "internal/runtime/atomic", "And64", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "AndUintptr", "internal/runtime/atomic", "And64", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "OrInt32", "internal/runtime/atomic", "Or32", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "OrUint32", "internal/runtime/atomic", "Or32", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "OrInt64", "internal/runtime/atomic", "Or64", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "OrUint64", "internal/runtime/atomic", "Or64", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("sync/atomic", "OrUintptr", "internal/runtime/atomic", "Or64", sys::arch_arm64, sys::arch_amd64, sys::arch_loong64)
    alias("math/big", "mulWW", "math/bits", "Mul64", p8...)
    alias("internal/runtime/maps", "bitsetFirst", "internal/runtime/sys", "TrailingZeros64", sys::arch_amd64)
    add_f("internal/runtime/maps", "bitsetRemoveBelow", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let b = args[0]
        let i = args[1]
        let one = s.const_int64(types::types[types::TUINT64], 1)
        let mutable mask = s.new_value2(ssa::OP_LSH8X8, types::types[types::TUINT64], one, i)
        mask = s.new_value2(ssa::OP_SUB64, types::types[types::TUINT64], mask, one)
        mask = s.new_value1(ssa::OP_COM64, types::types[types::TUINT64], mask)
        return s.new_value2(ssa::OP_AND64, types::types[types::TUINT64], b, mask)
    }, sys::AMD64)
    add_f("internal/runtime/maps", "bitsetLowestSet", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let b = args[0]
        let one = s.const_int64(types::types[types::TUINT64], 1)
        let and_also = s.new_value2(ssa::OP_AND64, types::types[types::TUINT64], b, one)
        return s.new_value2(ssa::OP_EQ64, types::types[types::TBOOL], and_also, one)
    }, sys::AMD64)
    add_f("internal/runtime/maps", "bitsetShiftOutLowest", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let b = args[0]
        let one = s.const_int64(types::types[types::TUINT64], 1)
        return s.new_value2(ssa::OP_RSH64_UX64, types::types[types::TUINT64], b, one)
    }, sys::AMD64)
    add_f("internal/runtime/maps", "ctrlGroupMatchH2", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let g = args[0]
        let h = args[1]
        let gfp = s.new_value1(ssa::OP_AMD64_MOV_QI2F, types::type_int128, g)
        let hfp = s.new_value1(ssa::OP_AMD64_MOV_QI2F, types::type_int128, h)
        let mutable broadcast: &ssa::Value = nil
        if buildcfg::goamd64 >= 4 {
            broadcast = s.new_value1(ssa::OP_AMD64_VPBROADCASTB, types::type_int128, h)
        } else if buildcfg::goamd64 >= 2 {
            broadcast = s.new_value1(ssa::OP_AMD64_PSHUF_BBROADCAST, types::type_int128, hfp)
        } else {
            let unpack = s.new_value2(ssa::OP_AMD64_PUNPCKLBW, types::type_int128, hfp, hfp)
            broadcast = s.new_value1_i(ssa::OP_AMD64_PSHUFLW, types::type_int128, 0, unpack)
        }
        let eq = s.new_value2(ssa::OP_AMD64_PCMPEQB, types::type_int128, broadcast, gfp)
        let out = s.new_value1(ssa::OP_AMD64_PMOVMSKB, types::types[types::TUINT8], eq)
        let ret = s.new_value1(ssa::OP_ZERO_EXT8TO64, types::types[types::TUINT64], out)
        return ret
    }, sys::AMD64)
    add_f("internal/runtime/maps", "ctrlGroupMatchEmpty", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let g = args[0]
        let gfp = s.new_value1(ssa::OP_AMD64_MOV_QI2F, types::type_int128, g)
        if buildcfg::goamd64 >= 2 {
            let sign = s.new_value2(ssa::OP_AMD64_PSIGNB, types::type_int128, gfp, gfp)
            let ret = s.new_value1(ssa::OP_AMD64_PMOVMSKB, types::types[types::TUINT64], sign)
            return ret
        }
        let ctrls_empty: uint64 = abi::MAP_CTRL_EMPTY
        let e = s.const_int64(types::types[types::TUINT64], ctrls_empty as int64)
        let efp = s.new_value1(ssa::OP_AMD64_MOV_QI2F, types::type_int128, e)
        let eq = s.new_value2(ssa::OP_AMD64_PCMPEQB, types::type_int128, efp, gfp)
        let out = s.new_value1(ssa::OP_AMD64_PMOVMSKB, types::types[types::TUINT8], eq)
        return s.new_value1(ssa::OP_ZERO_EXT8TO64, types::types[types::TUINT64], out)
    }, sys::AMD64)
    add_f("internal/runtime/maps", "ctrlGroupMatchEmptyOrDeleted", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let g = args[0]
        let gfp = s.new_value1(ssa::OP_AMD64_MOV_QI2F, types::type_int128, g)
        let ret = s.new_value1(ssa::OP_AMD64_PMOVMSKB, types::types[types::TUINT64], gfp)
        return ret
    }, sys::AMD64)
    add_f("internal/runtime/maps", "ctrlGroupMatchFull", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let g = args[0]
        let gfp = s.new_value1(ssa::OP_AMD64_MOV_QI2F, types::type_int128, g)
        let mask = s.new_value1(ssa::OP_AMD64_PMOVMSKB, types::types[types::TUINT8], gfp)
        let out = s.new_value1(ssa::OP_COM8, types::types[types::TUINT8], mask)
        return s.new_value1(ssa::OP_ZERO_EXT8TO64, types::types[types::TUINT64], out)
    }, sys::AMD64)
    let mutable has_cmov: [&sys::Arch] = [
        sys::arch_amd64, sys::arch_arm64, sys::arch_loong64, sys::arch_ppc64, sys::arch_ppc64_le,
        sys::arch_wasm
    ]
    if cfg.goriscv64 >= 23 {
        has_cmov = has_cmov.appending(sys::arch_riscv64)
    }
    add("crypto/internal/constanttime", "Select", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let v = args[0]
        let x = args[1]
        let y = args[2]
        let mutable check_op: ssa::Op = 0
        let mutable zero: &ssa::Value = nil
        when s.config.ptr_size is {
            8 => {
                check_op = ssa::OP_NEQ64
                zero = s.const_int64(types::types[types::TINT], 0)
            }
            4 => {
                check_op = ssa::OP_NEQ32
                zero = s.const_int32(types::types[types::TINT], 0)
            }
            _ => {
                panic("unreachable")
            }
        }
        let check = s.new_value2(check_op, types::types[types::TBOOL], zero, v)
        return s.new_value3(ssa::OP_COND_SELECT, types::types[types::TINT], x, y, check)
    }, has_cmov...)
    add("crypto/internal/constanttime", "boolToUint8", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(ssa::OP_CVT_BOOL_TO_UINT8, types::types[types::TUINT8], args[0])
    }, all...)
    if buildcfg::experiment.flags.simd {
        simd_amd64_intrinsics(add_f)
        simd_arm64_intrinsics(add_f)
        init_wasm_simd()
        add_f(SIMD_PACKAGE, "ClearAVXUpperBits", function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
            s.vars[mem_var] = s.new_value1(ssa::OP_AMD64_VZEROUPPER, types::type_mem, s.mem())
            return nil
        }, sys::AMD64)
        add_f(SIMD_PACKAGE, "Int8x16.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Int16x8.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Int32x4.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Int64x2.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint8x16.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint16x8.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint32x4.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint64x2.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Int8x32.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Int16x16.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Int32x8.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Int64x4.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint8x32.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint16x16.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint32x8.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Uint64x4.IsZero", op_len1(ssa::OP_IS_ZERO_VEC, types::types[types::TBOOL]), sys::AMD64)
        add_f(SIMD_PACKAGE, "Float32x4.IsNaN", op_len1(ssa::OP_IS_NAN_FLOAT32X4, types::type_vec128), sys::AMD64)
        add_f(SIMD_PACKAGE, "Float32x8.IsNaN", op_len1(ssa::OP_IS_NAN_FLOAT32X8, types::type_vec256), sys::AMD64)
        add_f(SIMD_PACKAGE, "Float32x16.IsNaN", op_len1(ssa::OP_IS_NAN_FLOAT32X16, types::type_vec512), sys::AMD64)
        add_f(SIMD_PACKAGE, "Float64x2.IsNaN", op_len1(ssa::OP_IS_NAN_FLOAT64X2, types::type_vec128), sys::AMD64)
        add_f(SIMD_PACKAGE, "Float64x4.IsNaN", op_len1(ssa::OP_IS_NAN_FLOAT64X4, types::type_vec256), sys::AMD64)
        add_f(SIMD_PACKAGE, "Float64x8.IsNaN", op_len1(ssa::OP_IS_NAN_FLOAT64X8, types::type_vec512), sys::AMD64)
        let sfp4 = function(method: string, hwop: ssa::Op, vectype: &types::Type) {
            add_f(SIMD_PACKAGE, method, function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
                let x = args[0]
                let a = args[1]
                let b = args[2]
                let c = args[3]
                let d = args[4]
                let y = args[5]
                if a.op == ssa::OP_CONST8 and b.op == ssa::OP_CONST8 and c.op == ssa::OP_CONST8 and d.op == ssa::OP_CONST8 {
                    let z = select4_from_pair(x, a, b, c, d, y, s, hwop, vectype)
                    if z != nil {
                        return z
                    }
                }
                return s.call_result(n, CALL_NORMAL)
            }, sys::AMD64)
        }
        sfp4("Int32x4.ConcatPermuteScalars", ssa::OPCONCAT_SELECTED_CONSTANT_INT32X4, types::type_vec128)
        sfp4("Uint32x4.ConcatPermuteScalars", ssa::OPCONCAT_SELECTED_CONSTANT_UINT32X4, types::type_vec128)
        sfp4("Float32x4.ConcatPermuteScalars", ssa::OPCONCAT_SELECTED_CONSTANT_FLOAT32X4, types::type_vec128)
        sfp4("Int32x8.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_INT32X8, types::type_vec256)
        sfp4("Uint32x8.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_UINT32X8, types::type_vec256)
        sfp4("Float32x8.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_FLOAT32X8, types::type_vec256)
        sfp4("Int32x16.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_INT32X16, types::type_vec512)
        sfp4("Uint32x16.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_UINT32X16, types::type_vec512)
        sfp4("Float32x16.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_FLOAT32X16, types::type_vec512)
        let sfp2 = function(method: string, hwop: ssa::Op, vectype: &types::Type, cscimm: (uint8, uint8) -> int64) {
            add_f(SIMD_PACKAGE, method, function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
                let x = args[0]
                let a = args[1]
                let b = args[2]
                let y = args[3]
                if a.op == ssa::OP_CONST8 and b.op == ssa::OP_CONST8 {
                    let z = select2_from_pair(x, a, b, y, s, hwop, vectype, cscimm)
                    if z != nil {
                        return z
                    }
                }
                return s.call_result(n, CALL_NORMAL)
            }, sys::AMD64)
        }
        sfp2("Uint64x2.ConcatPermuteScalars", ssa::OPCONCAT_SELECTED_CONSTANT_UINT64X2, types::type_vec128, cscimm2)
        sfp2("Int64x2.ConcatPermuteScalars", ssa::OPCONCAT_SELECTED_CONSTANT_INT64X2, types::type_vec128, cscimm2)
        sfp2("Float64x2.ConcatPermuteScalars", ssa::OPCONCAT_SELECTED_CONSTANT_FLOAT64X2, types::type_vec128, cscimm2)
        sfp2("Uint64x4.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_UINT64X4, types::type_vec256, cscimm2g2)
        sfp2("Int64x4.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_INT64X4, types::type_vec256, cscimm2g2)
        sfp2("Float64x4.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_FLOAT64X4, types::type_vec256, cscimm2g2)
        sfp2("Uint64x8.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_UINT64X8, types::type_vec512, cscimm2g4)
        sfp2("Int64x8.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_INT64X8, types::type_vec512, cscimm2g4)
        sfp2("Float64x8.ConcatPermuteScalarsGrouped", ssa::OPCONCAT_SELECTED_CONSTANT_GROUPED_FLOAT64X8, types::type_vec512, cscimm2g4)
    }
}

const SIMD_PACKAGE = "simd/archsimd"

function cscimm4(a: uint8, b: uint8, c: uint8, d: uint8) -> int64 {
    return se(a + (b << 2) + (c << 4) + (d << 6))
}

function cscimm2(a: uint8, b: uint8) -> int64 {
    return se(a + (b << 1))
}

function cscimm2g2(a: uint8, b: uint8) -> int64 {
    let g = cscimm2(a, b)
    return (g + (g << 2)) as int8 as int64
}

function cscimm2g4(a: uint8, b: uint8) -> int64 {
    let g = cscimm2g2(a, b)
    return (g + (g << 4)) as int8 as int64
}

const LLLL = 0

const HLLL = 1

const LHLL = 2

const HHLL = 3

const LLHL = 4

const HLHL = 5

const LHHL = 6

const HHHL = 7

const LLLH = 8

const HLLH = 9

const LHLH = 10

const HHLH = 11

const LLHH = 12

const HLHH = 13

const LHHH = 14

const HHHH = 15

const LL = 0

const HL = 1

const LH = 2

const HH = 3

function select2_from_pair(x: &ssa::Value, mutable a_1: &ssa::Value, mutable b_1: &ssa::Value, y: &ssa::Value, mutable s: &State_inner, op: ssa::Op, t: &types::Type, csc: (uint8, uint8) -> int64) -> &ssa::Value {
    let mutable a = a_1.aux_int8() as uint8
    let mutable b = b_1.aux_int8() as uint8
    if a > 3 or b > 3 {
        return nil
    }
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return s.new_value2_i(op, t, csc(a, b), x, x)
        }
        HH => {
            return s.new_value2_i(op, t, csc(a, b), y, y)
        }
        LH => {
            return s.new_value2_i(op, t, csc(a, b), x, y)
        }
        HL => {
            return s.new_value2_i(op, t, csc(a, b), y, x)
        }
    }
    panic("The preceding switch should have been exhaustive")
}

function select4_from_pair(x: &ssa::Value, mutable a_1: &ssa::Value, mutable b_1: &ssa::Value, mutable c_1: &ssa::Value, mutable d_1: &ssa::Value, y: &ssa::Value, mutable s: &State_inner, op: ssa::Op, t: &types::Type) -> &ssa::Value {
    let mutable a = a_1.aux_int8() as uint8
    let mutable b = b_1.aux_int8() as uint8
    let mutable c = c_1.aux_int8() as uint8
    let mutable d = d_1.aux_int8() as uint8
    if a > 7 or b > 7 or c > 7 or d > 7 {
        return nil
    }
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL => {
            return s.new_value2_i(op, t, cscimm4(a, b, c, d), x, x)
        }
        HHHH => {
            return s.new_value2_i(op, t, cscimm4(a, b, c, d), y, y)
        }
        LLHH => {
            return s.new_value2_i(op, t, cscimm4(a, b, c, d), x, y)
        }
        HHLL => {
            return s.new_value2_i(op, t, cscimm4(a, b, c, d), y, x)
        }
        HLLL => {
            let z = s.new_value2_i(op, t, cscimm4(a, a, b, b), y, x)
            return s.new_value2_i(op, t, cscimm4(0, 2, c, d), z, x)
        }
        LHLL => {
            let z = s.new_value2_i(op, t, cscimm4(a, a, b, b), x, y)
            return s.new_value2_i(op, t, cscimm4(0, 2, c, d), z, x)
        }
        HLHH => {
            let z = s.new_value2_i(op, t, cscimm4(a, a, b, b), y, x)
            return s.new_value2_i(op, t, cscimm4(0, 2, c, d), z, y)
        }
        LHHH => {
            let z = s.new_value2_i(op, t, cscimm4(a, a, b, b), x, y)
            return s.new_value2_i(op, t, cscimm4(0, 2, c, d), z, y)
        }
        LLLH => {
            let z = s.new_value2_i(op, t, cscimm4(c, c, d, d), x, y)
            return s.new_value2_i(op, t, cscimm4(a, b, 0, 2), x, z)
        }
        LLHL => {
            let z = s.new_value2_i(op, t, cscimm4(c, c, d, d), y, x)
            return s.new_value2_i(op, t, cscimm4(a, b, 0, 2), x, z)
        }
        HHLH => {
            let z = s.new_value2_i(op, t, cscimm4(c, c, d, d), x, y)
            return s.new_value2_i(op, t, cscimm4(a, b, 0, 2), y, z)
        }
        HHHL => {
            let z = s.new_value2_i(op, t, cscimm4(c, c, d, d), y, x)
            return s.new_value2_i(op, t, cscimm4(a, b, 0, 2), y, z)
        }
        LHLH => {
            let z = s.new_value2_i(op, t, cscimm4(a, c, b, d), x, y)
            return s.new_value2_i(op, t, se(0b11_01_10_00), z, z)
        }
        HLHL => {
            let z = s.new_value2_i(op, t, cscimm4(b, d, a, c), x, y)
            return s.new_value2_i(op, t, se(0b01_11_00_10), z, z)
        }
        HLLH => {
            let z = s.new_value2_i(op, t, cscimm4(b, c, a, d), x, y)
            return s.new_value2_i(op, t, se(0b11_01_00_10), z, z)
        }
        LHHL => {
            let z = s.new_value2_i(op, t, cscimm4(a, d, b, c), x, y)
            return s.new_value2_i(op, t, se(0b01_11_10_00), z, z)
        }
    }
    panic("The preceding switch should have been exhaustive")
}

// se smears the not-really-a-sign bit of a uint8 to conform to the conventions
// for representing AuxInt in ssa.
function se(x: uint8) -> int64 {
    return x as int8 as int64
}

function op_len1(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value1(op, t, args[0])
    }
}

function op_len2(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(op, t, args[0], args[1])
    }
}

function op_len2_21(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(op, t, args[1], args[0])
    }
}

function op_len3(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value3(op, t, args[0], args[1], args[2])
    }
}

let ssa_vec_by_size: {int64: &types::Type} = { 16: types::type_vec128, 32: types::type_vec256, 64: types::type_vec512 }

function op_len3_31_zero3(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, mutable args: [&ssa::Value]) -> &ssa::Value {
        {
            let (t, ok) = ssa_vec_by_size[args[1].type.size()]
            if not ok {
                panic("unknown simd vector size")
            } else {
                return s.new_value3(op, t, s.new_value0(ssa::OP_ZERO_SIMD, t), args[1], args[0])
            }
        }
    }
}

function op_len3_21(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value3(op, t, args[1], args[0], args[2])
    }
}

function op_len3_231(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value3(op, t, args[2], args[0], args[1])
    }
}

function op_len4(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value4(op, t, args[0], args[1], args[2], args[3])
    }
}

function op_len4_231(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value4(op, t, args[2], args[0], args[1], args[3])
    }
}

function op_len4_31(op: ssa::Op, t: &types::Type) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value4(op, t, args[2], args[1], args[0], args[3])
    }
}

function imm_jump_table(mutable s: &State_inner, mutable idx: &ssa::Value, mutable intrinsic_call: &ir::CallExpr, gen_op: (&State_inner, integer) -> unit) -> &ssa::Value {
    if not idx.type.is_kind(types::TUINT8) and not idx.type.is_kind(types::TUINT64) {
        panic("immJumpTable expects uint8 or uint64 value")
    }
    if idx.type.is_kind(types::TUINT64) {
        idx = s.conv(nil, idx, idx.type, types::types[types::TUINT8])
    }
    if base::ctxt.retpoline {
        return branch_table_imm8(s, idx, intrinsic_call, gen_op)
    }
    let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
    let t = types::types[types::TUINTPTR]
    idx = s.conv(nil, idx, idx.type, t)
    let mutable b = s.cur_block
    b.kind = ssa::BLOCK_JUMP_TABLE
    b.pos = intrinsic_call.pos()
    b.set_control(idx)
    let mutable targets = ([&ssa::Block; 256])::zero()
    for i in 0..<256 {
        let t = s.f.new_block(ssa::BLOCK_PLAIN)
        targets[i] = t
        b.add_edge_to(t)
    }
    s.end_block()
    for (i, t) in targets {
        s.start_block(t)
        gen_op(s, i)
        if t.kind != ssa::BLOCK_EXIT {
            t.add_edge_to(b_end)
        }
        s.end_block()
    }
    s.start_block(b_end)
    let ret = s.variable(intrinsic_call, intrinsic_call.type())
    return ret
}

function branch_table_imm8(s: &State_inner, idx: &ssa::Value, intrinsic_call: &ir::CallExpr, gen_op: (&State_inner, integer) -> unit) -> &ssa::Value {
    return branch_table_n(s, idx, intrinsic_call, gen_op, 256, true)
}

function branch_table_n(mutable s: &State_inner, mutable idx: &ssa::Value, mutable intrinsic_call: &ir::CallExpr, gen_op: (&State_inner, integer) -> unit, imm_limit: uint64, pre_checked: boolean) -> &ssa::Value {
    let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
    let b_panic = s.f.new_block(ssa::BLOCK_PLAIN)
    let mutable jt = s.f.new_block(ssa::BLOCK_PLAIN)
    let t = types::types[types::TUINTPTR]
    idx = s.conv(nil, idx, idx.type, t)
    if not pre_checked {
        let width = s.uintptr_constant(imm_limit)
        let cmp = s.new_value2(s.ssa_op(ir::OLT, t), types::types[types::TBOOL], idx, width)
        let mutable bb = s.end_block()
        bb.kind = ssa::BLOCK_IF
        bb.set_control(cmp)
        bb.add_edge_to(jt)
        bb.add_edge_to(b_panic)
        bb.likely = ssa::BRANCH_LIKELY
        s.start_block(b_panic)
        s.rtcall(ir::syms.panic_simd_imm, false, nil)
    }
    if s.cur_block != nil {
        let mutable bb = s.end_block()
        bb.add_edge_to(jt)
    }
    s.start_block(jt)
    jt.kind = ssa::BLOCK_PLAIN
    jt.pos = intrinsic_call.pos()
    branch_table_n_inner(s, idx, 0, imm_limit, gen_op, b_end)
    s.start_block(b_end)
    let ret = s.variable(intrinsic_call, intrinsic_call.type())
    return ret
}

function branch_table_n_inner(mutable s: &State_inner, idx: &ssa::Value, low_inclusive: uint64, len: uint64, gen_op: (&State_inner, integer) -> unit, b_end: &ssa::Block) {
    let t = types::types[types::TUINTPTR]
    if len == 0 {
        panic("empty branch table")
    }
    if len == 1 {
        gen_op(s, (low_inclusive + len - 1) as integer)
        if s.cur_block != nil {
            if s.cur_block.kind != ssa::BLOCK_EXIT {
                s.cur_block.add_edge_to(b_end)
            }
            s.end_block()
        }
        return
    }
    s.cur_block.kind = ssa::BLOCK_IF
    let cmp = s.new_value2(s.ssa_op(ir::OLT, t), types::types[types::TBOOL], idx, s.uintptr_constant(low_inclusive + len / 2))
    let mutable bb = s.end_block()
    bb.kind = ssa::BLOCK_IF
    bb.set_control(cmp)
    let b_match = s.f.new_block(ssa::BLOCK_PLAIN)
    let b_next = s.f.new_block(ssa::BLOCK_PLAIN)
    bb.add_edge_to(b_match)
    bb.add_edge_to(b_next)
    s.start_block(b_match)
    branch_table_n_inner(s, idx, low_inclusive, len / 2, gen_op, b_end)
    s.start_block(b_next)
    branch_table_n_inner(s, idx, low_inclusive + len / 2, len - len / 2, gen_op, b_end)
}

// imm_jump_table_n emits a jump table to one of a number of indexed cases, from zero to n-1.
// an index of n or larger will panic
function imm_jump_table_n(mutable s: &State_inner, mutable idx: &ssa::Value, mutable intrinsic_call: &ir::CallExpr, imm_limit: uint64, gen_op: (&State_inner, integer) -> unit) -> &ssa::Value {
    if not idx.type.is_kind(types::TUINT8) and not idx.type.is_kind(types::TUINT64) {
        s.fatalf("immJumpTable expects uint8 or uint64 value, saw %v instead, val=%s", idx.type.string(), idx.long_string())
    }
    if base::flag.n != 0 or not arch.link_arch.arch.can_jump_table or base::ctxt.retpoline {
        return branch_table_n(s, idx, intrinsic_call, gen_op, imm_limit, false)
    }
    let b_end = s.f.new_block(ssa::BLOCK_PLAIN)
    let b_panic = s.f.new_block(ssa::BLOCK_PLAIN)
    let mutable jt = s.f.new_block(ssa::BLOCK_JUMP_TABLE)
    let t = types::types[types::TUINTPTR]
    idx = s.conv(nil, idx, idx.type, t)
    let width = s.uintptr_constant(imm_limit)
    let cmp = s.new_value2(s.ssa_op(ir::OLT, t), types::types[types::TBOOL], idx, width)
    let mutable bb = s.end_block()
    bb.kind = ssa::BLOCK_IF
    bb.set_control(cmp)
    bb.add_edge_to(jt)
    bb.add_edge_to(b_panic)
    bb.likely = ssa::BRANCH_LIKELY
    s.start_block(b_panic)
    s.rtcall(ir::syms.panic_simd_imm, false, nil)
    s.end_block()
    s.start_block(jt)
    jt.kind = ssa::BLOCK_JUMP_TABLE
    jt.pos = intrinsic_call.pos()
    if base::flag.cfg.spectre_index {
        idx = s.new_value2(ssa::OP_SPECTRE_SLICE_INDEX, t, idx, s.uintptr_constant(imm_limit - 1))
    }
    jt.set_control(idx)
    let mutable targets = ([&ssa::Block])::with_length_and_capacity(imm_limit, imm_limit)
    {
        let mutable i: uint64 = 0
        while i < imm_limit {
            let t = s.f.new_block(ssa::BLOCK_PLAIN)
            targets[i] = t
            jt.add_edge_to(t)
            i += 1
        }
    }
    s.end_block()
    for (i, t) in targets {
        s.start_block(t)
        gen_op(s, i)
        if t.kind != ssa::BLOCK_EXIT {
            t.add_edge_to(b_end)
        }
        s.end_block()
    }
    s.start_block(b_end)
    let ret = s.variable(intrinsic_call, intrinsic_call.type())
    return ret
}

function op_len1_imm8(op: ssa::Op, t: &types::Type, offset: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64 {
            return s.new_value1_i(op, t, (args[1].aux_int << (offset as int64)) as int8 as int64, args[0])
        }
        return imm_jump_table(s, args[1], n, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value1_i(op, t, (idx << offset) as int8 as int64, args[0])
        })
    }
}

function op_len2_imm8(op: ssa::Op, t: &types::Type, offset: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64 {
            return s.new_value2_i(op, t, (args[1].aux_int << (offset as int64)) as int8 as int64, args[0], args[2])
        }
        return imm_jump_table(s, args[1], n, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value2_i(op, t, (idx << offset) as int8 as int64, args[0], args[2])
        })
    }
}

function op_len3_imm8(op: ssa::Op, t: &types::Type, offset: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64 {
            return s.new_value3_i(op, t, (args[1].aux_int << (offset as int64)) as int8 as int64, args[0], args[2], args[3])
        }
        return imm_jump_table(s, args[1], n, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value3_i(op, t, (idx << offset) as int8 as int64, args[0], args[2], args[3])
        })
    }
}

function op_len2_imm8_2_i(op: ssa::Op, t: &types::Type, offset: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if args[2].op == ssa::OP_CONST8 or args[2].op == ssa::OP_CONST64 {
            return s.new_value2_i(op, t, (args[2].aux_int << (offset as int64)) as int8 as int64, args[0], args[1])
        }
        return imm_jump_table(s, args[2], n, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value2_i(op, t, (idx << offset) as int8 as int64, args[0], args[1])
        })
    }
}

// Two immediates instead of just 1.  Offset is ignored, so it is a _ parameter instead.
function op_len2_imm8_ii(op: ssa::Op, t: &types::Type, _: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if (args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64) and (args[2].op == ssa::OP_CONST8 or args[2].op == ssa::OP_CONST64) and args[1].aux_int & ~3 == 0 and args[2].aux_int & ~3 == 0 {
            let i1 = args[1].aux_int
            let i2 = args[2].aux_int
            return s.new_value2_i(op, t, (i1 + (i2 << 4)) as int8 as int64, args[0], args[3])
        }
        let four = s.const_int64(types::types[types::TUINT8], 4)
        let shifted = s.new_value2(ssa::OP_LSH8X8, types::types[types::TUINT8], args[2], four)
        let combined = s.new_value2(ssa::OP_ADD8, types::types[types::TUINT8], args[1], shifted)
        return imm_jump_table(s, combined, n, function(mutable s_new: &State_inner, idx: integer) {
            if idx & ~(3 + (3 << 4)) == 0 {
                s.vars[n] = s_new.new_value2_i(op, t, idx as int8 as int64, args[0], args[3])
            } else {
                s_new.rtcall(ir::syms.panic_simd_imm, false, nil)
            }
        })
    }
}

// The assembler requires the imm value of a SHA1RNDS4 instruction to be one of 0,1,2,3...
function op_len2_imm8_sha1_rnds4(op: ssa::Op, t: &types::Type, offset: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64 {
            return s.new_value2_i(op, t, ((args[1].aux_int << (offset as int64)) & 0b11) as int8 as int64, args[0], args[2])
        }
        return imm_jump_table(s, args[1], n, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value2_i(op, t, ((idx << offset) as int8 as int64) & 0b11, args[0], args[2])
        })
    }
}

function op_len1_imm(op: ssa::Op, t: &types::Type, offset: integer, imm_max: uint64) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if (args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64) and args[1].aux_int as uint64 <= imm_max {
            return s.new_value1_i(op, t, (args[1].aux_int << (offset as int64)) as int8 as int64, args[0])
        }
        return imm_jump_table_n(s, args[1], n, imm_max + 1, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value1_i(op, t, (idx << offset) as int8 as int64, args[0])
        })
    }
}

function op_len2_imm(op: ssa::Op, t: &types::Type, offset: integer, imm_max: uint64) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if (args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64) and args[1].aux_int as uint64 <= imm_max {
            return s.new_value2_i(op, t, (args[1].aux_int << (offset as int64)) as int8 as int64, args[0], args[2])
        }
        return imm_jump_table_n(s, args[1], n, imm_max + 1, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value2_i(op, t, (idx << offset) as int8 as int64, args[0], args[2])
        })
    }
}

function op_len3_imm(op: ssa::Op, t: &types::Type, offset: integer, imm_max: uint64) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if (args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64) and args[1].aux_int as uint64 <= imm_max {
            return s.new_value3_i(op, t, (args[1].aux_int << (offset as int64)) as int8 as int64, args[0], args[2], args[3])
        }
        return imm_jump_table_n(s, args[1], n, imm_max + 1, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value3_i(op, t, (idx << offset) as int8 as int64, args[0], args[2], args[3])
        })
    }
}

function op_len2_imm_2_i(op: ssa::Op, t: &types::Type, offset: integer, imm_max: uint64) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if (args[2].op == ssa::OP_CONST8 or args[2].op == ssa::OP_CONST64) and args[2].aux_int as uint64 <= imm_max {
            return s.new_value2_i(op, t, (args[2].aux_int << (offset as int64)) as int8 as int64, args[0], args[1])
        }
        return imm_jump_table_n(s, args[2], n, imm_max + 1, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value2_i(op, t, (idx << offset) as int8 as int64, args[0], args[1])
        })
    }
}

function op_len3_imm8_2_i(op: ssa::Op, t: &types::Type, offset: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if args[2].op == ssa::OP_CONST8 or args[2].op == ssa::OP_CONST64 {
            return s.new_value3_i(op, t, (args[2].aux_int << (offset as int64)) as int8 as int64, args[0], args[1], args[3])
        }
        return imm_jump_table(s, args[2], n, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value3_i(op, t, (idx << offset) as int8 as int64, args[0], args[1], args[3])
        })
    }
}

function op_len4_imm8(op: ssa::Op, t: &types::Type, offset: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        if args[1].op == ssa::OP_CONST8 or args[1].op == ssa::OP_CONST64 {
            return s.new_value4_i(op, t, (args[1].aux_int << (offset as int64)) as int8 as int64, args[0], args[2], args[3], args[4])
        }
        return imm_jump_table(s, args[1], n, function(mutable s_new: &State_inner, idx: integer) {
            s.vars[n] = s_new.new_value4_i(op, t, (idx << offset) as int8 as int64, args[0], args[2], args[3], args[4])
        })
    }
}

function simd_broadcast(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, mutable n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(op, n.type(), args[0], s.mem())
    }
}

function simd_load() -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, mutable n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value2(ssa::OP_LOAD, n.type(), args[0], s.mem())
    }
}

function simd_store() -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.store(args[0].type, args[1], args[0])
        return nil
    }
}

let cvt_v_to_mask_opcodes: {integer: {integer: ssa::Op}} = {
    8: { 16: ssa::OP_CVT16TO_MASK8X16, 32: ssa::OP_CVT32TO_MASK8X32, 64: ssa::OP_CVT64TO_MASK8X64 },
    16: { 8: ssa::OP_CVT8TO_MASK16X8, 16: ssa::OP_CVT16TO_MASK16X16, 32: ssa::OP_CVT32TO_MASK16X32 },
    32: { 4: ssa::OP_CVT8TO_MASK32X4, 8: ssa::OP_CVT8TO_MASK32X8, 16: ssa::OP_CVT16TO_MASK32X16 },
    64: { 2: ssa::OP_CVT8TO_MASK64X2, 4: ssa::OP_CVT8TO_MASK64X4, 8: ssa::OP_CVT8TO_MASK64X8 },
}

let cvt_mask_to_v_opcodes: {integer: {integer: ssa::Op}} = {
    8: { 16: ssa::OP_CVT_MASK8X16TO16, 32: ssa::OP_CVT_MASK8X32TO32, 64: ssa::OP_CVT_MASK8X64TO64 },
    16: { 8: ssa::OP_CVT_MASK16X8TO8, 16: ssa::OP_CVT_MASK16X16TO16, 32: ssa::OP_CVT_MASK16X32TO32 },
    32: { 4: ssa::OP_CVT_MASK32X4TO8, 8: ssa::OP_CVT_MASK32X8TO8, 16: ssa::OP_CVT_MASK32X16TO16 },
    64: { 2: ssa::OP_CVT_MASK64X2TO8, 4: ssa::OP_CVT_MASK64X4TO8, 8: ssa::OP_CVT_MASK64X8TO8 },
}

function simd_cvt_v_to_mask(elem_bits: integer, lanes: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let op = cvt_v_to_mask_opcodes[elem_bits][lanes]
        if op == 0 {
            panic(fmt::sprintf("Unknown mask shape: Mask%dx%d", elem_bits, lanes))
        }
        return s.new_value1(op, types::type_mask, args[0])
    }
}

function simd_cvt_mask_to_v(elem_bits: integer, lanes: integer) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, mutable n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        let op = cvt_mask_to_v_opcodes[elem_bits][lanes]
        if op == 0 {
            panic(fmt::sprintf("Unknown mask shape: Mask%dx%d", elem_bits, lanes))
        }
        return s.new_value1(op, n.type(), args[0])
    }
}

function simd_masked_load(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, mutable n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        return s.new_value3(op, n.type(), args[0], args[1], s.mem())
    }
}

function simd_masked_store(op: ssa::Op) -> (&State_inner, &ir::CallExpr, [&ssa::Value]) -> &ssa::Value {
    return function(mutable s: &State_inner, n: &ir::CallExpr, args: [&ssa::Value]) -> &ssa::Value {
        s.vars[mem_var] = s.new_value4_a(op, types::type_mem, args[0].type, args[1], args[2], args[0], s.mem())
        return nil
    }
}

// find_intrinsic returns a function which builds the SSA equivalent of the
// function identified by the symbol sym.  If sym is not an intrinsic call, returns nil.
function find_intrinsic(sym: &types::Sym) -> IntrinsicBuilder {
    if sym == nil or sym.pkg == nil {
        return nil
    }
    let mutable pkg = sym.pkg.path
    if sym.pkg == ir::pkgs.runtime {
        pkg = "runtime"
    }
    if base::flag.race and pkg == "sync/atomic" {
        return nil
    }
    if arch.soft_float and pkg == "math" {
        return nil
    }
    let fn = sym.name
    if ssa::intrinsics_disable {
        if (pkg == "internal/runtime/sys" and (fn == "GetCallerPC" or fn == "get_caller_pc" or fn == "GetCallerSP" or fn == "get_caller_sp" or fn == "GetClosurePtr" or fn == "get_closure_ptr")) or pkg == SIMD_PACKAGE {
        } else {
            return nil
        }
    }
    {
        let b = intrinsics.lookup(arch.link_arch.arch, pkg, fn)
        if b != nil {
            return b
        }
    }
    if sym.linkname != "" {
        {
            let (link_fn, ok) = strings::cut_prefix(sym.linkname, pkg + ".")
            if ok {
                return intrinsics.lookup(arch.link_arch.arch, pkg, link_fn)
            }
        }
    }
    return nil
}

export function is_intrinsic_call(n: &ir::CallExpr) -> boolean {
    if n == nil {
        return false
    }
    let (mutable name, ok) = try_as<&ir::Name>(n.fun)
    if not ok {
        if n.fun.op() == ir::OMETHEXPR {
            {
                let meth = ir::method_expr_name(n.fun)
                if meth != nil {
                    {
                        let mutable fn = meth.func
                        if fn != nil {
                            return is_intrinsic_sym(fn.sym())
                        }
                    }
                }
            }
        }
        return false
    }
    return is_intrinsic_sym(name.sym())
}

export function is_intrinsic_sym(sym: &types::Sym) -> boolean {
    return find_intrinsic(sym) != nil
}

// gen_intrinsic_body generates the function body for a bodyless intrinsic.
// This is used when the intrinsic is used in a non-call context, e.g.
// as a function pointer, or (for a method) being referenced from the type
// descriptor.
// The compiler already recognizes a call to fn as an intrinsic and can
// directly generate code for it. So we just fill in the body with a call
// to fn.
export function gen_intrinsic_body(mutable fn: &ir::Func) {
    if ir::cur_func != nil {
        base::fatalf_at(fn.pos(), "enqueueFunc %v inside %v", fn, ir::cur_func)
    }
    if base::flag.lower_r != 0 {
        fmt::println("generate intrinsic for", ir::func_name(fn))
    }
    let pos = fn.pos()
    let mutable ft = fn.type()
    let mutable ret: ir::Node = nil
    let mutable call = ir::new_call_expr(pos, ir::OCALLFUNC, fn.nname, nil)
    call.args = ir::recv_param_names(ft)
    call.is_ddd = ft.is_variadic()
    typecheck::exprs(call.args)
    call.set_typecheck(1)
    call.set_walked(true)
    ret = call
    if ft.num_results() > 0 {
        if ft.num_results() == 1 {
            call.set_type(ft.result(0).type)
        } else {
            call.set_type(ft.results_tuple())
        }
        let mutable n = ir::new_return_stmt(base::pos, nil)
        n.results = ([ir::Node]) { call }
        ret = n
    }
    fn.body.append(ret)
    if base::flag.lower_r != 0 {
        ir::dump_list("generate intrinsic body", fn.body)
    }
    ir::cur_func = fn
    typecheck::stmts(fn.body)
    ir::cur_func = nil
}
