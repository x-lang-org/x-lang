// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/compiletype.go
module abi

import unsafe as _

//go:linkname common_size internal/abi.CommonSize
// common_size returns sizeof(Type) for a compilation target with a given ptrSize
export function common_size(ptr_size: integer) -> integer {
    return 4 * ptr_size + 8 + 8
}

//go:linkname struct_field_size internal/abi.StructFieldSize
// struct_field_size returns sizeof(StructField) for a compilation target with a given ptrSize
export function struct_field_size(ptr_size: integer) -> integer {
    return 3 * ptr_size
}

//go:linkname uncommon_size internal/abi.UncommonSize
// uncommon_size returns sizeof(UncommonType).  This currently does not depend on ptrSize.
// This exported function is in an internal package, so it may change to depend on ptrSize in the future.
export function uncommon_size() -> uint64 {
    return 4 + 2 + 2 + 4 + 4
}

//go:linkname t_flag_off internal/abi.TFlagOff
// t_flag_off returns the offset of Type.TFlag for a compilation target with a given ptrSize
export function t_flag_off(ptr_size: integer) -> integer {
    return 2 * ptr_size + 4
}

//go:linkname i_tab_type_off internal/abi.ITabTypeOff
// i_tab_type_off returns the offset of ITab.Type for a compilation target with a given ptrSize
export function i_tab_type_off(ptr_size: integer) -> integer {
    return ptr_size
}

//go:linkname r_type_size internal/abi.RTypeSize
// r_type_size returns sizeof(kindType) for a compilation target with a given ptrSize.
export function r_type_size(kind: Kind, ptr_size: integer) -> integer {
    let cs = common_size(ptr_size)
    when kind is {
        STRUCT => {
            return cs + 4 * ptr_size
        }
        POINTER => {
            return cs + ptr_size
        }
        FUNC => {
            return cs + ptr_size
        }
        SLICE => {
            return cs + ptr_size
        }
        ARRAY => {
            return cs + 3 * ptr_size
        }
        CHAN => {
            return cs + 2 * ptr_size
        }
        MAP => {
            let mutable sz = cs + 10 * ptr_size + 4
            if ptr_size == 8 {
                sz += 4
            }
            return sz
        }
        INTERFACE => {
            return cs + 4 * ptr_size
        }
        _ => {
            return cs
        }
    }
}
