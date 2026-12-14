// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/func.go
module ssa

import cmd.compile.internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import fmt
import math
import strings
import unsafe as _

// A Func represents a Go func declaration (or function literal) and its body.
// This package compiles each Func independently.
// Funcs are single-use; a new Func must be created for every compiled function.
export struct Func {
    export config: &Config,
    export cache: &Cache,
    fe: Frontend,
    pass: &Pass,
    export name: string,
    export type: &types::Type,
    export blocks: [&Block],
    export entry: &Block,
    bid: IdAlloc,
    vid: IdAlloc,
    export html_writer: &HTMLWriter,
    export print_or_html_ssa: boolean,
    rule_matches: {string: integer},
    export abi0: &abi::ABIConfig,
    export abi1: &abi::ABIConfig,
    export abi_self: &abi::ABIConfig,
    export abi_default: &abi::ABIConfig,
    max_cpu_features: CPUfeatures,
    scheduled: boolean,
    laidout: boolean,
    export no_split: boolean,
    dump_file_seq: uint8,
    export is_pgo_hot: boolean,
    export defer_return: &Block,
    export reg_alloc: [Location],
    temp_regs: {ID: &Register},
    export named_values: {LocalSlot: [&Value]},
    export names: [&LocalSlot],
    export canonical_local_slots: {LocalSlot: &LocalSlot},
    export canonical_local_splits: {LocalSlotSplitKey: &LocalSlot},
    export reg_args: [Spill],
    export own_aux: &AuxCall,
    export clo_slot: &ir::Name,
    free_values: &Value,
    free_blocks: &Block,
    cached_postorder: [&Block],
    cached_idom: [&Block],
    cached_sdom: SparseTree,
    cached_loopnest: &Loopnest,
    cached_line_starts: &Xposmap,
    auxmap: Auxmap,
    constants: {int64: [&Value]},
}

export struct LocalSlotSplitKey {
    parent: &LocalSlot,
    export off: int64,
    export type: &types::Type,
}

// Config.new_func returns a new, empty function object.
// Caller must reset cache before calling NewFunc.
export function (c: &Config).new_func(fe: Frontend, cache: &Cache) -> &Func {
    return &Func {
        fe: fe,
        config: c,
        cache: cache,
        named_values: ({LocalSlot: [&Value]})::new(),
        canonical_local_slots: ({LocalSlot: &LocalSlot})::new(),
        canonical_local_splits: ({LocalSlotSplitKey: &LocalSlot})::new(),
        own_aux: &AuxCall {},
    }
}

// Func.num_blocks returns an integer larger than the id of any Block in the Func.
export function (mutable f: &Func).num_blocks() -> integer {
    return f.bid.num()
}

// Func.num_values returns an integer larger than the id of any Value in the Func.
export function (mutable f: &Func).num_values() -> integer {
    return f.vid.num()
}

// Func.name_abi returns the function name followed by comma and the ABI number.
// This is intended for use with GOSSAFUNC and HTML dumps, and differs from
// the linker's "<1>" convention because "<" and ">" require shell quoting
// and are not legal file names (for use with GOSSADIR) on Windows.
export function (mutable f: &Func).name_abi() -> string {
    return func_name_abi(f.name, f.abi_self.which())
}

//go:linkname func_name_abi cmd/compile/internal/ssa.FuncNameABI
// func_name_abi returns n followed by a comma and the value of a.
// This is a separate function to allow a single point encoding
// of the format, which is used in places where there's not a Func yet.
export function func_name_abi(n: string, a: obj::ABI) -> string {
    return fmt::sprintf("%s,%d", n, a)
}

// Func.new_sparse_set returns a sparse set that can store at least up to n integers.
function (mutable f: &Func).new_sparse_set(n: integer) -> &SparseSet {
    return f.cache.alloc_sparse_set(n)
}

