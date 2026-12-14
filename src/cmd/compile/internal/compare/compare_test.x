// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/compare/compare_test.go
module compare

import cmd.compile.internal.base
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import cmd.internal.sys
import testing

type Typefn = () -> &types::Type

function init() {
    types::ptr_size = 8
    types::reg_size = 8
    types::max_width = 1 << 50
    base::ctxt = &obj::Link { arch: &obj::LinkArch { arch: &sys::Arch { alignment: 1, can_merge_loads: true } } }
    typecheck::init_universe()
}

export function test_eq_struct_cost(mutable t: &testing::T) {
    let repeat = function(n: integer, typ: &types::Type) -> [&types::Type] {
        let mutable typs = ([&types::Type])::with_length(n)
        for i in 0..<typs.length() {
            typs[i] = typ
        }
        return typs
    }
    let tt: [struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] }] = [struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct without fields",
        cost: 0,
        non_merge_load_cost: 0,
        field_types: nil,
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 1 byte field",
        cost: 1,
        non_merge_load_cost: 1,
        field_types: repeat(1, types::byte_type),
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 8 byte fields",
        cost: 1,
        non_merge_load_cost: 8,
        field_types: repeat(8, types::byte_type),
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 16 byte fields",
        cost: 2,
        non_merge_load_cost: 16,
        field_types: repeat(16, types::byte_type),
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 32 byte fields",
        cost: 4,
        non_merge_load_cost: 32,
        field_types: repeat(32, types::byte_type),
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 2 int32 fields",
        cost: 1,
        non_merge_load_cost: 2,
        field_types: repeat(2, types::types[types::TINT32]),
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 2 int32 fields and 1 int64",
        cost: 2,
        non_merge_load_cost: 3,
        field_types: [types::types[types::TINT32], types::types[types::TINT32], types::types[types::TINT64]],
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 1 int field and 1 string",
        cost: 3,
        non_merge_load_cost: 3,
        field_types: [types::types[types::TINT64], types::types[types::TSTRING]],
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 2 strings",
        cost: 4,
        non_merge_load_cost: 4,
        field_types: repeat(2, types::types[types::TSTRING]),
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with 1 large byte array field",
        cost: 26,
        non_merge_load_cost: 101,
        field_types: [types::new_array(types::types[types::TUINT16], 101)],
    }, struct { name: string, cost: int64, non_merge_load_cost: int64, field_types: [&types::Type] } {
        name: "struct with string array field",
        cost: 4,
        non_merge_load_cost: 4,
        field_types: [types::new_array(types::types[types::TSTRING], 2)],
    }]
    for tc in tt {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable fields = ([&types::Field])::with_length(tc.field_types.length())
            for (i, ftyp) in tc.field_types {
                fields[i] = types::new_field(src::no_x_pos, typecheck::lookup_num("f", i), ftyp)
            }
            let typ = types::new_struct(fields)
            types::calc_size(typ)
            let mutable want = tc.cost
            base::ctxt.arch.arch.can_merge_loads = true
            let mutable actual = eq_struct_cost(typ)
            if actual != want {
                t.common.errorf("CanMergeLoads=true EqStructCost(%v) = %d, want %d", typ, actual, want)
            }
            base::ctxt.arch.arch.can_merge_loads = false
            want = tc.non_merge_load_cost
            actual = eq_struct_cost(typ)
            if actual != want {
                t.common.errorf("CanMergeLoads=false EqStructCost(%v) = %d, want %d", typ, actual, want)
            }
        })
    }
}
