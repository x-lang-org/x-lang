// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/dwarf/type_test.go
module dwarf_test

import debug.dwarf as .
import debug.elf
import debug.macho
import debug.pe
import fmt
import strconv
import testing

let typedef_tests = {
    "t_ptr_volatile_int": "*volatile int",
    "t_ptr_const_char": "*const char",
    "t_long": "long int",
    "t_ushort": "short unsigned int",
    "t_func_int_of_float_double": "func(float, double) int",
    "t_ptr_func_int_of_float_double": "*func(float, double) int",
    "t_ptr_func_int_of_float_complex": "*func(complex float) int",
    "t_ptr_func_int_of_double_complex": "*func(complex double) int",
    "t_ptr_func_int_of_long_double_complex": "*func(complex long double) int",
    "t_func_ptr_int_of_char_schar_uchar": "func(char, signed char, unsigned char) *int",
    "t_func_void_of_char": "func(char) void",
    "t_func_void_of_void": "func() void",
    "t_func_void_of_ptr_char_dots": "func(*char, ...) void",
    "t_my_struct": "struct my_struct {vi volatile int@0; x char@4 : 1@7; y int@4 : 4@27; z [0]int@8; array [40]long long int@8; zz [0]int@328}",
    "t_my_struct1": "struct my_struct1 {zz [1]int@0}",
    "t_my_union": "union my_union {vi volatile int@0; x char@0 : 1@7; y int@0 : 4@28; array [40]long long int@0}",
    "t_my_enum": "enum my_enum {e1=1; e2=2; e3=-5; e4=1000000000000000}",
    "t_my_list": "struct list {val short int@0; next *t_my_list@8}",
    "t_my_tree": "struct tree {left *struct tree@0; right *struct tree@8; val long long unsigned int@16}",
}

// As Apple converts gcc to a clang-based front end
// they keep breaking the DWARF output. This map lists the
// conversion from real answer to Apple answer.
let macho_bug = { "func(*char, ...) void": "func(*char) void", "enum my_enum {e1=1; e2=2; e3=-5; e4=1000000000000000}": "enum my_enum {e1=1; e2=2; e3=-5; e4=-1530494976}" }