// Func.ret_sparse_set returns a sparse set to the config's cache of sparse
// sets to be reused by f.newSparseSet.
function (mutable f: &Func).ret_sparse_set(ss: &SparseSet) {
    f.cache.free_sparse_set(ss)
}

// Func.new_sparse_map returns a sparse map that can store at least up to n integers.
function (mutable f: &Func).new_sparse_map(n: integer) -> &SparseMap {
    return f.cache.alloc_sparse_map(n)
}

// Func.ret_sparse_map returns a sparse map to the config's cache of sparse
// sets to be reused by f.newSparseMap.
function (mutable f: &Func).ret_sparse_map(ss: &SparseMap) {
    f.cache.free_sparse_map(ss)
}

// Func.new_sparse_map_pos returns a sparse map that can store at least up to n integers.
function (mutable f: &Func).new_sparse_map_pos(n: integer) -> &SparseMapPos {
    return f.cache.alloc_sparse_map_pos(n)
}

// Func.ret_sparse_map_pos returns a sparse map to the config's cache of sparse
// sets to be reused by f.newSparseMapPos.
function (mutable f: &Func).ret_sparse_map_pos(ss: &SparseMapPos) {
    f.cache.free_sparse_map_pos(ss)
}

// Func.new_poset returns a new poset from the internal cache
function (mutable f: &Func).new_poset() -> &Poset {
    if f.cache.scr_poset.length() > 0 {
        let po = f.cache.scr_poset[f.cache.scr_poset.length() - 1]
        f.cache.scr_poset = f.cache.scr_poset[..<f.cache.scr_poset.length() - 1]
        return po
    }
    return new_poset()
}

// Func.ret_poset returns a poset to the internal cache
function (mutable f: &Func).ret_poset(po: &Poset) {
    f.cache.scr_poset = f.cache.scr_poset.appending(po)
}

function (mutable f: &Func).local_slot_addr(slot: LocalSlot) -> &LocalSlot {
    let (mutable a, ok) = f.canonical_local_slots[slot]
    if not ok {
        a = &LocalSlot {}
        *a = slot
        f.canonical_local_slots[slot] = a
    }
    return a
}

export function (mutable f: &Func).split_string(name: &LocalSlot) -> (&LocalSlot, &LocalSlot) {
    let mutable ptr_type = types::new_ptr(types::types[types::TUINT8])
    let len_type = types::types[types::TINT]
    let p = f.split_slot(name, ".ptr", 0, ptr_type)
    let l = f.split_slot(name, ".len", ptr_type.size(), len_type)
    return (p, l)
}

export function (mutable f: &Func).split_interface(name: &LocalSlot) -> (&LocalSlot, &LocalSlot) {
    let mutable n = name.n
    let mutable u = types::types[types::TUINTPTR]
    let t = types::new_ptr(types::types[types::TUINT8])
    let mutable sfx = ".itab"
    if n.type().is_empty_interface() {
        sfx = ".type"
    }
    let c = f.split_slot(name, sfx, 0, u)
    let d = f.split_slot(name, ".data", u.size(), t)
    return (c, d)
}

export function (mutable f: &Func).split_slice(mutable name: &LocalSlot) -> (&LocalSlot, &LocalSlot, &LocalSlot) {
    let mutable ptr_type = types::new_ptr(name.type.elem())
    let mutable len_type = types::types[types::TINT]
    let p = f.split_slot(name, ".ptr", 0, ptr_type)
    let l = f.split_slot(name, ".len", ptr_type.size(), len_type)
    let c = f.split_slot(name, ".cap", ptr_type.size() + len_type.size(), len_type)
    return (p, l, c)
}

export function (mutable f: &Func).split_complex(mutable name: &LocalSlot) -> (&LocalSlot, &LocalSlot) {
    let s = name.type.size() / 2
    let mutable t: &types::Type = nil
    if s == 8 {
        t = types::types[types::TFLOAT64]
    } else {
        t = types::types[types::TFLOAT32]
    }
    let r = f.split_slot(name, ".real", 0, t)
    let i = f.split_slot(name, ".imag", t.size(), t)
    return (r, i)
}

