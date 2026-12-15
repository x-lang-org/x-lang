// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/ssa/memcombine.x
module ssa

import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.src
import cmp
import slices
import unsafe as _

// memcombine combines smaller loads and stores into larger ones.
// We ensure this generates good code for encoding/binary operations.
// It may help other cases also.
function memcombine(f: &Func) {
    if not f.config.unaligned_ok {
        return
    }
    memcombine_loads(f)
    memcombine_stores(f)
}

//x:linkname memcombine_loads cmd/compile/internal/ssa.memcombineLoads
function memcombine_loads(mutable f: &Func) {
    let mutable mark = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(mark)
    let mutable order: [&Value] = nil
    for b in f.blocks {
        for v in b.values {
            if v.op == OP_OR16 or v.op == OP_OR32 or v.op == OP_OR64 {
                mark.add(v.args[0].id)
                mark.add(v.args[1].id)
            }
        }
    }
    for b in f.blocks {
        order = order[..<0]
        for v in b.values {
            if v.op != OP_OR16 and v.op != OP_OR32 and v.op != OP_OR64 {
                continue
            }
            if mark.contains(v.id) {
                continue
            }
            let mutable i = order.length()
            order = order.appending(v)
            while i < order.length() {
                let x = order[i]
                {
                    let mutable j = 0
                    while j < 2 {
                        let a = x.args[j]
                        if a.op == OP_OR16 or a.op == OP_OR32 or a.op == OP_OR64 {
                            order = order.appending(a)
                        }
                        j += 1
                    }
                }
                i += 1
            }
        }
        for v in order {
            let mutable max = f.config.reg_size
            when v.op is {
                OP_OR64 => {
                }
                OP_OR32 => {
                    max = 4
                }
                OP_OR16 => {
                    max = 2
                }
                _ => {
                    continue
                }
            }
            {
                let mutable n = max
                while n > 1 {
                    if combine_loads(v, n) {
                        break
                    }
                    n /= 2
                }
            }
        }
    }
}

// A BaseAddress represents the address ptr+idx, where
// ptr is a pointer type and idx is an integer type.
// idx may be nil, in which case it is treated as 0.
export struct BaseAddress {
    ptr: &Value,
    idx: &Value,
}

//x:linkname split_ptr cmd/compile/internal/ssa.splitPtr
// split_ptr returns the base address of ptr and any
// constant offset from that base.
// BaseAddress{ptr,nil},0 is always a valid result, but splitPtr
// tries to peel away as many constants into off as possible.
function split_ptr(mutable ptr: &Value) -> (BaseAddress, int64) {
    let mutable idx: &Value = nil
    let mutable off: int64 = 0
    loop {
        if ptr.op == OP_OFF_PTR {
            off += ptr.aux_int
            ptr = ptr.args[0]
        } else if ptr.op == OP_ADD_PTR {
            if idx != nil {
                return (BaseAddress { ptr: ptr, idx: idx }, off)
            }
            idx = ptr.args[1]
            if idx.op == OP_ADD32 or idx.op == OP_ADD64 {
                if idx.args[0].op == OP_CONST32 or idx.args[0].op == OP_CONST64 {
                    off += idx.args[0].aux_int
                    idx = idx.args[1]
                } else if idx.args[1].op == OP_CONST32 or idx.args[1].op == OP_CONST64 {
                    off += idx.args[1].aux_int
                    idx = idx.args[0]
                }
            }
            ptr = ptr.args[0]
        } else {
            return (BaseAddress { ptr: ptr, idx: idx }, off)
        }
    }
}

