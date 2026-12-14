// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// DWARF type information structures.
// The format is heavily biased toward C, but for simplicity
// the String methods use a pseudo-Go syntax.

// Translated from go1.27.5 src/debug/dwarf/type.go
module dwarf

import strconv

// A Type conventionally represents a pointer to any of the
// specific Type structures (`CharType`, `StructType`, etc.).
export interface Type {
    function common() -> &CommonType
    function string() -> string
    function size() -> int64
}

// A CommonType holds fields common to multiple types.
// If a field is not known or not applicable for a given type,
// the zero value is used.
export struct CommonType {
    export byte_size: int64,
    export name: string,
}

export function (c: &CommonType).common() -> &CommonType {
    return c
}

export function (c: &CommonType).size() -> int64 {
    return c.byte_size
}

// A BasicType holds fields common to all basic types.
// See the documentation for `StructField` for more info on the interpretation of
// the BitSize/BitOffset/DataBitOffset fields.
export struct BasicType {
    export common_type: CommonType,
    export bit_size: int64,
    export bit_offset: int64,
    export data_bit_offset: int64,
}

export function (self_recv: &BasicType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &BasicType).size() -> int64 {
    return self_recv.common_type.size()
}

export function (b: &BasicType).basic() -> &BasicType {
    return b
}

export function (t: &BasicType).string() -> string {
    if t.common_type.name != "" {
        return t.common_type.name
    }
    return "?"
}

// A CharType represents a signed character type.
export struct CharType {
    export basic_type: BasicType,
}

export function (self_recv: &CharType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &CharType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &CharType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &CharType).string() -> string {
    return self_recv.basic_type.string()
}

// A UcharType represents an unsigned character type.
export struct UcharType {
    export basic_type: BasicType,
}

export function (self_recv: &UcharType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &UcharType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &UcharType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &UcharType).string() -> string {
    return self_recv.basic_type.string()
}

// An IntType represents a signed integer type.
export struct IntType {
    export basic_type: BasicType,
}

export function (self_recv: &IntType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &IntType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &IntType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &IntType).string() -> string {
    return self_recv.basic_type.string()
}

// A UintType represents an unsigned integer type.
export struct UintType {
    export basic_type: BasicType,
}

export function (self_recv: &UintType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &UintType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &UintType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &UintType).string() -> string {
    return self_recv.basic_type.string()
}

// A FloatType represents a floating point type.
export struct FloatType {
    export basic_type: BasicType,
}

export function (self_recv: &FloatType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &FloatType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &FloatType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &FloatType).string() -> string {
    return self_recv.basic_type.string()
}

// A ComplexType represents a complex floating point type.
export struct ComplexType {
    export basic_type: BasicType,
}

export function (self_recv: &ComplexType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &ComplexType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &ComplexType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &ComplexType).string() -> string {
    return self_recv.basic_type.string()
}

// A BoolType represents a boolean type.
export struct BoolType {
    export basic_type: BasicType,
}

export function (self_recv: &BoolType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &BoolType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &BoolType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &BoolType).string() -> string {
    return self_recv.basic_type.string()
}

// An AddrType represents a machine address type.
export struct AddrType {
    export basic_type: BasicType,
}

export function (self_recv: &AddrType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &AddrType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &AddrType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &AddrType).string() -> string {
    return self_recv.basic_type.string()
}

// An UnspecifiedType represents an implicit, unknown, ambiguous or nonexistent type.
export struct UnspecifiedType {
    export basic_type: BasicType,
}

export function (self_recv: &UnspecifiedType).basic() -> &BasicType {
    return self_recv.basic_type.basic()
}

export function (self_recv: &UnspecifiedType).common() -> &CommonType {
    return self_recv.basic_type.common_type.common()
}

export function (self_recv: &UnspecifiedType).size() -> int64 {
    return self_recv.basic_type.common_type.size()
}

export function (self_recv: &UnspecifiedType).string() -> string {
    return self_recv.basic_type.string()
}

// A QualType represents a type that has the C/C++ "const", "restrict", or "volatile" qualifier.
export struct QualType {
    export common_type: CommonType,
    export qual: string,
    export type: Type,
}