function elf_data(mutable t: &testing::T, name: string) -> &Data {
    let (mutable f, mutable err) = elf::open(name)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable d: &dwarf::Data = nil
    (d, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    return d
}

function macho_data(mutable t: &testing::T, name: string) -> &Data {
    let (mutable f, mutable err) = macho::open(name)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable d: &dwarf::Data = nil
    (d, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    return d
}

function pe_data(mutable t: &testing::T, name: string) -> &Data {
    let (mutable f, mutable err) = pe::open(name)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable d: &dwarf::Data = nil
    (d, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    return d
}

export function test_typedefs_elf(t: &testing::T) {
    test_typedefs(t, elf_data(t, "testdata/typedef.elf"), "elf", typedef_tests)
}

export function test_typedefs_mach_o(t: &testing::T) {
    test_typedefs(t, macho_data(t, "testdata/typedef.macho"), "macho", typedef_tests)
}

export function test_typedefs_elf_dwarf4(t: &testing::T) {
    test_typedefs(t, elf_data(t, "testdata/typedef.elf4"), "elf", typedef_tests)
}

function test_typedefs(mutable t: &testing::T, mutable d: &Data, kind: string, testcases: {string: string}) {
    let mutable r = d.reader()
    let mutable seen = ({string: boolean})::new()
    loop {
        let (e, err) = r.next()
        if err != nil {
            t.common.fatal("r.Next:", err)
        }
        if e == nil {
            break
        }
        if e.tag == TAG_TYPEDEF {
            let (typ, err) = d.type(e.offset)
            if err != nil {
                t.common.fatal("d.Type:", err)
            }
            let t1 = assert_as<&TypedefType>(typ)
            let mutable typstr: string = ""
            {
                let (mutable ts, ok) = try_as<&StructType>(t1.type)
                if ok {
                    typstr = ts.defn()
                } else {
                    typstr = t1.type.string()
                }
            }
            {
                let (want, ok) = testcases[t1.common_type.name]
                if ok {
                    if seen[t1.common_type.name] {
                        t.common.errorf("multiple definitions for %s", t1.common_type.name)
                    }
                    seen[t1.common_type.name] = true
                    if typstr != want and (kind != "macho" or typstr != macho_bug[want]) {
                        t.common.errorf("%s:\n\thave %s\n\twant %s", t1.common_type.name, typstr, want)
                    }
                }
            }
        }
        if e.tag != TAG_COMPILE_UNIT {
            r.skip_children()
        }
    }
    for k in testcases.keys() {
        if not seen[k] {
            t.common.errorf("missing %s", k)
        }
    }
}

export function test_typedef_cycle(mutable t: &testing::T) {
    let mutable d = elf_data(t, "testdata/cycle.elf")
    let mutable r = d.reader()
    let mutable offsets = []
    loop {
        let (e, err) = r.next()
        if err != nil {
            t.common.fatal("r.Next:", err)
        }
        if e == nil {
            break
        }
        when e.tag is {
            TAG_BASE_TYPE | TAG_TYPEDEF | TAG_POINTER_TYPE | TAG_STRUCT_TYPE => {
                offsets = offsets.appending(e.offset)
            }
        }
    }
    for offset in offsets {
        let mutable d = elf_data(t, "testdata/cycle.elf")
        let (_, err) = d.type(offset)
        if err != nil {
            t.common.fatalf("d.Type(0x%x): %s", offset, err)
        }
    }
}

let unsupported_type_tests = ["culprit::(unsupported type ReferenceType):8", "pdm::(unsupported type PtrToMemberType):-1"]

export function test_unsupported_types(mutable t: &testing::T) {
    let mutable d = elf_data(t, "testdata/cppunsuptypes.elf")
    let mutable r = d.reader()
    let mutable seen = ({string: boolean})::new()
    loop {
        let (mutable e, err) = r.next()
        if err != nil {
            t.common.fatal("r.Next:", err)
        }
        if e == nil {
            break
        }
        if e.tag == TAG_VARIABLE {
            let (vname, _) = try_as<string>(e.val(ATTR_NAME))
            let t_attr = e.val(ATTR_TYPE)
            let (typ_off, ok) = try_as<Offset>(t_attr)
            if not ok {
                t.common.errorf("variable at offset %v has no type", e.offset)
                continue
            }
            let (typ, err) = d.type(typ_off)
            if err != nil {
                t.common.errorf("err in type decode: %v\n", err)
                continue
            }
            let (mutable unsup, isok) = try_as<&UnsupportedType>(typ)
            if not isok {
                continue
            }
            let tag = vname + ":" + unsup.common_type.name + ":" + unsup.string() + ":" + strconv::format_int(unsup.common_type.size(), 10)
            seen[tag] = true
        }
    }
    let mutable dumpseen = false
    for v in unsupported_type_tests {
        if not seen[v] {
            t.common.errorf("missing %s", v)
            dumpseen = true
        }
    }
    if dumpseen {
        for k in seen.keys() {
            fmt::printf("seen: %s\n", k)
        }
    }
}

let expected_bit_offsets1 = { "x": "S:1 DBO:32", "y": "S:4 DBO:33" }

let expected_bit_offsets2 = { "x": "S:1 BO:7", "y": "S:4 BO:27" }

export function test_bit_offsets_elf(t: &testing::T) {
    let f = "testdata/typedef.elf"
    test_bit_offsets(t, elf_data(t, f), f, expected_bit_offsets2)
}

export function test_bit_offsets_mach_o(t: &testing::T) {
    let f = "testdata/typedef.macho"
    test_bit_offsets(t, macho_data(t, f), f, expected_bit_offsets2)
}

export function test_bit_offsets_mach_o4(t: &testing::T) {
    let f = "testdata/typedef.macho4"
    test_bit_offsets(t, macho_data(t, f), f, expected_bit_offsets1)
}

export function test_bit_offsets_elf_dwarf4(t: &testing::T) {
    let f = "testdata/typedef.elf4"
    test_bit_offsets(t, elf_data(t, f), f, expected_bit_offsets1)
}

export function test_bit_offsets_elf_dwarf5(t: &testing::T) {
    let f = "testdata/typedef.elf5"
    test_bit_offsets(t, elf_data(t, f), f, expected_bit_offsets1)
}

function test_bit_offsets(mutable t: &testing::T, mutable d: &Data, tag: string, expected_bit_offsets: {string: string}) {
    let mutable r = d.reader()
    loop {
        let (e, err) = r.next()
        if err != nil {
            t.common.fatal("r.Next:", err)
        }
        if e == nil {
            break
        }
        if e.tag == TAG_STRUCT_TYPE {
            let (typ, err) = d.type(e.offset)
            if err != nil {
                t.common.fatal("d.Type:", err)
            }
            let t1 = assert_as<&StructType>(typ)
            let bit_info_dump = function(f: &StructField) -> string {
                let mutable res = fmt::sprintf("S:%d", f.bit_size)
                if f.bit_offset != 0 {
                    res += fmt::sprintf(" BO:%d", f.bit_offset)
                }
                if f.data_bit_offset != 0 {
                    res += fmt::sprintf(" DBO:%d", f.data_bit_offset)
                }
                return res
            }
            for field in t1.field {
                if field.bit_size == 0 {
                    continue
                }
                let got = bit_info_dump(field)
                let want = expected_bit_offsets[field.name]
                if got != want {
                    t.common.errorf("%s: field %s in %s: got info %q want %q", tag, field.name, t1.struct_name, got, want)
                }
            }
        }
        if e.tag != TAG_COMPILE_UNIT {
            r.skip_children()
        }
    }
}

let bitfield_tests = { "t_another_struct": "struct another_struct {quix short unsigned int@0; xyz [0]int@4; x unsigned int@4 : 1@31; array [40]long long int@8}" }

// test_bit_field_zero_array_issue50685 checks to make sure that the DWARF
// type reading code doesn't get confused by the presence of a
// specifically-sized bitfield member immediately following a field
// whose type is a zero-length array. Prior to the fix for issue
// 50685, we would get this type for the case in testdata/bitfields.c:
// another_struct {quix short unsigned int@0; xyz [-1]int@4; x unsigned int@4 : 1@31; array [40]long long int@8}
// Note the "-1" for the xyz field, which should be zero.
export function test_bit_field_zero_array_issue50685(t: &testing::T) {
    let f = "testdata/bitfields.elf4"
    test_typedefs(t, elf_data(t, f), "elf", bitfield_tests)
}
