// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Constants

// Translated from go1.27.5 src/debug/dwarf/const.go
module dwarf

// An Attr identifies the attribute type in a DWARF `Entry.field`.
export type Attr = uint32

export const ATTR_SIBLING: Attr = 0x01

export const ATTR_LOCATION: Attr = 0x02

export const ATTR_NAME: Attr = 0x03

export const ATTR_ORDERING: Attr = 0x09

export const ATTR_BYTE_SIZE: Attr = 0x0B

export const ATTR_BIT_OFFSET: Attr = 0x0C

export const ATTR_BIT_SIZE: Attr = 0x0D

export const ATTR_STMT_LIST: Attr = 0x10

export const ATTR_LOWPC: Attr = 0x11

export const ATTR_HIGHPC: Attr = 0x12

export const ATTR_LANGUAGE: Attr = 0x13

export const ATTR_DISCR: Attr = 0x15

export const ATTR_DISCR_VALUE: Attr = 0x16

export const ATTR_VISIBILITY: Attr = 0x17

export const ATTR_IMPORT: Attr = 0x18

export const ATTR_STRING_LENGTH: Attr = 0x19

export const ATTR_COMMON_REF: Attr = 0x1A

export const ATTR_COMP_DIR: Attr = 0x1B

export const ATTR_CONST_VALUE: Attr = 0x1C

export const ATTR_CONTAINING_TYPE: Attr = 0x1D

export const ATTR_DEFAULT_VALUE: Attr = 0x1E

export const ATTR_INLINE: Attr = 0x20

export const ATTR_IS_OPTIONAL: Attr = 0x21

export const ATTR_LOWER_BOUND: Attr = 0x22

export const ATTR_PRODUCER: Attr = 0x25

export const ATTR_PROTOTYPED: Attr = 0x27

export const ATTR_RETURN_ADDR: Attr = 0x2A

export const ATTR_START_SCOPE: Attr = 0x2C

export const ATTR_STRIDE_SIZE: Attr = 0x2E

export const ATTR_UPPER_BOUND: Attr = 0x2F

export const ATTR_ABSTRACT_ORIGIN: Attr = 0x31

export const ATTR_ACCESSIBILITY: Attr = 0x32

export const ATTR_ADDR_CLASS: Attr = 0x33

export const ATTR_ARTIFICIAL: Attr = 0x34

export const ATTR_BASE_TYPES: Attr = 0x35

export const ATTR_CALLING: Attr = 0x36

export const ATTR_COUNT: Attr = 0x37

export const ATTR_DATA_MEMBER_LOC: Attr = 0x38

export const ATTR_DECL_COLUMN: Attr = 0x39

export const ATTR_DECL_FILE: Attr = 0x3A

export const ATTR_DECL_LINE: Attr = 0x3B

export const ATTR_DECLARATION: Attr = 0x3C

export const ATTR_DISCR_LIST: Attr = 0x3D

export const ATTR_ENCODING: Attr = 0x3E

export const ATTR_EXTERNAL: Attr = 0x3F

export const ATTR_FRAME_BASE: Attr = 0x40

export const ATTR_FRIEND: Attr = 0x41

export const ATTR_IDENTIFIER_CASE: Attr = 0x42

export const ATTR_MACRO_INFO: Attr = 0x43

export const ATTR_NAMELIST_ITEM: Attr = 0x44

export const ATTR_PRIORITY: Attr = 0x45

export const ATTR_SEGMENT: Attr = 0x46

export const ATTR_SPECIFICATION: Attr = 0x47

export const ATTR_STATIC_LINK: Attr = 0x48

export const ATTR_TYPE: Attr = 0x49

export const ATTR_USE_LOCATION: Attr = 0x4A

export const ATTR_VAR_PARAM: Attr = 0x4B

export const ATTR_VIRTUALITY: Attr = 0x4C

export const ATTR_VTABLE_ELEM_LOC: Attr = 0x4D

// The following are new in DWARF 3.
export const ATTR_ALLOCATED: Attr = 0x4E

export const ATTR_ASSOCIATED: Attr = 0x4F

export const ATTR_DATA_LOCATION: Attr = 0x50

export const ATTR_STRIDE: Attr = 0x51

export const ATTR_ENTRYPC: Attr = 0x52

export const ATTR_USE_UTF8: Attr = 0x53

export const ATTR_EXTENSION: Attr = 0x54

export const ATTR_RANGES: Attr = 0x55