//x:linkname combine_loads cmd/compile/internal/ssa.combineLoads
function combine_loads(mutable root: &Value, n: int64) -> boolean {
    let or_op = root.op
    let mutable shift_op: Op = 0
    when or_op is {
        OP_OR64 => {
            shift_op = OP_LSH64X64
        }
        OP_OR32 => {
            shift_op = OP_LSH32X64
        }
        OP_OR16 => {
            shift_op = OP_LSH16X64
        }
        _ => {
            return false
        }
    }
    let mutable a = ([&Value])::with_capacity(8)
    a = a.appending(root)
    {
        let mutable i = 0
        while i < a.length() and a.length() as int64 < n {
            let v = a[i]
            if v.uses != 1 and v != root {
                return false
            }
            if v.op == or_op {
                a[i] = v.args[0]
                a = a.appending(v.args[1])
                i -= 1
            }
            i += 1
        }
    }
    if a.length() as int64 != n {
        return false
    }
    let mutable v = a[0]
    if v.op == shift_op {
        v = v.args[0]
    }
    let mutable ext_op: Op = 0
    if (or_op == OP_OR64 and (v.op == OP_ZERO_EXT8TO64 or v.op == OP_ZERO_EXT16TO64 or v.op == OP_ZERO_EXT32TO64)) or (or_op == OP_OR32 and (v.op == OP_ZERO_EXT8TO32 or v.op == OP_ZERO_EXT16TO32)) or (or_op == OP_OR16 and v.op == OP_ZERO_EXT8TO16) {
        ext_op = v.op
        v = v.args[0]
    } else {
        return false
    }
    if v.op != OP_LOAD {
        return false
    }
    let (base, _) = split_ptr(v.args[0])
    let mem = v.args[1]
    let size = v.type.size()
    if root.block.func.config.arch == "S390X" {
        if base.ptr.op == OP_ADDR {
            return false
        }
    }
    // Check all the entries, extract useful info.
    struct LoadRecord {
        load: &Value,
        offset: int64,
        shift: int64,
    }
    let mutable r = ([LoadRecord])::with_length_and_capacity(n, 8)
    {
        let mutable i = 0 as int64
        while i < n {
            let mutable v = a[i]
            if v.uses != 1 {
                return false
            }
            let mutable shift = 0 as int64
            if v.op == shift_op {
                if v.args[1].op != OP_CONST64 {
                    return false
                }
                shift = v.args[1].aux_int
                v = v.args[0]
                if v.uses != 1 {
                    return false
                }
            }
            if v.op != ext_op {
                return false
            }
            let load = v.args[0]
            if load.op != OP_LOAD {
                return false
            }
            if load.uses != 1 {
                return false
            }
            if load.args[1] != mem {
                return false
            }
            let (p, off) = split_ptr(load.args[0])
            if p != base {
                return false
            }
            r[i] = LoadRecord { load: load, offset: off, shift: shift }
            i += 1
        }
    }
    slices::sort_func(r, function(a: LoadRecord, b: LoadRecord) -> integer {
        return cmp::compare(a.offset, b.offset)
    })
    {
        let mutable i = 0 as int64
        while i < n {
            if r[i].offset != r[0].offset + i * size {
                return false
            }
            i += 1
        }
    }
    let shift0 = r[0].shift
    let mutable is_little_endian = true
    {
        let mutable i = 0 as int64
        while i < n {
            if r[i].shift != shift0 + i * size * 8 {
                is_little_endian = false
                break
            }
            i += 1
        }
    }
    let mutable is_big_endian = true
    {
        let mutable i = 0 as int64
        while i < n {
            if r[i].shift != shift0 - i * size * 8 {
                is_big_endian = false
                break
            }
            i += 1
        }
    }
    if not is_little_endian and not is_big_endian {
        return false
    }
    let mutable loads = ([&Value])::with_length_and_capacity(n, 8)
    {
        let mutable i = 0 as int64
        while i < n {
            loads[i] = r[i].load
            i += 1
        }
    }
    let mutable load_block = merge_point(root.block, loads...)
    if load_block == nil {
        return false
    }
    let mutable pos = src::no_x_pos
    for load in loads {
        if load.block == load_block {
            pos = load.pos
            break
        }
    }
    if pos == src::no_x_pos {
        return false
    }
    let need_swap = (is_little_endian and root.block.func.config.big_endian) or (is_big_endian and not root.block.func.config.big_endian)
    if need_swap and (size != 1 or not root.block.func.config.have_byte_swap(n)) {
        return false
    }
    v = load_block.new_value2(pos, OP_LOAD, size_type(n * size), r[0].load.args[0], mem)
    if need_swap {
        v = byte_swap(load_block, pos, v)
    }
    if n * size < root.type.size() {
        v = zero_extend(load_block, pos, v, n * size, root.type.size())
    }
    if is_little_endian and shift0 != 0 {
        v = left_shift(load_block, pos, v, shift0)
    }
    if is_big_endian and shift0 - (n - 1) * size * 8 != 0 {
        v = left_shift(load_block, pos, v, shift0 - (n - 1) * size * 8)
    }
    root.reset(OP_COPY)
    root.add_arg(v)
    {
        let mutable i = 0 as int64
        while i < n {
            clobber(r[i].load)
            i += 1
        }
    }
    return true
}