export function (mutable f: &Func).split_int64(mutable name: &LocalSlot) -> (&LocalSlot, &LocalSlot) {
    let mutable t: &types::Type = nil
    if name.type.is_signed() {
        t = types::types[types::TINT32]
    } else {
        t = types::types[types::TUINT32]
    }
    if f.config.big_endian {
        return (f.split_slot(name, ".hi", 0, t), f.split_slot(name, ".lo", t.size(), types::types[types::TUINT32]))
    }
    return (f.split_slot(name, ".hi", t.size(), t), f.split_slot(name, ".lo", 0, types::types[types::TUINT32]))
}

export function (mutable f: &Func).split_struct(name: &LocalSlot, i: integer) -> &LocalSlot {
    let mutable st = name.type
    return f.split_slot(name, st.field_name(i), st.field_off(i), st.field_type(i))
}

export function (mutable f: &Func).split_array(name: &LocalSlot) -> &LocalSlot {
    let mutable n = name.n
    let mutable at = name.type
    if at.num_elem() != 1 {
        base::fatalf_at(n.pos(), "bad array size")
    }
    let et = at.elem()
    return f.split_slot(name, "[0]", 0, et)
}

export function (mutable f: &Func).split_slot(name: &LocalSlot, sfx: string, offset: int64, t: &types::Type) -> &LocalSlot {
    let lssk = LocalSlotSplitKey { parent: name, off: offset, type: t }
    {
        let (als, ok) = f.canonical_local_splits[lssk]
        if ok {
            return als
        }
    }
    let mutable ls = f.fe.split_slot(name, sfx, offset, t)
    f.canonical_local_splits[lssk] = &ls
    return &ls
}

// Func.new_value allocates a new Value with the given fields and places it at the end of b.Values.
function (mutable f: &Func).new_value(op: Op, t: &types::Type, mutable b: &Block, mutable pos: src::XPos) -> &Value {
    let mutable v: &Value = nil
    if f.free_values != nil {
        v = f.free_values
        f.free_values = v.argstorage[0]
        v.argstorage[0] = nil
    } else {
        let id = f.vid.get()
        if id as integer < f.cache.values.length() {
            v = &f.cache.values[id]
            v.id = id
        } else {
            v = &Value { id: id }
        }
    }
    v.op = op
    v.type = t
    v.block = b
    if not_stmt_boundary(op) {
        pos = pos.with_not_stmt()
    }
    v.pos = pos
    b.values = b.values.appending(v)
    return v
}

// Func.new_value_no_block allocates a new Value with the given fields.
// The returned value is not placed in any block.  Once the caller
// decides on a block b, it must set b.Block and append
// the returned value to b.Values.
function (mutable f: &Func).new_value_no_block(op: Op, t: &types::Type, mutable pos: src::XPos) -> &Value {
    let mutable v: &Value = nil
    if f.free_values != nil {
        v = f.free_values
        f.free_values = v.argstorage[0]
        v.argstorage[0] = nil
    } else {
        let id = f.vid.get()
        if id as integer < f.cache.values.length() {
            v = &f.cache.values[id]
            v.id = id
        } else {
            v = &Value { id: id }
        }
    }
    v.op = op
    v.type = t
    v.block = nil
    if not_stmt_boundary(op) {
        pos = pos.with_not_stmt()
    }
    v.pos = pos
    return v
}

// Func.log_stat writes a string key and int value as a warning in a
// tab-separated format easily handled by spreadsheets or awk.
// file names, lines, and function names are included to provide enough (?)
// context to allow item-by-item comparisons across runs.
// For example:
// awk 'BEGIN {FS="\t"} $3~/TIME/{sum+=$4} END{print "t(ns)=",sum}' t.log
export function (mutable f: &Func).log_stat(key: string, args: [any]...) {
    let mutable value = ""
    for a in args {
        value += fmt::sprintf("\t%v", a)
    }
    let mutable n = "missing_pass"
    if f.pass != nil {
        n = strings::replace_all(f.pass.name, " ", "_")
    }
    f.warnl(f.entry.pos, "\t%s\t%s%s\t%s", n, key, value, f.name)
}