export const ATTR_TRAMPOLINE: Attr = 0x56

export const ATTR_CALL_COLUMN: Attr = 0x57

export const ATTR_CALL_FILE: Attr = 0x58

export const ATTR_CALL_LINE: Attr = 0x59

export const ATTR_DESCRIPTION: Attr = 0x5A

export const ATTR_BINARY_SCALE: Attr = 0x5B

export const ATTR_DECIMAL_SCALE: Attr = 0x5C

export const ATTR_SMALL: Attr = 0x5D

export const ATTR_DECIMAL_SIGN: Attr = 0x5E

export const ATTR_DIGIT_COUNT: Attr = 0x5F

export const ATTR_PICTURE_STRING: Attr = 0x60

export const ATTR_MUTABLE: Attr = 0x61

export const ATTR_THREADS_SCALED: Attr = 0x62

export const ATTR_EXPLICIT: Attr = 0x63

export const ATTR_OBJECT_POINTER: Attr = 0x64

export const ATTR_ENDIANITY: Attr = 0x65

export const ATTR_ELEMENTAL: Attr = 0x66

export const ATTR_PURE: Attr = 0x67

export const ATTR_RECURSIVE: Attr = 0x68

// The following are new in DWARF 4.
export const ATTR_SIGNATURE: Attr = 0x69

export const ATTR_MAIN_SUBPROGRAM: Attr = 0x6A

export const ATTR_DATA_BIT_OFFSET: Attr = 0x6B

export const ATTR_CONST_EXPR: Attr = 0x6C

export const ATTR_ENUM_CLASS: Attr = 0x6D

export const ATTR_LINKAGE_NAME: Attr = 0x6E

// The following are new in DWARF 5.
export const ATTR_STRING_LENGTH_BIT_SIZE: Attr = 0x6F

export const ATTR_STRING_LENGTH_BYTE_SIZE: Attr = 0x70

export const ATTR_RANK: Attr = 0x71

export const ATTR_STR_OFFSETS_BASE: Attr = 0x72

export const ATTR_ADDR_BASE: Attr = 0x73

export const ATTR_RNGLISTS_BASE: Attr = 0x74

export const ATTR_DWO_NAME: Attr = 0x76

export const ATTR_REFERENCE: Attr = 0x77

export const ATTR_RVALUE_REFERENCE: Attr = 0x78

export const ATTR_MACROS: Attr = 0x79

export const ATTR_CALL_ALL_CALLS: Attr = 0x7A

export const ATTR_CALL_ALL_SOURCE_CALLS: Attr = 0x7B

export const ATTR_CALL_ALL_TAIL_CALLS: Attr = 0x7C

export const ATTR_CALL_RETURN_PC: Attr = 0x7D

export const ATTR_CALL_VALUE: Attr = 0x7E

export const ATTR_CALL_ORIGIN: Attr = 0x7F

export const ATTR_CALL_PARAMETER: Attr = 0x80

export const ATTR_CALL_PC: Attr = 0x81

export const ATTR_CALL_TAIL_CALL: Attr = 0x82

export const ATTR_CALL_TARGET: Attr = 0x83

export const ATTR_CALL_TARGET_CLOBBERED: Attr = 0x84

export const ATTR_CALL_DATA_LOCATION: Attr = 0x85

export const ATTR_CALL_DATA_VALUE: Attr = 0x86

export const ATTR_NORETURN: Attr = 0x87

export const ATTR_ALIGNMENT: Attr = 0x88

export const ATTR_EXPORT_SYMBOLS: Attr = 0x89

export const ATTR_DELETED: Attr = 0x8A

export const ATTR_DEFAULTED: Attr = 0x8B

export const ATTR_LOCLISTS_BASE: Attr = 0x8C

export function (a: Attr).go_string() -> string {
    {
        let (str, ok) = attr_map[a]
        if ok {
            return "dwarf.Attr" + str
        }
    }
    return "dwarf." + a.string()
}

// A format is a DWARF data encoding format.
type Format = uint32

// value formats
const FORM_ADDR: Format = 0x01

const FORM_DWARF_BLOCK2: Format = 0x03

const FORM_DWARF_BLOCK4: Format = 0x04

const FORM_DATA2: Format = 0x05

const FORM_DATA4: Format = 0x06

const FORM_DATA8: Format = 0x07

const FORM_STRING: Format = 0x08

const FORM_DWARF_BLOCK: Format = 0x09

