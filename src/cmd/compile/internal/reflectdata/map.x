// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/reflectdata/map.go
module reflectdata

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.rttype
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import internal.abi
import internal.buildcfg

// map_group_type makes the map slot group type given the type of the map.
export function map_group_type(mutable t: &types::Type) -> &types::Type {
    if t.map_type().group != nil {
        return t.map_type().group
    }
    let mutable keytype = t.key()
    let mutable elemtype = t.elem()
    types::calc_size(keytype)
    types::calc_size(elemtype)
    if keytype.size() > abi::MAP_MAX_KEY_BYTES {
        keytype = types::new_ptr(keytype)
    }
    if elemtype.size() > abi::MAP_MAX_ELEM_BYTES {
        elemtype = types::new_ptr(elemtype)
    }
    let mutable fields: [&types::Field] = nil
    if buildcfg::experiment.flags.map_split_group {
        let mutable key_arr = types::new_array(keytype, abi::MAP_GROUP_SLOTS)
        key_arr.set_noalg(true)
        let mutable elem_arr = types::new_array(elemtype, abi::MAP_GROUP_SLOTS)
        elem_arr.set_noalg(true)
        fields = [makefield("ctrl", types::types[types::TUINT64]), makefield("keys", key_arr), makefield("elems", elem_arr)]
    } else {
        let slot_fields: [&types::Field] = [makefield("key", keytype), makefield("elem", elemtype)]
        let mutable slot = types::new_struct(slot_fields)
        slot.set_noalg(true)
        let mutable slot_arr = types::new_array(slot, abi::MAP_GROUP_SLOTS)
        slot_arr.set_noalg(true)
        fields = [makefield("ctrl", types::types[types::TUINT64]), makefield("slots", slot_arr)]
    }
    let mutable group = types::new_struct(fields)
    group.set_noalg(true)
    types::calc_size(group)
    if not types::is_comparable(t.key()) {
        base::fatalf("unsupported map key type for %v", t)
    }
    if group.size() <= 8 {
        base::fatalf("bad group size for %v", t)
    }
    if t.key().size() > abi::MAP_MAX_KEY_BYTES and not keytype.is_ptr() {
        base::fatalf("key indirect incorrect for %v", t)
    }
    if t.elem().size() > abi::MAP_MAX_ELEM_BYTES and not elemtype.is_ptr() {
        base::fatalf("elem indirect incorrect for %v", t)
    }
    t.map_type().group = group
    group.struct_type().map = t
    return group
}

let mutable cached_map_table_type: &types::Type = nil

// map_table_type returns a type interchangeable with internal/runtime/maps.table.
// Make sure this stays in sync with internal/runtime/maps/table.go.
function map_table_type() -> &types::Type {
    if cached_map_table_type != nil {
        return cached_map_table_type
    }
    let fields: [&types::Field] = [
        makefield("used", types::types[types::TUINT16]),
        makefield("capacity", types::types[types::TUINT16]),
        makefield("growthLeft", types::types[types::TUINT16]),
        makefield("localDepth", types::types[types::TUINT8]),
        makefield("index", types::types[types::TINT]),
        makefield("groups_data", types::types[types::TUNSAFEPTR]),
        makefield("groups_lengthMask", types::types[types::TUINT64])
    ]
    let mutable n = ir::new_decl_name_at(src::no_x_pos, ir::OTYPE, ir::pkgs.internal_maps.lookup("table"))
    let mutable table = types::new_named(n)
    n.mini_expr.set_type(table)
    n.mini_expr.mini_node.set_typecheck(1)
    table.set_underlying(types::new_struct(fields))
    types::calc_size(table)
    {
        let size = (3 * 2 + 2 * 1 + 1 * 8 + 2 * types::ptr_size) as int64
        if table.size() != size {
            base::fatalf("internal/runtime/maps.table size not correct: got %d, want %d", table.size(), size)
        }
    }
    cached_map_table_type = table
    return table
}

let mutable cached_map_type: &types::Type = nil

// map_type returns a type interchangeable with internal/runtime/maps.Map.
// Make sure this stays in sync with internal/runtime/maps/map.go.
export function map_type() -> &types::Type {
    if cached_map_type != nil {
        return cached_map_type
    }
    let fields: [&types::Field] = [
        makefield("used", types::types[types::TUINT64]),
        makefield("seed", types::types[types::TUINTPTR]),
        makefield("dirPtr", types::types[types::TUNSAFEPTR]),
        makefield("dirLen", types::types[types::TINT]),
        makefield("globalDepth", types::types[types::TUINT8]),
        makefield("globalShift", types::types[types::TUINT8]),
        makefield("writing", types::types[types::TUINT8]),
        makefield("tombstonePossible", types::types[types::TBOOL]),
        makefield("clearSeq", types::types[types::TUINT64])
    ]
    let mutable n = ir::new_decl_name_at(src::no_x_pos, ir::OTYPE, ir::pkgs.internal_maps.lookup("Map"))
    let mutable m = types::new_named(n)
    n.mini_expr.set_type(m)
    n.mini_expr.mini_node.set_typecheck(1)
    m.set_underlying(types::new_struct(fields))
    types::calc_size(m)
    {
        let size = (2 * 8 + 4 * types::ptr_size) as int64
        if m.size() != size {
            base::fatalf("internal/runtime/maps.Map size not correct: got %d, want %d", m.size(), size)
        }
    }
    cached_map_type = m
    return m
}