//x:linkname memcombine_stores cmd/compile/internal/ssa.memcombineStores
function memcombine_stores(mutable f: &Func) {
    let mutable mark = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(mark)
    let mutable order: [&Value] = nil
    for b in f.blocks {
        mark.clear()
        for v in b.values {
            if v.op == OP_STORE {
                mark.add(v.memory_arg().id)
            }
        }
        order = order[..<0]
        for v in b.values {
            if v.op != OP_STORE {
                continue
            }
            if mark.contains(v.id) {
                continue
            }
            loop {
                order = order.appending(v)
                v = v.args[2]
                if v.block != b or v.op != OP_STORE {
                    break
                }
            }
        }
        for v in order {
            if v.op != OP_STORE {
                continue
            }
            let size = (assert_as<&types::Type>(v.aux)).size()
            if size >= f.config.reg_size or size == 0 {
                continue
            }
            combine_stores(v)
        }
    }
}

//x:linkname combine_stores cmd/compile/internal/ssa.combineStores
// combine_stores tries to combine the stores ending in root.
function combine_stores(mutable root: &Value) {
    let max_reg_size = root.block.func.config.reg_size
    struct StoreRecord {
        store: &Value,
        offset: int64,
        size: int64,
    }
    let get_shift_base = function(a: [StoreRecord]) -> &Value {
        let mutable x = a[0].store.args[1]
        let mutable y = a[1].store.args[1]
        when x.op is {
            OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 | OP_TRUNC32TO8 | OP_TRUNC32TO16 | OP_TRUNC16TO8 => {
                x = x.args[0]
            }
            _ => {
                return nil
            }
        }
        when y.op is {
            OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 | OP_TRUNC32TO8 | OP_TRUNC32TO16 | OP_TRUNC16TO8 => {
                y = y.args[0]
            }
            _ => {
                return nil
            }
        }
        let mutable x2: &Value = nil
        when x.op is {
            OP_RSH64_UX64 | OP_RSH32_UX64 | OP_RSH16_UX64 => {
                x2 = x.args[0]
            }
            _ => {
            }
        }
        let mutable y2: &Value = nil
        when y.op is {
            OP_RSH64_UX64 | OP_RSH32_UX64 | OP_RSH16_UX64 => {
                y2 = y.args[0]
            }
            _ => {
            }
        }
        if y2 == x {
            return x
        }
        if x2 == y {
            return y
        }
        if x2 == y2 {
            return x2
        }
        return nil
    }
    let is_shift_base = function(v: &Value, base: &Value) -> boolean {
        let mutable val = v.args[1]
        when val.op is {
            OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 | OP_TRUNC32TO8 | OP_TRUNC32TO16 | OP_TRUNC16TO8 => {
                val = val.args[0]
            }
            _ => {
                return false
            }
        }
        if val == base {
            return true
        }
        when val.op is {
            OP_RSH64_UX64 | OP_RSH32_UX64 | OP_RSH16_UX64 => {
                val = val.args[0]
            }
            _ => {
                return false
            }
        }
        return val == base
    }
    let shift = function(v: &Value, base: &Value) -> int64 {
        let mutable val = v.args[1]
        when val.op is {
            OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 | OP_TRUNC32TO8 | OP_TRUNC32TO16 | OP_TRUNC16TO8 => {
                val = val.args[0]
            }
            _ => {
                return -1
            }
        }
        if val == base {
            return 0
        }
        when val.op is {
            OP_RSH64_UX64 | OP_RSH32_UX64 | OP_RSH16_UX64 => {
                val = val.args[1]
            }
            _ => {
                return -1
            }
        }
        if val.op != OP_CONST64 {
            return -1
        }
        return val.aux_int
    }
    let mutable all_mergeable = ([StoreRecord])::with_capacity(8)
    let (rbase, roff) = split_ptr(root.args[0])
    if root.block.func.config.arch == "S390X" {
        if rbase.ptr.op == OP_ADDR {
            return
        }
    }
    all_mergeable = all_mergeable.appending(StoreRecord { store: root, offset: roff, size: (assert_as<&types::Type>(root.aux)).size() })
    let mutable all_mergeable_size = (assert_as<&types::Type>(root.aux)).size()
    {
        let mutable i = 1
        let mutable x = root.args[2]
        while i < 8 {
            if x.op != OP_STORE {
                break
            }
            if x.block != root.block {
                break
            }
            if x.uses != 1 {
                break
            }
            let x_size = (assert_as<&types::Type>(x.aux)).size()
            if x_size == 0 {
                break
            }
            if x_size > max_reg_size - all_mergeable_size {
                break
            }
            let (base, off) = split_ptr(x.args[0])
            if base != rbase {
                break
            }
            all_mergeable = all_mergeable.appending(StoreRecord { store: x, offset: off, size: x_size })
            all_mergeable_size += x_size
            (i, x) = (i + 1, x.args[2])
        }
    }
    if all_mergeable.length() <= 1 {
        return
    }
    let mutable mergeable_set = ({int64: [StoreRecord]})::new()
    {
        let mutable i = 0
        let mutable size = 0 as int64
        while i < all_mergeable.length() {
            size += all_mergeable[i].size
            for bucket_size in (([int64]) { 8, 4, 2 }) {
                if size == bucket_size {
                    mergeable_set[size] = slices::clone(all_mergeable[..<i + 1])
                    break
                }
            }
            i += 1
        }
    }
    let mutable a: [StoreRecord] = nil
    let mutable a_total_size: int64 = 0
    let mutable mem: &Value = nil
    let mutable pos = src::XPos {}
    for s in (([int64]) { 8, 4, 2 }) {
        let candidate = mergeable_set[s]
        if candidate.length() >= 2 {
            mem = candidate[candidate.length() - 1].store.args[2]
            pos = candidate[candidate.length() - 1].store.pos
            slices::sort_func(candidate, function(sr1: StoreRecord, sr2: StoreRecord) -> integer {
                return cmp::compare(sr1.offset, sr2.offset)
            })
            let mutable sequential = true
            {
                let mutable i = 1
                while i < candidate.length() {
                    if candidate[i].offset != candidate[i - 1].offset + candidate[i - 1].size {
                        sequential = false
                        break
                    }
                    i += 1
                }
            }
            if sequential {
                a = candidate
                a_total_size = s
                break
            }
        }
    }
    if a.length() <= 1 {
        return
    }
    let ptr = a[0].store.args[0]
    let mutable is_const = true
    for i in 0..<a.length() {
        when a[i].store.args[1].op is {
            OP_CONST32 | OP_CONST16 | OP_CONST8 | OP_CONST_BOOL => {
            }
            _ => {
                is_const = false
            }
        }
        if not is_const {
            break
        }
    }
    if is_const {
        let mutable c: int64 = 0
        for i in 0..<a.length() {
            let mask = ((1 as int64) << (8 * a[i].size)) - 1
            let mutable s = 8 * (a[i].offset - a[0].offset)
            if root.block.func.config.big_endian {
                s = (a_total_size - a[i].size) * 8 - s
            }
            c |= (a[i].store.args[1].aux_int & mask) << s
        }
        let mutable cv: &Value = nil
        when a_total_size is {
            2 => {
                cv = root.block.func.const_int16(types::types[types::TUINT16], c as int16)
            }
            4 => {
                cv = root.block.func.const_int32(types::types[types::TUINT32], c as int32)
            }
            8 => {
                cv = root.block.func.const_int64(types::types[types::TUINT64], c)
            }
        }
        for i in 0..<a.length() {
            let mutable v = a[i].store
            if v == root {
                v.aux = cv.type
                v.pos = pos
                v.set_arg(0, ptr)
                v.set_arg(1, cv)
                v.set_arg(2, mem)
            } else {
                clobber(v)
                v.type = types::types[types::TBOOL]
            }
        }
        return
    }
    let mutable load_mem: &Value = nil
    let mutable load_base = BaseAddress {}
    let mutable load_idx: int64 = 0
    for i in 0..<a.length() {
        let mutable load = a[i].store.args[1]
        if load.op != OP_LOAD {
            load_mem = nil
            break
        }
        if load.uses != 1 {
            load_mem = nil
            break
        }
        if load.type.has_pointers() {
            load_mem = nil
            break
        }
        let mem = load.args[1]
        let (base, idx) = split_ptr(load.args[0])
        if load_mem == nil {
            load_mem = mem
            load_base = base
            load_idx = idx
            continue
        }
        if base != load_base or mem != load_mem {
            load_mem = nil
            break
        }
        if idx != load_idx + (a[i].offset - a[0].offset) {
            load_mem = nil
            break
        }
    }
    if load_mem != nil {
        let mutable load = a[0].store.args[1]
        when a_total_size is {
            2 => {
                load.type = types::types[types::TUINT16]
            }
            4 => {
                load.type = types::types[types::TUINT32]
            }
            8 => {
                load.type = types::types[types::TUINT64]
            }
        }
        for i in 0..<a.length() {
            let mutable v = a[i].store
            if v == root {
                v.aux = load.type
                v.pos = pos
                v.set_arg(0, ptr)
                v.set_arg(1, load)
                v.set_arg(2, mem)
            } else {
                clobber(v)
                v.type = types::types[types::TBOOL]
            }
        }
        return
    }
    let shift_base = get_shift_base(a)
    if shift_base == nil {
        return
    }
    for i in 0..<a.length() {
        if not is_shift_base(a[i].store, shift_base) {
            return
        }
    }
    let mutable is_little_endian = true
    let shift0 = shift(a[0].store, shift_base)
    {
        let mutable i = 1
        while i < a.length() {
            if shift(a[i].store, shift_base) != shift0 + (a[i].offset - a[0].offset) * 8 {
                is_little_endian = false
                break
            }
            i += 1
        }
    }
    let mutable is_big_endian = true
    let mutable shifted_size = 0 as int64
    {
        let mutable i = 1
        while i < a.length() {
            shifted_size += a[i].size
            if shift(a[i].store, shift_base) != shift0 - shifted_size * 8 {
                is_big_endian = false
                break
            }
            i += 1
        }
    }
    if not is_little_endian and not is_big_endian {
        return
    }
    let need_swap = (is_little_endian and root.block.func.config.big_endian) or (is_big_endian and not root.block.func.config.big_endian)
    if need_swap and (a.length() as int64 != a_total_size or not root.block.func.config.have_byte_swap(a_total_size)) {
        return
    }
    let mutable sv = shift_base
    if is_little_endian and shift0 != 0 {
        sv = right_shift(root.block, root.pos, sv, shift0)
    }
    shifted_size = a_total_size - a[0].size
    if is_big_endian and shift0 - shifted_size * 8 != 0 {
        sv = right_shift(root.block, root.pos, sv, shift0 - shifted_size * 8)
    }
    if sv.type.size() > a_total_size {
        sv = truncate(root.block, root.pos, sv, sv.type.size(), a_total_size)
    }
    if need_swap {
        sv = byte_swap(root.block, root.pos, sv)
    }
    for i in 0..<a.length() {
        let mutable v = a[i].store
        if v == root {
            v.aux = sv.type
            v.pos = pos
            v.set_arg(0, ptr)
            v.set_arg(1, sv)
            v.set_arg(2, mem)
        } else {
            clobber(v)
            v.type = types::types[types::TBOOL]
        }
    }
}