const FORM_DWARF_BLOCK1: Format = 0x0A

const FORM_DATA1: Format = 0x0B

const FORM_FLAG: Format = 0x0C

const FORM_SDATA: Format = 0x0D

const FORM_STRP: Format = 0x0E

const FORM_UDATA: Format = 0x0F

const FORM_REF_ADDR: Format = 0x10

const FORM_REF1: Format = 0x11

const FORM_REF2: Format = 0x12

const FORM_REF4: Format = 0x13

const FORM_REF8: Format = 0x14

const FORM_REF_UDATA: Format = 0x15

const FORM_INDIRECT: Format = 0x16

// The following are new in DWARF 4.
const FORM_SEC_OFFSET: Format = 0x17

const FORM_EXPRLOC: Format = 0x18

const FORM_FLAG_PRESENT: Format = 0x19

const FORM_REF_SIG8: Format = 0x20

// The following are new in DWARF 5.
const FORM_STRX: Format = 0x1A

const FORM_ADDRX: Format = 0x1B

const FORM_REF_SUP4: Format = 0x1C

const FORM_STRP_SUP: Format = 0x1D

const FORM_DATA16: Format = 0x1E

const FORM_LINE_STRP: Format = 0x1F

const FORM_IMPLICIT_CONST: Format = 0x21

const FORM_LOCLISTX: Format = 0x22

const FORM_RNGLISTX: Format = 0x23

const FORM_REF_SUP8: Format = 0x24

const FORM_STRX1: Format = 0x25

const FORM_STRX2: Format = 0x26

const FORM_STRX3: Format = 0x27

const FORM_STRX4: Format = 0x28

const FORM_ADDRX1: Format = 0x29

const FORM_ADDRX2: Format = 0x2A

const FORM_ADDRX3: Format = 0x2B

const FORM_ADDRX4: Format = 0x2C

// Extensions for multi-file compression (.dwz)
// http://www.dwarfstd.org/ShowIssue.php?issue=120604.1
const FORM_GNU_REF_ALT: Format = 0x1f20

const FORM_GNU_STRP_ALT: Format = 0x1f21

// A Tag is the classification (the type) of an `Entry`.
export type Tag = uint32

export const TAG_ARRAY_TYPE: Tag = 0x01

export const TAG_CLASS_TYPE: Tag = 0x02

export const TAG_ENTRY_POINT: Tag = 0x03

export const TAG_ENUMERATION_TYPE: Tag = 0x04

export const TAG_FORMAL_PARAMETER: Tag = 0x05

export const TAG_IMPORTED_DECLARATION: Tag = 0x08

export const TAG_LABEL: Tag = 0x0A

export const TAG_LEX_DWARF_BLOCK: Tag = 0x0B

export const TAG_MEMBER: Tag = 0x0D

export const TAG_POINTER_TYPE: Tag = 0x0F

export const TAG_REFERENCE_TYPE: Tag = 0x10

export const TAG_COMPILE_UNIT: Tag = 0x11

export const TAG_STRING_TYPE: Tag = 0x12

export const TAG_STRUCT_TYPE: Tag = 0x13

export const TAG_SUBROUTINE_TYPE: Tag = 0x15

export const TAG_TYPEDEF: Tag = 0x16

export const TAG_UNION_TYPE: Tag = 0x17

export const TAG_UNSPECIFIED_PARAMETERS: Tag = 0x18

export const TAG_VARIANT: Tag = 0x19

export const TAG_COMMON_DWARF_BLOCK: Tag = 0x1A

export const TAG_COMMON_INCLUSION: Tag = 0x1B

export const TAG_INHERITANCE: Tag = 0x1C

export const TAG_INLINED_SUBROUTINE: Tag = 0x1D

export const TAG_MODULE: Tag = 0x1E

export const TAG_PTR_TO_MEMBER_TYPE: Tag = 0x1F

export const TAG_SET_TYPE: Tag = 0x20

export const TAG_SUBRANGE_TYPE: Tag = 0x21

export const TAG_WITH_STMT: Tag = 0x22

export const TAG_ACCESS_DECLARATION: Tag = 0x23

export const TAG_BASE_TYPE: Tag = 0x24

export const TAG_CATCH_DWARF_BLOCK: Tag = 0x25

export const TAG_CONST_TYPE: Tag = 0x26

export const TAG_CONSTANT: Tag = 0x27

export const TAG_ENUMERATOR: Tag = 0x28