// Func.un_cache_line removes v from f's constant cache "line" for aux,
// resets v.InCache when it is found (and removed),
// and returns whether v was found in that line.
function (mutable f: &Func).un_cache_line(mutable v: &Value, aux: int64) -> boolean {
    let mutable vv = f.constants[aux]
    for (i, cv) in vv {
        if v == cv {
            vv[i] = vv[vv.length() - 1]
            vv[vv.length() - 1] = nil
            f.constants[aux] = vv[0..<vv.length() - 1]
            v.in_cache = false
            return true
        }
    }
    return false
}

// Func.un_cache removes v from f's constant cache.
function (mutable f: &Func).un_cache(mutable v: &Value) {
    if v.in_cache {
        let mutable aux = v.aux_int
        if f.un_cache_line(v, aux) {
            return
        }
        if aux == 0 {
            when v.op is {
                OP_CONST_NIL => {
                    aux = CONST_NIL_MAGIC
                }
                OP_CONST_SLICE => {
                    aux = CONST_SLICE_MAGIC
                }
                OP_CONST_STRING => {
                    aux = CONST_EMPTY_STRING_MAGIC
                }
                OP_CONST_INTERFACE => {
                    aux = CONST_INTERFACE_MAGIC
                }
            }
            if aux != 0 and f.un_cache_line(v, aux) {
                return
            }
        }
        f.fatalf("unCached value %s not found in cache, auxInt=0x%x, adjusted aux=0x%x", v.long_string(), v.aux_int, aux)
    }
}

// Func.free_value frees a value. It must no longer be referenced or have any args.
function (mutable f: &Func).free_value(mutable v: &Value) {
    if v.block == nil {
        f.fatalf("trying to free an already freed value")
    }
    if v.uses != 0 {
        f.fatalf("value %s still has %d uses", v, v.uses)
    }
    if v.args.length() != 0 {
        f.fatalf("value %s still has %d args", v, v.args.length())
    }
    let id = v.id
    if v.in_cache {
        f.un_cache(v)
    }
    *v = Value {}
    v.id = id
    v.argstorage[0] = f.free_values
    f.free_values = v
}

// Func.new_block allocates a new Block of the given kind and places it at the end of f.Blocks.
export function (mutable f: &Func).new_block(kind: BlockKind) -> &Block {
    let mutable b: &Block = nil
    if f.free_blocks != nil {
        b = f.free_blocks
        f.free_blocks = b.succstorage[0].b
        b.succstorage[0].b = nil
    } else {
        let id = f.bid.get()
        if id as integer < f.cache.blocks.length() {
            b = &f.cache.blocks[id]
            b.id = id
        } else {
            b = &Block { id: id }
        }
    }
    b.kind = kind
    b.func = f
    b.preds = b.predstorage[..<0]
    b.succs = b.succstorage[..<0]
    b.values = b.valstorage[..<0]
    f.blocks = f.blocks.appending(b)
    f.invalidate_cfg()
    return b
}

function (mutable f: &Func).free_block(mutable b: &Block) {
    if b.func == nil {
        f.fatalf("trying to free an already freed block")
    }
    let id = b.id
    *b = Block {}
    b.id = id
    b.succstorage[0].b = f.free_blocks
    f.free_blocks = b
}

// Block.new_value0 returns a new value in the block with no arguments and zero aux values.
export function (mutable b: &Block).new_value0(pos: src::XPos, op: Op, t: &types::Type) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.args = v.argstorage[..<0]
    return v
}

