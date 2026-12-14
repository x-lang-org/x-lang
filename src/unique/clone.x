// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unique/clone.go
module unique

import internal.abi
import internal.stringslite
import unsafe

// clone makes a copy of value, and may update string values found in value
// with a cloned version of those strings. The purpose of explicitly cloning
// strings is to avoid accidentally giving a large string a long lifetime.
// Note that this will clone strings in structs and arrays found in value,
// and will clone value if it itself is a string. It will not, however, clone
// strings if value is of interface or slice type (that is, found via an
// indirection).
function clone<T: Comparable>(mutable value: T, seq: &CloneSeq) -> T {
    for offset in seq.string_offsets {
        let mutable ps = (((&value) as unsafe::Pointer as uintptr) + offset) as unsafe::Pointer as &string
        *ps = stringslite::clone(*ps)
    }
    return abi::escape_to_result_non_string(value)
}

// single_string_clone describes how to clone a single string.
let single_string_clone = CloneSeq { string_offsets: [0] }

// CloneSeq describes how to clone a value of a particular type.
struct CloneSeq {
    string_offsets: [uintptr],
}

// make_clone_seq creates a cloneSeq for a type.
function make_clone_seq(mutable typ: &abi::Type) -> CloneSeq {
    if typ == nil {
        return CloneSeq {}
    }
    if typ.kind() == abi::STRING {
        return single_string_clone
    }
    let mutable seq = CloneSeq {}
    when typ.kind() is {
        abi::STRUCT => {
            build_struct_clone_seq(typ, &seq, 0)
        }
        abi::ARRAY => {
            build_array_clone_seq(typ, &seq, 0)
        }
    }
    return seq
}

// build_struct_clone_seq populates a cloneSeq for an abi.Type that has Kind abi.Struct.
function build_struct_clone_seq(mutable typ: &abi::Type, mutable seq: &CloneSeq, base_offset: uintptr) {
    let mutable styp = typ.struct_type()
    for i in 0..<styp.fields.length() {
        let mutable f = &styp.fields[i]
        when f.typ.kind() is {
            abi::STRING => {
                seq.string_offsets = seq.string_offsets.appending(base_offset + f.offset)
            }
            abi::STRUCT => {
                build_struct_clone_seq(f.typ, seq, base_offset + f.offset)
            }
            abi::ARRAY => {
                build_array_clone_seq(f.typ, seq, base_offset + f.offset)
            }
        }
    }
}

// build_array_clone_seq populates a cloneSeq for an abi.Type that has Kind abi.Array.
function build_array_clone_seq(mutable typ: &abi::Type, mutable seq: &CloneSeq, base_offset: uintptr) {
    let atyp = typ.array_type()
    let mutable etyp = atyp.elem
    let mutable offset = base_offset
    for _ in 0..<atyp.len {
        when etyp.kind() is {
            abi::STRING => {
                seq.string_offsets = seq.string_offsets.appending(offset)
            }
            abi::STRUCT => {
                build_struct_clone_seq(etyp, seq, offset)
            }
            abi::ARRAY => {
                build_array_clone_seq(etyp, seq, offset)
            }
        }
        offset += etyp.size()
        let align = etyp.field_align() as uintptr
        offset = (offset + align - 1) & ~(align - 1)
    }
}