export function (self_recv: &QualType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (t: &QualType).string() -> string {
    return t.qual + " " + t.type.string()
}

export function (t: &QualType).size() -> int64 {
    return t.type.size()
}

// An ArrayType represents a fixed size array type.
export struct ArrayType {
    export common_type: CommonType,
    export type: Type,
    export stride_bit_size: int64,
    export count: int64,
}

export function (self_recv: &ArrayType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (t: &ArrayType).string() -> string {
    return "[" + strconv::format_int(t.count, 10) + "]" + t.type.string()
}

export function (t: &ArrayType).size() -> int64 {
    if t.count == -1 {
        return 0
    }
    return t.count * t.type.size()
}

// A VoidType represents the C void type.
export struct VoidType {
    export common_type: CommonType,
}

export function (self_recv: &VoidType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &VoidType).size() -> int64 {
    return self_recv.common_type.size()
}

export function (t: &VoidType).string() -> string {
    return "void"
}

// A PtrType represents a pointer type.
export struct PtrType {
    export common_type: CommonType,
    export type: Type,
}

export function (self_recv: &PtrType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &PtrType).size() -> int64 {
    return self_recv.common_type.size()
}

export function (t: &PtrType).string() -> string {
    return "*" + t.type.string()
}

// A StructType represents a struct, union, or C++ class type.
export struct StructType {
    export common_type: CommonType,
    export struct_name: string,
    export kind: string,
    export field: [&StructField],
    export incomplete: boolean,
}

export function (self_recv: &StructType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &StructType).size() -> int64 {
    return self_recv.common_type.size()
}

// A StructField represents a field in a struct, union, or C++ class type.
// # Bit Fields
// The BitSize, BitOffset, and DataBitOffset fields describe the bit
// size and offset of data members declared as bit fields in C/C++
// struct/union/class types.
// BitSize is the number of bits in the bit field.
// DataBitOffset, if non-zero, is the number of bits from the start of
// the enclosing entity (e.g. containing struct/class/union) to the
// start of the bit field. This corresponds to the DW_AT_data_bit_offset
// DWARF attribute that was introduced in DWARF 4.
// BitOffset, if non-zero, is the number of bits between the most
// significant bit of the storage unit holding the bit field to the
// most significant bit of the bit field. Here "storage unit" is the
// type name before the bit field (for a field "unsigned x:17", the
// storage unit is "unsigned"). BitOffset values can vary depending on
// the endianness of the system. BitOffset corresponds to the
// DW_AT_bit_offset DWARF attribute that was deprecated in DWARF 4 and
// removed in DWARF 5.
// At most one of DataBitOffset and BitOffset will be non-zero;
// DataBitOffset/BitOffset will only be non-zero if BitSize is
// non-zero. Whether a C compiler uses one or the other
// will depend on compiler vintage and command line options.
// Here is an example of C/C++ bit field use, along with what to
// expect in terms of DWARF bit offset info. Consider this code:
// struct S {
// int q;
// int j:5;
// int k:6;
// int m:5;
// int n:8;
// } s;
// For the code above, one would expect to see the following for
// DW_AT_bit_offset values (using GCC 8):
// Little   |     Big
// Endian   |    Endian
// |
// "j":     27     |     0
// "k":     21     |     5
// "m":     16     |     11
// "n":     8      |     16
// Note that in the above the offsets are purely with respect to the
// containing storage unit for j/k/m/n -- these values won't vary based
// on the size of prior data members in the containing struct.
// If the compiler emits DW_AT_data_bit_offset, the expected values
// would be:
// "j":     32
// "k":     37
// "m":     43
// "n":     48
// Here the value 32 for "j" reflects the fact that the bit field is
// preceded by other data members (recall that DW_AT_data_bit_offset
// values are relative to the start of the containing struct). Hence
// DW_AT_data_bit_offset values can be quite large for structs with
// many fields.
// DWARF also allow for the possibility of base types that have
// non-zero bit size and bit offset, so this information is also
// captured for base types, but it is worth noting that it is not
// possible to trigger this behavior using mainstream languages.
export struct StructField {
    export name: string,
    export type: Type,
    export byte_offset: int64,
    export byte_size: int64,
    export bit_offset: int64,
    export data_bit_offset: int64,
    export bit_size: int64,
}

export function (mutable t: &StructType).string() -> string {
    if t.struct_name != "" {
        return t.kind + " " + t.struct_name
    }
    return t.defn()
}

function (f: &StructField).bit_offset_inner() -> int64 {
    if f.bit_offset != 0 {
        return f.bit_offset
    }
    return f.data_bit_offset
}

export function (t: &StructType).defn() -> string {
    let mutable s = t.kind
    if t.struct_name != "" {
        s += " " + t.struct_name
    }
    if t.incomplete {
        s += " /*incomplete*/"
        return s
    }
    s += " {"
    for (i, f) in t.field {
        if i > 0 {
            s += "; "
        }
        s += f.name + " " + f.type.string()
        s += "@" + strconv::format_int(f.byte_offset, 10)
        if f.bit_size > 0 {
            s += " : " + strconv::format_int(f.bit_size, 10)
            s += "@" + strconv::format_int(f.bit_offset_inner(), 10)
        }
    }
    s += "}"
    return s
}

// An EnumType represents an enumerated type.
// The only indication of its native integer type is its ByteSize
// (inside `CommonType`).
export struct EnumType {
    export common_type: CommonType,
    export enum_name: string,
    export val: [&EnumValue],
}

export function (self_recv: &EnumType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &EnumType).size() -> int64 {
    return self_recv.common_type.size()
}

// An EnumValue represents a single enumeration value.
export struct EnumValue {
    export name: string,
    export val: int64,
}

export function (t: &EnumType).string() -> string {
    let mutable s = "enum"
    if t.enum_name != "" {
        s += " " + t.enum_name
    }
    s += " {"
    for (i, v) in t.val {
        if i > 0 {
            s += "; "
        }
        s += v.name + "=" + strconv::format_int(v.val, 10)
    }
    s += "}"
    return s
}

// A FuncType represents a function type.
export struct FuncType {
    export common_type: CommonType,
    export return_type: Type,
    export param_type: [Type],
}

export function (self_recv: &FuncType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &FuncType).size() -> int64 {
    return self_recv.common_type.size()
}

export function (t: &FuncType).string() -> string {
    let mutable s = "func("
    for (i, t) in t.param_type {
        if i > 0 {
            s += ", "
        }
        s += t.string()
    }
    s += ")"
    if t.return_type != nil {
        s += " " + t.return_type.string()
    }
    return s
}

// A DotDotDotType represents the variadic ... function parameter.
export struct DotDotDotType {
    export common_type: CommonType,
}

export function (self_recv: &DotDotDotType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &DotDotDotType).size() -> int64 {
    return self_recv.common_type.size()
}

export function (t: &DotDotDotType).string() -> string {
    return "..."
}

// A TypedefType represents a named type.
export struct TypedefType {
    export common_type: CommonType,
    export type: Type,
}

export function (self_recv: &TypedefType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (t: &TypedefType).string() -> string {
    return t.common_type.name
}

export function (t: &TypedefType).size() -> int64 {
    return t.type.size()
}

// An UnsupportedType is a placeholder returned in situations where we
// encounter a type that isn't supported.
export struct UnsupportedType {
    export common_type: CommonType,
    export tag: Tag,
}

export function (self_recv: &UnsupportedType).common() -> &CommonType {
    return self_recv.common_type.common()
}

export function (self_recv: &UnsupportedType).size() -> int64 {
    return self_recv.common_type.size()
}

export function (t: &UnsupportedType).string() -> string {
    if t.common_type.name != "" {
        return t.common_type.name
    }
    return t.common_type.name + "(unsupported type " + t.tag.string() + ")"
}

// TypeReader is used to read from either the info section or the
// types section.
interface TypeReader {
    function seek(_: Offset)
    function next() -> (&Entry, Error)
    private function clone() -> TypeReader
    private function offset() -> Offset
    function address_size() -> integer
}

// Data.type reads the type at off in the DWARF “info” section.
export function (mutable d: &Data).type(off: Offset) -> (Type, Error) {
    return d.read_type("info", d.reader(), off, d.type_cache, nil)
}

struct TypeFixer {
    typedefs: [&TypedefType],
    arraytypes: [&Type],
}

function (mutable tf: &TypeFixer).record_array_type(t: &Type) {
    if t == nil {
        return
    }
    let (_, ok) = try_as<&ArrayType>(*t)
    if ok {
        tf.arraytypes = tf.arraytypes.appending(t)
    }
}

function (tf: &TypeFixer).apply() {
    for t in tf.typedefs {
        t.common_type.common().byte_size = t.type.size()
    }
    for t in tf.arraytypes {
        zero_array(t)
    }
}

// Data.read_type reads a type from r at off of name. It adds types to the
// type cache, appends new typedef types to typedefs, and computes the
// sizes of types. Callers should pass nil for typedefs; this is used
// for internal recursion.
function (mutable d: &Data).read_type(name: string, r: TypeReader, off: Offset, mutable type_cache: {Offset: Type}, mutable fixups: &TypeFixer) -> (Type, Error) {
    {
        let (t, ok) = type_cache[off]
        if ok {
            return (t, nil)
        }
    }
    r.seek(off)
    let (mutable e, mutable err) = r.next()
    if err != nil {
        return (nil, err)
    }
    let address_size = r.address_size()
    if e == nil or e.offset != off {
        return (nil, DecodeError { name: name, offset: off, err: "no type at offset" })
    }
    if fixups == nil {
        let mutable fixer = TypeFixer {}
        defer function() {
            fixer.apply()
        }()
        fixups = &fixer
    }
    let mutable typ: Type = nil
    let mutable next_depth = 0
    let next = function() -> &Entry {
        if not e.children {
            return nil
        }
        loop {
            let (kid, err1) = r.next()
            if err1 != nil {
                err = err1
                return nil
            }
            if kid == nil {
                err = DecodeError { name: name, offset: r.offset(), err: "unexpected end of DWARF entries" }
                return nil
            }
            if kid.tag == 0 {
                if next_depth > 0 {
                    next_depth -= 1
                    continue
                }
                return nil
            }
            if kid.children {
                next_depth += 1
            }
            if next_depth > 0 {
                continue
            }
            return kid
        }
    }
    let type_of = function(mutable e: &Entry) -> Type {
        let tval = e.val(ATTR_TYPE)
        let mutable t: Type = nil
        when tval is {
            Offset as toff => {
                {
                    (t, err) = d.read_type(name, r.clone(), toff, type_cache, fixups)
                    if err != nil {
                        return nil
                    }
                }
            }
            uint64 as toff => {
                {
                    (t, err) = d.sig_to_type(toff)
                    if err != nil {
                        return nil
                    }
                }
            }
            _ => {
                return &VoidType {}
            }
        }
        return t
    }
    when e.tag is {
        TAG_ARRAY_TYPE => {
            let mutable t = &ArrayType {}
            typ = t
            type_cache[off] = t
            {
                t.type = type_of(e)
                if err != nil {
                    jump 'error
                }
            }
            (t.stride_bit_size, _) = try_as<int64>(e.val(ATTR_STRIDE_SIZE))
            let mutable dims: [int64] = nil
            {
                let mutable kid = next()
                while kid != nil {
                    when kid.tag is {
                        TAG_SUBRANGE_TYPE => {
                            let (mutable count, mutable ok) = try_as<int64>(kid.val(ATTR_COUNT))
                            if not ok {
                                (count, ok) = try_as<int64>(kid.val(ATTR_UPPER_BOUND))
                                if ok {
                                    count += 1
                                } else if dims.length() == 0 {
                                    count = -1
                                }
                            }
                            dims = dims.appending(count)
                        }
                        TAG_ENUMERATION_TYPE => {
                            err = DecodeError { name: name, offset: kid.offset, err: "cannot handle enumeration type as array bound" }
                            jump 'error
                        }
                    }
                    kid = next()
                }
            }
            if dims.length() == 0 {
                dims = [-1]
            }
            t.count = dims[0]
            {
                let mutable i = dims.length() - 1
                while i >= 1 {
                    t.type = &ArrayType { type: t.type, count: dims[i] }
                    i -= 1
                }
            }
        }
        TAG_BASE_TYPE => {
            let (mutable name, _) = try_as<string>(e.val(ATTR_NAME))
            let (enc, ok) = try_as<int64>(e.val(ATTR_ENCODING))
            if not ok {
                err = DecodeError { name: name, offset: e.offset, err: "missing encoding attribute for " + name }
                jump 'error
            }
            when enc is {
                ENC_ADDRESS => {
                    typ = &AddrType {}
                }
                ENC_BOOLEAN => {
                    typ = &BoolType {}
                }
                ENC_COMPLEX_FLOAT => {
                    typ = &ComplexType {}
                    if name == "complex" {
                        {
                            let (byte_size, _) = try_as<int64>(e.val(ATTR_BYTE_SIZE))
                            when byte_size is {
                                8 => {
                                    name = "complex float"
                                }
                                16 => {
                                    name = "complex double"
                                }
                            }
                        }
                    }
                }
                ENC_FLOAT => {
                    typ = &FloatType {}
                }
                ENC_SIGNED => {
                    typ = &IntType {}
                }
                ENC_UNSIGNED => {
                    typ = &UintType {}
                }
                ENC_SIGNED_CHAR => {
                    typ = &CharType {}
                }
                ENC_UNSIGNED_CHAR => {
                    typ = &UcharType {}
                }
                _ => {
                    err = DecodeError { name: name, offset: e.offset, err: "unrecognized encoding attribute value" }
                    jump 'error
                }
            }
            type_cache[off] = typ
            let mutable t = (assert_as<interface { function basic() -> &BasicType }>(typ)).basic()
            t.common_type.name = name
            (t.bit_size, _) = try_as<int64>(e.val(ATTR_BIT_SIZE))
            let mutable have_bit_offset = false
            let mutable have_data_bit_offset = false
            (t.bit_offset, have_bit_offset) = try_as<int64>(e.val(ATTR_BIT_OFFSET))
            (t.data_bit_offset, have_data_bit_offset) = try_as<int64>(e.val(ATTR_DATA_BIT_OFFSET))
            if have_bit_offset and have_data_bit_offset {
                err = DecodeError { name: name, offset: e.offset, err: "duplicate bit offset attributes" }
                jump 'error
            }
        }
        TAG_CLASS_TYPE | TAG_STRUCT_TYPE | TAG_UNION_TYPE => {
            let mutable t = &StructType {}
            typ = t
            type_cache[off] = t
            when e.tag is {
                TAG_CLASS_TYPE => {
                    t.kind = "class"
                }
                TAG_STRUCT_TYPE => {
                    t.kind = "struct"
                }
                TAG_UNION_TYPE => {
                    t.kind = "union"
                }
            }
            (t.struct_name, _) = try_as<string>(e.val(ATTR_NAME))
            t.incomplete = e.val(ATTR_DECLARATION) != nil
            t.field = ([&StructField])::with_capacity(8)
            let mutable last_field_type: &Type = nil
            let mutable last_field_bit_size: int64 = 0
            let mutable last_field_byte_offset: int64 = 0
            {
                let mutable kid = next()
                while kid != nil {
                    if kid.tag != TAG_MEMBER {
                        kid = next()
                        continue
                    }
                    let mutable f = &StructField {}
                    {
                        f.type = type_of(kid)
                        if err != nil {
                            jump 'error
                        }
                    }
                    when kid.val(ATTR_DATA_MEMBER_LOC) is {
                        [byte] as loc => {
                            let mutable b = make_buf(d, UnknownFormat {}, "location", 0, loc)
                            if b.uint8() != OP_PLUS_UCONST {
                                err = DecodeError { name: name, offset: kid.offset, err: "unexpected opcode" }
                                jump 'error
                            }
                            f.byte_offset = b.uint() as int64
                            if b.err != nil {
                                err = b.err
                                jump 'error
                            }
                        }
                        int64 as loc => {
                            f.byte_offset = loc
                        }
                    }
                    (f.name, _) = try_as<string>(kid.val(ATTR_NAME))
                    (f.byte_size, _) = try_as<int64>(kid.val(ATTR_BYTE_SIZE))
                    let mutable have_bit_offset = false
                    let mutable have_data_bit_offset = false
                    (f.bit_offset, have_bit_offset) = try_as<int64>(kid.val(ATTR_BIT_OFFSET))
                    (f.data_bit_offset, have_data_bit_offset) = try_as<int64>(kid.val(ATTR_DATA_BIT_OFFSET))
                    if have_bit_offset and have_data_bit_offset {
                        err = DecodeError { name: name, offset: e.offset, err: "duplicate bit offset attributes" }
                        jump 'error
                    }
                    (f.bit_size, _) = try_as<int64>(kid.val(ATTR_BIT_SIZE))
                    t.field = t.field.appending(f)
                    if last_field_bit_size == 0 and last_field_byte_offset == f.byte_offset and t.kind != "union" {
                        fixups.record_array_type(last_field_type)
                    }
                    last_field_type = &f.type
                    last_field_byte_offset = f.byte_offset
                    last_field_bit_size = f.bit_size
                    kid = next()
                }
            }
            if t.kind != "union" {
                let (b, ok) = try_as<int64>(e.val(ATTR_BYTE_SIZE))
                if ok and b == last_field_byte_offset {
                    fixups.record_array_type(last_field_type)
                }
            }
        }
        TAG_CONST_TYPE | TAG_VOLATILE_TYPE | TAG_RESTRICT_TYPE => {
            let mutable t = &QualType {}
            typ = t
            type_cache[off] = t
            {
                t.type = type_of(e)
                if err != nil {
                    jump 'error
                }
            }
            when e.tag is {
                TAG_CONST_TYPE => {
                    t.qual = "const"
                }
                TAG_RESTRICT_TYPE => {
                    t.qual = "restrict"
                }
                TAG_VOLATILE_TYPE => {
                    t.qual = "volatile"
                }
            }
        }
        TAG_ENUMERATION_TYPE => {
            let mutable t = &EnumType {}
            typ = t
            type_cache[off] = t
            (t.enum_name, _) = try_as<string>(e.val(ATTR_NAME))
            t.val = ([&EnumValue])::with_capacity(8)
            {
                let mutable kid = next()
                while kid != nil {
                    if kid.tag == TAG_ENUMERATOR {
                        let mutable f = &EnumValue {}
                        (f.name, _) = try_as<string>(kid.val(ATTR_NAME))
                        (f.val, _) = try_as<int64>(kid.val(ATTR_CONST_VALUE))
                        let n = t.val.length()
                        if n >= t.val.capacity() {
                            let val = ([&EnumValue])::with_length_and_capacity(n, n * 2)
                            val.copy_from(t.val)
                            t.val = val
                        }
                        t.val = t.val[0..<n + 1]
                        t.val[n] = f
                    }
                    kid = next()
                }
            }
        }
        TAG_POINTER_TYPE => {
            let mutable t = &PtrType {}
            typ = t
            type_cache[off] = t
            if e.val(ATTR_TYPE) == nil {
                t.type = &VoidType {}
                break
            }
            t.type = type_of(e)
        }
        TAG_SUBROUTINE_TYPE => {
            let mutable t = &FuncType {}
            typ = t
            type_cache[off] = t
            {
                t.return_type = type_of(e)
                if err != nil {
                    jump 'error
                }
            }
            t.param_type = ([Type])::with_capacity(8)
            {
                let mutable kid = next()
                while kid != nil {
                    let mutable tkid: Type = nil
                    when kid.tag is {
                        TAG_FORMAL_PARAMETER => {
                            {
                                tkid = type_of(kid)
                                if err != nil {
                                    jump 'error
                                }
                            }
                        }
                        TAG_UNSPECIFIED_PARAMETERS => {
                            tkid = &DotDotDotType {}
                        }
                        _ => {
                            kid = next()
                            continue
                        }
                    }
                    t.param_type = t.param_type.appending(tkid)
                    kid = next()
                }
            }
        }
        TAG_TYPEDEF => {
            let mutable t = &TypedefType {}
            typ = t
            type_cache[off] = t
            (t.common_type.name, _) = try_as<string>(e.val(ATTR_NAME))
            t.type = type_of(e)
        }
        TAG_UNSPECIFIED_TYPE => {
            let mutable t = &UnspecifiedType {}
            typ = t
            type_cache[off] = t
            (t.basic_type.common_type.name, _) = try_as<string>(e.val(ATTR_NAME))
        }
        _ => {
            let mutable t = &UnsupportedType {}
            typ = t
            type_cache[off] = t
            t.tag = e.tag
            (t.common_type.name, _) = try_as<string>(e.val(ATTR_NAME))
        }
    }
    if err != nil {
        jump 'error
    }
    {
        let (mutable b, ok) = try_as<int64>(e.val(ATTR_BYTE_SIZE))
        if not ok {
            b = -1
            when typ is {
                &TypedefType as t => {
                    fixups.typedefs = fixups.typedefs.appending(t)
                }
                &PtrType => {
                    b = address_size as int64
                }
            }
        }
        typ.common().byte_size = b
    }
    return (typ, nil)
    label 'error:
    type_cache.remove(off)
    return (nil, err)
}

function zero_array(mutable t: &Type) {
    let at = assert_as<&ArrayType>(*t)
    if at.type.size() == 0 {
        return
    }
    let mutable tt = *at
    tt.count = 0
    *t = &tt
}