export const TAG_FILE_TYPE: Tag = 0x29

export const TAG_FRIEND: Tag = 0x2A

export const TAG_NAMELIST: Tag = 0x2B

export const TAG_NAMELIST_ITEM: Tag = 0x2C

export const TAG_PACKED_TYPE: Tag = 0x2D

export const TAG_SUBPROGRAM: Tag = 0x2E

export const TAG_TEMPLATE_TYPE_PARAMETER: Tag = 0x2F

export const TAG_TEMPLATE_VALUE_PARAMETER: Tag = 0x30

export const TAG_THROWN_TYPE: Tag = 0x31

export const TAG_TRY_DWARF_BLOCK: Tag = 0x32

export const TAG_VARIANT_PART: Tag = 0x33

export const TAG_VARIABLE: Tag = 0x34

export const TAG_VOLATILE_TYPE: Tag = 0x35

// The following are new in DWARF 3.
export const TAG_DWARF_PROCEDURE: Tag = 0x36

export const TAG_RESTRICT_TYPE: Tag = 0x37

export const TAG_INTERFACE_TYPE: Tag = 0x38

export const TAG_NAMESPACE: Tag = 0x39

export const TAG_IMPORTED_MODULE: Tag = 0x3A

export const TAG_UNSPECIFIED_TYPE: Tag = 0x3B

export const TAG_PARTIAL_UNIT: Tag = 0x3C

export const TAG_IMPORTED_UNIT: Tag = 0x3D

export const TAG_MUTABLE_TYPE: Tag = 0x3E

export const TAG_CONDITION: Tag = 0x3F

export const TAG_SHARED_TYPE: Tag = 0x40

// The following are new in DWARF 4.
export const TAG_TYPE_UNIT: Tag = 0x41

export const TAG_RVALUE_REFERENCE_TYPE: Tag = 0x42

export const TAG_TEMPLATE_ALIAS: Tag = 0x43

// The following are new in DWARF 5.
export const TAG_COARRAY_TYPE: Tag = 0x44

export const TAG_GENERIC_SUBRANGE: Tag = 0x45

export const TAG_DYNAMIC_TYPE: Tag = 0x46

export const TAG_ATOMIC_TYPE: Tag = 0x47

export const TAG_CALL_SITE: Tag = 0x48

export const TAG_CALL_SITE_PARAMETER: Tag = 0x49

export const TAG_SKELETON_UNIT: Tag = 0x4A

export const TAG_IMMUTABLE_TYPE: Tag = 0x4B

export function (t: Tag).go_string() -> string {
    if t <= TAG_TEMPLATE_ALIAS {
        return "dwarf.Tag" + t.string()
    }
    return "dwarf." + t.string()
}

const OP_ADDR = 0x03

const OP_DEREF = 0x06

const OP_CONST1U = 0x08

const OP_CONST1S = 0x09

const OP_CONST2U = 0x0A

const OP_CONST2S = 0x0B

const OP_CONST4U = 0x0C

const OP_CONST4S = 0x0D

const OP_CONST8U = 0x0E

const OP_CONST8S = 0x0F

const OP_CONSTU = 0x10

const OP_CONSTS = 0x11

const OP_DUP = 0x12

const OP_DROP = 0x13

const OP_OVER = 0x14

const OP_PICK = 0x15

const OP_SWAP = 0x16

const OP_ROT = 0x17

const OP_XDEREF = 0x18

const OP_ABS = 0x19

const OP_AND = 0x1A

const OP_DIV = 0x1B

const OP_MINUS = 0x1C

const OP_MOD = 0x1D

const OP_MUL = 0x1E

const OP_NEG = 0x1F

const OP_NOT = 0x20

const OP_OR = 0x21

const OP_PLUS = 0x22

const OP_PLUS_UCONST = 0x23

const OP_SHL = 0x24

const OP_SHR = 0x25

const OP_SHRA = 0x26

const OP_XOR = 0x27

const OP_SKIP = 0x2F

const OP_BRA = 0x28

const OP_EQ = 0x29

const OP_GE = 0x2A

const OP_GT = 0x2B

const OP_LE = 0x2C

const OP_LT = 0x2D

const OP_NE = 0x2E

const OP_LIT0 = 0x30

// OpLitN = OpLit0 + N for N = 0..31
const OP_REG0 = 0x50

// OpRegN = OpReg0 + N for N = 0..31
const OP_BREG0 = 0x70