//x:linkname size_type cmd/compile/internal/ssa.sizeType
function size_type(size: int64) -> &types::Type {
    when size is {
        8 => {
            return types::types[types::TUINT64]
        }
        4 => {
            return types::types[types::TUINT32]
        }
        2 => {
            return types::types[types::TUINT16]
        }
        _ => {
            base::fatalf("bad size %d\n", size)
            return nil
        }
    }
}

function truncate(mutable b: &Block, pos: src::XPos, v: &Value, from: int64, to: int64) -> &Value {
    when from * 10 + to is {
        82 => {
            return b.new_value1(pos, OP_TRUNC64TO16, types::types[types::TUINT16], v)
        }
        84 => {
            return b.new_value1(pos, OP_TRUNC64TO32, types::types[types::TUINT32], v)
        }
        42 => {
            return b.new_value1(pos, OP_TRUNC32TO16, types::types[types::TUINT16], v)
        }
        _ => {
            base::fatalf("bad sizes %d %d\n", from, to)
            return nil
        }
    }
}

//x:linkname zero_extend cmd/compile/internal/ssa.zeroExtend
function zero_extend(mutable b: &Block, pos: src::XPos, v: &Value, from: int64, to: int64) -> &Value {
    when from * 10 + to is {
        24 => {
            return b.new_value1(pos, OP_ZERO_EXT16TO32, types::types[types::TUINT32], v)
        }
        28 => {
            return b.new_value1(pos, OP_ZERO_EXT16TO64, types::types[types::TUINT64], v)
        }
        48 => {
            return b.new_value1(pos, OP_ZERO_EXT32TO64, types::types[types::TUINT64], v)
        }
        _ => {
            base::fatalf("bad sizes %d %d\n", from, to)
            return nil
        }
    }
}