// Block.new_value0_i returns a new value in the block with no arguments and an auxint value.
export function (mutable b: &Block).new_value0_i(pos: src::XPos, op: Op, t: &types::Type, auxint: int64) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.args = v.argstorage[..<0]
    return v
}

// Block.new_value0_a returns a new value in the block with no arguments and an aux value.
export function (mutable b: &Block).new_value0_a(pos: src::XPos, op: Op, t: &types::Type, aux: Aux) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.aux = aux
    v.args = v.argstorage[..<0]
    return v
}

// Block.new_value0_ia returns a new value in the block with no arguments and both an auxint and aux values.
export function (mutable b: &Block).new_value0_ia(pos: src::XPos, op: Op, t: &types::Type, auxint: int64, aux: Aux) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.aux = aux
    v.args = v.argstorage[..<0]
    return v
}

// Block.new_value1 returns a new value in the block with one argument and zero aux values.
export function (mutable b: &Block).new_value1(pos: src::XPos, op: Op, t: &types::Type, mutable arg: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.args = v.argstorage[..<1]
    v.argstorage[0] = arg
    arg.uses += 1
    return v
}

// Block.new_value1_i returns a new value in the block with one argument and an auxint value.
export function (mutable b: &Block).new_value1_i(pos: src::XPos, op: Op, t: &types::Type, auxint: int64, mutable arg: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.args = v.argstorage[..<1]
    v.argstorage[0] = arg
    arg.uses += 1
    return v
}

// Block.new_value1_a returns a new value in the block with one argument and an aux value.
export function (mutable b: &Block).new_value1_a(pos: src::XPos, op: Op, t: &types::Type, aux: Aux, mutable arg: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.aux = aux
    v.args = v.argstorage[..<1]
    v.argstorage[0] = arg
    arg.uses += 1
    return v
}

// Block.new_value1_ia returns a new value in the block with one argument and both an auxint and aux values.
export function (mutable b: &Block).new_value1_ia(pos: src::XPos, op: Op, t: &types::Type, auxint: int64, aux: Aux, mutable arg: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.aux = aux
    v.args = v.argstorage[..<1]
    v.argstorage[0] = arg
    arg.uses += 1
    return v
}

// Block.new_value2 returns a new value in the block with two arguments and zero aux values.
export function (mutable b: &Block).new_value2(pos: src::XPos, op: Op, t: &types::Type, mutable arg0: &Value, mutable arg1: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.args = v.argstorage[..<2]
    v.argstorage[0] = arg0
    v.argstorage[1] = arg1
    arg0.uses += 1
    arg1.uses += 1
    return v
}

// Block.new_value2_a returns a new value in the block with two arguments and one aux values.
export function (mutable b: &Block).new_value2_a(pos: src::XPos, op: Op, t: &types::Type, aux: Aux, mutable arg0: &Value, mutable arg1: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.aux = aux
    v.args = v.argstorage[..<2]
    v.argstorage[0] = arg0
    v.argstorage[1] = arg1
    arg0.uses += 1
    arg1.uses += 1
    return v
}

// Block.new_value2_i returns a new value in the block with two arguments and an auxint value.
export function (mutable b: &Block).new_value2_i(pos: src::XPos, op: Op, t: &types::Type, auxint: int64, mutable arg0: &Value, mutable arg1: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.args = v.argstorage[..<2]
    v.argstorage[0] = arg0
    v.argstorage[1] = arg1
    arg0.uses += 1
    arg1.uses += 1
    return v
}

// Block.new_value2_ia returns a new value in the block with two arguments and both an auxint and aux values.
export function (mutable b: &Block).new_value2_ia(pos: src::XPos, op: Op, t: &types::Type, auxint: int64, aux: Aux, mutable arg0: &Value, mutable arg1: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.aux = aux
    v.args = v.argstorage[..<2]
    v.argstorage[0] = arg0
    v.argstorage[1] = arg1
    arg0.uses += 1
    arg1.uses += 1
    return v
}