let mutable cached_map_iter_type: &types::Type = nil

// map_iter_type returns a type interchangeable with internal/runtime/maps.Iter.
// Make sure this stays in sync with internal/runtime/maps/table.go.
export function map_iter_type() -> &types::Type {
    if cached_map_iter_type != nil {
        return cached_map_iter_type
    }
    let fields: [&types::Field] = [
        makefield("key", types::types[types::TUNSAFEPTR]),
        makefield("elem", types::types[types::TUNSAFEPTR]),
        makefield("typ", types::types[types::TUNSAFEPTR]),
        makefield("m", types::new_ptr(map_type())),
        makefield("groupSlotOffset", types::types[types::TUINT64]),
        makefield("dirOffset", types::types[types::TUINT64]),
        makefield("clearSeq", types::types[types::TUINT64]),
        makefield("globalDepth", types::types[types::TUINT8]),
        makefield("dirIdx", types::types[types::TINT]),
        makefield("tab", types::new_ptr(map_table_type())),
        makefield("group", types::types[types::TUNSAFEPTR]),
        makefield("entryIdx", types::types[types::TUINT64])
    ]
    let mutable n = ir::new_decl_name_at(src::no_x_pos, ir::OTYPE, ir::pkgs.internal_maps.lookup("Iter"))
    let mutable iter = types::new_named(n)
    n.mini_expr.set_type(iter)
    n.mini_expr.mini_node.set_typecheck(1)
    iter.set_underlying(types::new_struct(fields))
    types::calc_size(iter)
    {
        let size = 8 * types::ptr_size + 4 * 8
        if iter.size() != size as int64 {
            base::fatalf("internal/runtime/maps.Iter size not correct: got %d, want %d", iter.size(), size)
        }
    }
    cached_map_iter_type = iter
    return iter
}

function write_map_type(mutable t: &types::Type, mutable lsym: &obj::LSym, c: rttype::Cursor) {
    let mutable gtyp = map_group_type(t)
    let s1 = write_type(t.key())
    let s2 = write_type(t.elem())
    let s3 = write_type(gtyp)
    let hasher = genhash(t.key())
    let mutable keys_off: int64 = 0
    let mutable key_stride: int64 = 0
    let mutable elems_off: int64 = 0
    let mutable elem_stride: int64 = 0
    let mutable elem_off: int64 = 0
    if buildcfg::experiment.flags.map_split_group {
        keys_off = gtyp.field(1).offset
        key_stride = gtyp.field(1).type.elem().size()
        elems_off = gtyp.field(2).offset
        elem_stride = gtyp.field(2).type.elem().size()
    } else {
        keys_off = gtyp.field(1).offset
        let mutable slot_typ = gtyp.field(1).type.elem()
        let slot_size = slot_typ.size()
        let elem_off_in_slot = slot_typ.field(1).offset
        key_stride = slot_size
        elems_off = keys_off + elem_off_in_slot
        elem_stride = slot_size
        elem_off = slot_typ.field(1).offset
    }
    c.field("Key").write_ptr(s1)
    c.field("Elem").write_ptr(s2)
    c.field("Group").write_ptr(s3)
    c.field("Hasher").write_ptr(hasher)
    c.field("GroupSize").write_uintptr(gtyp.size() as uint64)
    c.field("KeysOff").write_uintptr(keys_off as uint64)
    c.field("KeyStride").write_uintptr(key_stride as uint64)
    c.field("ElemsOff").write_uintptr(elems_off as uint64)
    c.field("ElemStride").write_uintptr(elem_stride as uint64)
    c.field("ElemOff").write_uintptr(elem_off as uint64)
    let mutable flags: uint32 = 0
    if needkeyupdate(t.key()) {
        flags |= abi::MAP_NEED_KEY_UPDATE
    }
    if hash_might_panic(t.key()) {
        flags |= abi::MAP_HASH_MIGHT_PANIC
    }
    if t.key().size() > abi::MAP_MAX_KEY_BYTES {
        flags |= abi::MAP_INDIRECT_KEY
    }
    if t.elem().size() > abi::MAP_MAX_ELEM_BYTES {
        flags |= abi::MAP_INDIRECT_ELEM
    }
    c.field("Flags").write_uint32(flags)
    {
        let u = t.underlying()
        if u != t {
            lsym.add_rel(base::ctxt, obj::Reloc { type: objabi::R_KEEP, sym: write_type(u) })
        }
    }
}