// OpBregN = OpBreg0 + N for N = 0..31
const OP_REGX = 0x90

const OP_FBREG = 0x91

const OP_BREGX = 0x92

const OP_PIECE = 0x93

const OP_DEREF_SIZE = 0x94

const OP_XDEREF_SIZE = 0x95

const OP_NOP = 0x96

// The following are new in DWARF 3.
const OP_PUSH_OBJ_ADDR = 0x97

const OP_CALL2 = 0x98

const OP_CALL4 = 0x99

const OP_CALL_REF = 0x9A

const OP_FORM_TLS_ADDRESS = 0x9B

const OP_CALL_FRAME_CFA = 0x9C

const OP_BIT_PIECE = 0x9D

// The following are new in DWARF 4.
const OP_IMPLICIT_VALUE = 0x9E

const OP_STACK_VALUE = 0x9F

// The following a new in DWARF 5.
const OP_IMPLICIT_POINTER = 0xA0

const OP_ADDRX = 0xA1

const OP_CONSTX = 0xA2

const OP_ENTRY_VALUE = 0xA3

const OP_CONST_TYPE = 0xA4

const OP_REGVAL_TYPE = 0xA5

const OP_DEREF_TYPE = 0xA6

const OP_XDEREF_TYPE = 0xA7

const OP_CONVERT = 0xA8

const OP_REINTERPRET = 0xA9

const ENC_ADDRESS = 0x01

const ENC_BOOLEAN = 0x02

const ENC_COMPLEX_FLOAT = 0x03

const ENC_FLOAT = 0x04

const ENC_SIGNED = 0x05

const ENC_SIGNED_CHAR = 0x06

const ENC_UNSIGNED = 0x07

const ENC_UNSIGNED_CHAR = 0x08

// The following are new in DWARF 3.
const ENC_IMAGINARY_FLOAT = 0x09

const ENC_PACKED_DECIMAL = 0x0A

const ENC_NUMERIC_STRING = 0x0B

const ENC_EDITED = 0x0C

const ENC_SIGNED_FIXED = 0x0D

const ENC_UNSIGNED_FIXED = 0x0E

const ENC_DECIMAL_FLOAT = 0x0F

// The following are new in DWARF 4.
const ENC_UTF = 0x10

// The following are new in DWARF 5.
const ENC_UCS = 0x11

const ENC_ASCII = 0x12

const LNS_COPY = 1

const LNS_ADVANCE_PC = 2

const LNS_ADVANCE_LINE = 3

const LNS_SET_FILE = 4

const LNS_SET_COLUMN = 5

const LNS_NEGATE_STMT = 6

const LNS_SET_BASIC_BLOCK = 7

const LNS_CONST_ADD_PC = 8

const LNS_FIXED_ADVANCE_PC = 9

// DWARF 3
const LNS_SET_PROLOGUE_END = 10

const LNS_SET_EPILOGUE_BEGIN = 11

const LNS_SET_ISA = 12

const LNE_END_SEQUENCE = 1

const LNE_SET_ADDRESS = 2

const LNE_DEFINE_FILE = 3

// DWARF 4
const LNE_SET_DISCRIMINATOR = 4

const LNCT_PATH = 0x01

const LNCT_DIRECTORY_INDEX = 0x02

const LNCT_TIMESTAMP = 0x03

const LNCT_SIZE = 0x04

const LNCT_MD5 = 0x05

const LLE_END_OF_LIST = 0x00

const LLE_BASE_ADDRESSX = 0x01

const LLE_STARTX_ENDX = 0x02

const LLE_STARTX_LENGTH = 0x03

const LLE_OFFSET_PAIR = 0x04

const LLE_DEFAULT_LOCATION = 0x05

const LLE_BASE_ADDRESS = 0x06

const LLE_START_END = 0x07

const LLE_START_LENGTH = 0x08

const UT_COMPILE = 0x01

const UT_TYPE = 0x02

const UT_PARTIAL = 0x03

const UT_SKELETON = 0x04

const UT_SPLIT_COMPILE = 0x05

const UT_SPLIT_TYPE = 0x06

const RLE_END_OF_LIST = 0x0

const RLE_BASE_ADDRESSX = 0x1

const RLE_STARTX_ENDX = 0x2

const RLE_STARTX_LENGTH = 0x3

const RLE_OFFSET_PAIR = 0x4

const RLE_BASE_ADDRESS = 0x5

const RLE_START_END = 0x6

const RLE_START_LENGTH = 0x7