// Block.new_value3 returns a new value in the block with three arguments and zero aux values.
export function (mutable b: &Block).new_value3(pos: src::XPos, op: Op, t: &types::Type, mutable arg0: &Value, mutable arg1: &Value, mutable arg2: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.args = v.argstorage[..<3]
    v.argstorage[0] = arg0
    v.argstorage[1] = arg1
    v.argstorage[2] = arg2
    arg0.uses += 1
    arg1.uses += 1
    arg2.uses += 1
    return v
}

// Block.new_value3_i returns a new value in the block with three arguments and an auxint value.
export function (mutable b: &Block).new_value3_i(pos: src::XPos, op: Op, t: &types::Type, auxint: int64, mutable arg0: &Value, mutable arg1: &Value, mutable arg2: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.args = v.argstorage[..<3]
    v.argstorage[0] = arg0
    v.argstorage[1] = arg1
    v.argstorage[2] = arg2
    arg0.uses += 1
    arg1.uses += 1
    arg2.uses += 1
    return v
}

// Block.new_value3_a returns a new value in the block with three argument and an aux value.
export function (mutable b: &Block).new_value3_a(pos: src::XPos, op: Op, t: &types::Type, aux: Aux, mutable arg0: &Value, mutable arg1: &Value, mutable arg2: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.aux = aux
    v.args = v.argstorage[..<3]
    v.argstorage[0] = arg0
    v.argstorage[1] = arg1
    v.argstorage[2] = arg2
    arg0.uses += 1
    arg1.uses += 1
    arg2.uses += 1
    return v
}

// Block.new_value4 returns a new value in the block with four arguments and zero aux values.
export function (mutable b: &Block).new_value4(pos: src::XPos, op: Op, t: &types::Type, mutable arg0: &Value, mutable arg1: &Value, mutable arg2: &Value, mutable arg3: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.args = [arg0, arg1, arg2, arg3]
    arg0.uses += 1
    arg1.uses += 1
    arg2.uses += 1
    arg3.uses += 1
    return v
}

// Block.new_value4_a returns a new value in the block with four arguments and zero aux values.
export function (mutable b: &Block).new_value4_a(pos: src::XPos, op: Op, t: &types::Type, aux: Aux, mutable arg0: &Value, mutable arg1: &Value, mutable arg2: &Value, mutable arg3: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = 0
    v.aux = aux
    v.args = [arg0, arg1, arg2, arg3]
    arg0.uses += 1
    arg1.uses += 1
    arg2.uses += 1
    arg3.uses += 1
    return v
}

// Block.new_value4_i returns a new value in the block with four arguments and auxint value.
export function (mutable b: &Block).new_value4_i(pos: src::XPos, op: Op, t: &types::Type, auxint: int64, mutable arg0: &Value, mutable arg1: &Value, mutable arg2: &Value, mutable arg3: &Value) -> &Value {
    let mutable v = b.func.new_value(op, t, b, pos)
    v.aux_int = auxint
    v.args = [arg0, arg1, arg2, arg3]
    arg0.uses += 1
    arg1.uses += 1
    arg2.uses += 1
    arg3.uses += 1
    return v
}

// Func.const_val returns a constant value for c.
function (mutable f: &Func).const_val(op: Op, t: &types::Type, c: int64, set_aux_int: boolean) -> &Value {
    if f.constants == nil {
        f.constants = ({int64: [&Value]})::new()
    }
    let vv = f.constants[c]
    for v in vv {
        if v.op == op and v.type.compare(t) == types::CM_PEQ {
            if set_aux_int and v.aux_int != c {
                panic(fmt::sprintf("cached const %s should have AuxInt of %d", v.long_string(), c))
            }
            return v
        }
    }
    let mutable v: &Value = nil
    if set_aux_int {
        v = f.entry.new_value0_i(src::no_x_pos, op, t, c)
    } else {
        v = f.entry.new_value0(src::no_x_pos, op, t)
    }
    f.constants[c] = vv.appending(v)
    v.in_cache = true
    return v
}