//x:linkname left_shift cmd/compile/internal/ssa.leftShift
function left_shift(mutable b: &Block, pos: src::XPos, mutable v: &Value, shift: int64) -> &Value {
    let s = b.func.const_int64(types::types[types::TUINT64], shift)
    let size = v.type.size()
    when size is {
        8 => {
            return b.new_value2(pos, OP_LSH64X64, v.type, v, s)
        }
        4 => {
            return b.new_value2(pos, OP_LSH32X64, v.type, v, s)
        }
        2 => {
            return b.new_value2(pos, OP_LSH16X64, v.type, v, s)
        }
        _ => {
            base::fatalf("bad size %d\n", size)
            return nil
        }
    }
}

//x:linkname right_shift cmd/compile/internal/ssa.rightShift
function right_shift(mutable b: &Block, pos: src::XPos, mutable v: &Value, shift: int64) -> &Value {
    let s = b.func.const_int64(types::types[types::TUINT64], shift)
    let size = v.type.size()
    when size is {
        8 => {
            return b.new_value2(pos, OP_RSH64_UX64, v.type, v, s)
        }
        4 => {
            return b.new_value2(pos, OP_RSH32_UX64, v.type, v, s)
        }
        2 => {
            return b.new_value2(pos, OP_RSH16_UX64, v.type, v, s)
        }
        _ => {
            base::fatalf("bad size %d\n", size)
            return nil
        }
    }
}

//x:linkname byte_swap cmd/compile/internal/ssa.byteSwap
function byte_swap(mutable b: &Block, pos: src::XPos, mutable v: &Value) -> &Value {
    when v.type.size() is {
        8 => {
            return b.new_value1(pos, OP_BSWAP64, v.type, v)
        }
        4 => {
            return b.new_value1(pos, OP_BSWAP32, v.type, v)
        }
        2 => {
            return b.new_value1(pos, OP_BSWAP16, v.type, v)
        }
        _ => {
            v.fatalf("bad size %d\n", v.type.size())
            return nil
        }
    }
}