const CONST_SLICE_MAGIC = 1122334455

const CONST_INTERFACE_MAGIC = 2233445566

const CONST_NIL_MAGIC = 3344556677

const CONST_EMPTY_STRING_MAGIC = 4455667788

// Func.const_bool returns an int constant representing its argument.
export function (mutable f: &Func).const_bool(t: &types::Type, c: boolean) -> &Value {
    let mutable i = 0 as int64
    if c {
        i = 1
    }
    return f.const_val(OP_CONST_BOOL, t, i, true)
}

export function (mutable f: &Func).const_int8(t: &types::Type, c: int8) -> &Value {
    return f.const_val(OP_CONST8, t, c as int64, true)
}

export function (mutable f: &Func).const_int16(t: &types::Type, c: int16) -> &Value {
    return f.const_val(OP_CONST16, t, c as int64, true)
}

export function (mutable f: &Func).const_int32(t: &types::Type, c: int32) -> &Value {
    return f.const_val(OP_CONST32, t, c as int64, true)
}

export function (mutable f: &Func).const_int64(t: &types::Type, c: int64) -> &Value {
    return f.const_val(OP_CONST64, t, c, true)
}

export function (mutable f: &Func).const_float32(t: &types::Type, c: float) -> &Value {
    return f.const_val(OP_CONST32_F, t, math::float64bits(c as float32 as float) as int64, true)
}

export function (mutable f: &Func).const_float64(t: &types::Type, c: float) -> &Value {
    return f.const_val(OP_CONST64_F, t, math::float64bits(c) as int64, true)
}

export function (mutable f: &Func).const_slice(t: &types::Type) -> &Value {
    return f.const_val(OP_CONST_SLICE, t, CONST_SLICE_MAGIC, false)
}

export function (mutable f: &Func).const_interface(t: &types::Type) -> &Value {
    return f.const_val(OP_CONST_INTERFACE, t, CONST_INTERFACE_MAGIC, false)
}

export function (mutable f: &Func).const_nil(t: &types::Type) -> &Value {
    return f.const_val(OP_CONST_NIL, t, CONST_NIL_MAGIC, false)
}

export function (mutable f: &Func).const_empty_string(t: &types::Type) -> &Value {
    let mutable v = f.const_val(OP_CONST_STRING, t, CONST_EMPTY_STRING_MAGIC, false)
    v.aux = string_to_aux("")
    return v
}

export function (mutable f: &Func).const_off_ptr_sp(t: &types::Type, c: int64, sp: &Value) -> &Value {
    let mutable v = f.const_val(OP_OFF_PTR, t, c, true)
    if v.args.length() == 0 {
        v.add_arg(sp)
    }
    return v
}

export function (f: &Func).frontend() -> Frontend {
    return f.fe
}

export function (f: &Func).warnl(pos: src::XPos, msg: string, args: [any]...) {
    f.fe.warnl(pos, msg, args...)
}

export function (f: &Func).logf(msg: string, args: [any]...) {
    f.fe.logf(msg, args...)
}

export function (f: &Func).log() -> boolean {
    return f.fe.log()
}

export function (mutable f: &Func).fatalf(msg: string, args: [any]...) {
    let stats = "crashed"
    if f.log() {
        f.logf("  pass %s end %s\n", f.pass.name, stats)
        print_func(f)
    }
    if f.html_writer != nil {
        f.html_writer.write_phase(f.pass.name, fmt::sprintf("%s <span class=\"stats\">%s</span>", f.pass.name, stats))
        f.html_writer.flush_phases()
    }
    f.fe.fatalf(f.entry.pos, msg, args...)
}

// Func.postorder_inner returns the reachable blocks in f in a postorder traversal.
function (mutable f: &Func).postorder_inner() -> [&Block] {
    if f.cached_postorder == nil {
        f.cached_postorder = postorder(f)
    }
    return f.cached_postorder
}

export function (mutable f: &Func).postorder() -> [&Block] {
    return f.postorder_inner()
}

// Func.idom returns a map from block ID to the immediate dominator of that block.
// f.Entry.ID maps to nil. Unreachable blocks map to nil as well.
export function (mutable f: &Func).idom() -> [&Block] {
    if f.cached_idom == nil {
        f.cached_idom = dominators(f)
    }
    return f.cached_idom
}

// Func.sdom returns a sparse tree representing the dominator relationships
// among the blocks of f.
export function (mutable f: &Func).sdom() -> SparseTree {
    if f.cached_sdom == nil {
        f.cached_sdom = new_sparse_tree(f, f.idom())
    }
    return f.cached_sdom
}

// Func.loopnest returns the loop nest information for f.
function (mutable f: &Func).loopnest() -> &Loopnest {
    if f.cached_loopnest == nil {
        f.cached_loopnest = loopnestfor(f)
    }
    return f.cached_loopnest
}

// Func.invalidate_cfg tells f that its CFG has changed.
function (mutable f: &Func).invalidate_cfg() {
    f.cached_postorder = nil
    f.cached_idom = nil
    f.cached_sdom = nil
    f.cached_loopnest = nil
}

// Func.debug_hash_match returns
// base.DebugHashMatch(this function's package.name)
// for use in bug isolation.  The return value is true unless
// environment variable GOCOMPILEDEBUG=gossahash=X is set, in which case "it depends on X".
// See `base::debug_hash_match` for more information.
export function (f: &Func).debug_hash_match() -> boolean {
    if not base::has_debug_hash() {
        return true
    }
    let sym = f.fe.func().sym()
    return base::debug_hash_match_pkg_func(sym.pkg.path, sym.name)
}

function (mutable f: &Func).sp_sb() -> (&Value, &Value) {
    let mutable sp: &Value = nil
    let mutable sb: &Value = nil
    let initpos = src::no_x_pos
    for v in f.entry.values {
        if v.op == OP_SB {
            sb = v
        }
        if v.op == OP_SP {
            sp = v
        }
        if sb != nil and sp != nil {
            return (sp, sb)
        }
    }
    if sb == nil {
        sb = f.entry.new_value0(initpos.with_not_stmt(), OP_SB, f.config.types.uintptr)
    }
    if sp == nil {
        sp = f.entry.new_value0(initpos.with_not_stmt(), OP_SP, f.config.types.uintptr)
    }
    return (sp, sb)
}

// Func.use_fma allows targeted debugging w/ GOFMAHASH
// If you have an architecture-dependent FP glitch, this will help you find it.
function (f: &Func).use_fma(v: &Value) -> boolean {
    if base::fma_hash == nil {
        return true
    }
    return base::fma_hash.match_pos(v.pos, nil)
}

// Func.new_local returns a new anonymous local variable of the given type.
export function (f: &Func).new_local(pos: src::XPos, typ: &types::Type) -> &ir::Name {
    let mutable nn = typecheck::temp_at(pos, f.fe.func(), typ)
    nn.set_non_mergeable(true)
    return nn
}

//go:linkname is_merge_candidate cmd/compile/internal/ssa.IsMergeCandidate
// is_merge_candidate returns true if variable n could participate in
// stack slot merging. For now we're restricting the set to things to
// items larger than what CanSSA would allow (approximateky, we disallow things
// marked as open defer slots so as to avoid complicating liveness
// analysis.
export function is_merge_candidate(mutable n: &ir::Name) -> boolean {
    if base::debug.merge_locals == 0 or base::flag.n != 0 or n.class != ir::PAUTO or n.type().size() <= (3 * types::ptr_size) as int64 or n.addrtaken() or n.non_mergeable() or n.open_defer_slot() {
        return false
    }
    return true
}
