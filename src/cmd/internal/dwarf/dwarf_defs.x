// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/dwarf/dwarf_defs.go
module dwarf

export const DW_TAG_ARRAY_TYPE = 0x01

export const DW_TAG_CLASS_TYPE = 0x02

export const DW_TAG_ENTRY_POINT = 0x03

export const DW_TAG_ENUMERATION_TYPE = 0x04

export const DW_TAG_FORMAL_PARAMETER = 0x05

export const DW_TAG_IMPORTED_DECLARATION = 0x08

export const DW_TAG_LABEL = 0x0a

export const DW_TAG_LEXICAL_BLOCK = 0x0b

export const DW_TAG_MEMBER = 0x0d

export const DW_TAG_POINTER_TYPE = 0x0f

export const DW_TAG_REFERENCE_TYPE = 0x10

export const DW_TAG_COMPILE_UNIT = 0x11

export const DW_TAG_STRING_TYPE = 0x12

export const DW_TAG_STRUCTURE_TYPE = 0x13

export const DW_TAG_SUBROUTINE_TYPE = 0x15

export const DW_TAG_TYPEDEF = 0x16

export const DW_TAG_UNION_TYPE = 0x17

export const DW_TAG_UNSPECIFIED_PARAMETERS = 0x18

export const DW_TAG_VARIANT = 0x19

export const DW_TAG_COMMON_BLOCK = 0x1a

export const DW_TAG_COMMON_INCLUSION = 0x1b

export const DW_TAG_INHERITANCE = 0x1c

export const DW_TAG_INLINED_SUBROUTINE = 0x1d

export const DW_TAG_MODULE = 0x1e

export const DW_TAG_PTR_TO_MEMBER_TYPE = 0x1f

export const DW_TAG_SET_TYPE = 0x20

export const DW_TAG_SUBRANGE_TYPE = 0x21

export const DW_TAG_WITH_STMT = 0x22

export const DW_TAG_ACCESS_DECLARATION = 0x23

export const DW_TAG_BASE_TYPE = 0x24

export const DW_TAG_CATCH_BLOCK = 0x25

export const DW_TAG_CONST_TYPE = 0x26

export const DW_TAG_CONSTANT = 0x27

export const DW_TAG_ENUMERATOR = 0x28

export const DW_TAG_FILE_TYPE = 0x29

export const DW_TAG_FRIEND = 0x2a

export const DW_TAG_NAMELIST = 0x2b

export const DW_TAG_NAMELIST_ITEM = 0x2c

export const DW_TAG_PACKED_TYPE = 0x2d

export const DW_TAG_SUBPROGRAM = 0x2e

export const DW_TAG_TEMPLATE_TYPE_PARAMETER = 0x2f

export const DW_TAG_TEMPLATE_VALUE_PARAMETER = 0x30

export const DW_TAG_THROWN_TYPE = 0x31

export const DW_TAG_TRY_BLOCK = 0x32

export const DW_TAG_VARIANT_PART = 0x33

export const DW_TAG_VARIABLE = 0x34

export const DW_TAG_VOLATILE_TYPE = 0x35

// Dwarf3
export const DW_TAG_DWARF_PROCEDURE = 0x36

export const DW_TAG_RESTRICT_TYPE = 0x37

export const DW_TAG_INTERFACE_TYPE = 0x38

export const DW_TAG_NAMESPACE = 0x39

export const DW_TAG_IMPORTED_MODULE = 0x3a

export const DW_TAG_UNSPECIFIED_TYPE = 0x3b

export const DW_TAG_PARTIAL_UNIT = 0x3c

export const DW_TAG_IMPORTED_UNIT = 0x3d

export const DW_TAG_CONDITION = 0x3f

export const DW_TAG_SHARED_TYPE = 0x40

// Dwarf4
export const DW_TAG_TYPE_UNIT = 0x41

export const DW_TAG_RVALUE_REFERENCE_TYPE = 0x42

export const DW_TAG_TEMPLATE_ALIAS = 0x43

// User defined
export const DW_TAG_LO_USER = 0x4080

export const DW_TAG_HI_USER = 0xffff

export const DW_CHILDREN_NO = 0x00

export const DW_CHILDREN_YES = 0x01

export const DW_CLS_ADDRESS = 1

export const DW_CLS_BLOCK = 2

export const DW_CLS_CONSTANT = 3

export const DW_CLS_FLAG = 4

export const DW_CLS_PTR = 5

export const DW_CLS_REFERENCE = 6

export const DW_CLS_ADDRLOC = 7

export const DW_CLS_STRING = 8

// Go-specific internal hackery.
export const DW_CLS_GO_TYPEREF = 9

export const DW_AT_SIBLING = 0x01

export const DW_AT_LOCATION = 0x02

export const DW_AT_NAME = 0x03

export const DW_AT_ORDERING = 0x09

export const DW_AT_BYTE_SIZE = 0x0b

export const DW_AT_BIT_OFFSET = 0x0c

export const DW_AT_BIT_SIZE = 0x0d

export const DW_AT_STMT_LIST = 0x10

export const DW_AT_LOW_PC = 0x11

export const DW_AT_HIGH_PC = 0x12

export const DW_AT_LANGUAGE = 0x13

export const DW_AT_DISCR = 0x15

export const DW_AT_DISCR_VALUE = 0x16

export const DW_AT_VISIBILITY = 0x17

export const DW_AT_IMPORT = 0x18

export const DW_AT_STRING_LENGTH = 0x19

export const DW_AT_COMMON_REFERENCE = 0x1a

export const DW_AT_COMP_DIR = 0x1b

export const DW_AT_CONST_VALUE = 0x1c

export const DW_AT_CONTAINING_TYPE = 0x1d

export const DW_AT_DEFAULT_VALUE = 0x1e

export const DW_AT_INLINE = 0x20

export const DW_AT_IS_OPTIONAL = 0x21

export const DW_AT_LOWER_BOUND = 0x22

export const DW_AT_PRODUCER = 0x25

export const DW_AT_PROTOTYPED = 0x27

export const DW_AT_RETURN_ADDR = 0x2a

export const DW_AT_START_SCOPE = 0x2c

export const DW_AT_BIT_STRIDE = 0x2e

export const DW_AT_UPPER_BOUND = 0x2f

export const DW_AT_ABSTRACT_ORIGIN = 0x31

export const DW_AT_ACCESSIBILITY = 0x32

export const DW_AT_ADDRESS_CLASS = 0x33

export const DW_AT_ARTIFICIAL = 0x34

export const DW_AT_BASE_TYPES = 0x35

export const DW_AT_CALLING_CONVENTION = 0x36

export const DW_AT_COUNT = 0x37

export const DW_AT_DATA_MEMBER_LOCATION = 0x38

export const DW_AT_DECL_COLUMN = 0x39

export const DW_AT_DECL_FILE = 0x3a

export const DW_AT_DECL_LINE = 0x3b

export const DW_AT_DECLARATION = 0x3c

export const DW_AT_DISCR_LIST = 0x3d

export const DW_AT_ENCODING = 0x3e

export const DW_AT_EXTERNAL = 0x3f

export const DW_AT_FRAME_BASE = 0x40

export const DW_AT_FRIEND = 0x41

export const DW_AT_IDENTIFIER_CASE = 0x42

export const DW_AT_MACRO_INFO = 0x43

export const DW_AT_NAMELIST_ITEM = 0x44

export const DW_AT_PRIORITY = 0x45

export const DW_AT_SEGMENT = 0x46

export const DW_AT_SPECIFICATION = 0x47

export const DW_AT_STATIC_LINK = 0x48

export const DW_AT_TYPE = 0x49

export const DW_AT_USE_LOCATION = 0x4a

export const DW_AT_VARIABLE_PARAMETER = 0x4b

export const DW_AT_VIRTUALITY = 0x4c

export const DW_AT_VTABLE_ELEM_LOCATION = 0x4d

// Dwarf3
export const DW_AT_ALLOCATED = 0x4e

export const DW_AT_ASSOCIATED = 0x4f

export const DW_AT_DATA_LOCATION = 0x50

export const DW_AT_BYTE_STRIDE = 0x51

export const DW_AT_ENTRY_PC = 0x52

export const DW_AT_USE_UTF8 = 0x53

export const DW_AT_EXTENSION = 0x54

export const DW_AT_RANGES = 0x55

export const DW_AT_TRAMPOLINE = 0x56

export const DW_AT_CALL_COLUMN = 0x57

export const DW_AT_CALL_FILE = 0x58

export const DW_AT_CALL_LINE = 0x59

export const DW_AT_DESCRIPTION = 0x5a

export const DW_AT_BINARY_SCALE = 0x5b

export const DW_AT_DECIMAL_SCALE = 0x5c

export const DW_AT_SMALL = 0x5d

export const DW_AT_DECIMAL_SIGN = 0x5e

export const DW_AT_DIGIT_COUNT = 0x5f

export const DW_AT_PICTURE_STRING = 0x60

export const DW_AT_MUTABLE = 0x61

export const DW_AT_THREADS_SCALED = 0x62

export const DW_AT_EXPLICIT = 0x63

export const DW_AT_OBJECT_POINTER = 0x64

export const DW_AT_ENDIANITY = 0x65

export const DW_AT_ELEMENTAL = 0x66

export const DW_AT_PURE = 0x67

export const DW_AT_RECURSIVE = 0x68

export const DW_AT_ADDR_BASE = 0x73

export const DW_AT_LO_USER = 0x2000

export const DW_AT_HI_USER = 0x3fff

export const DW_FORM_ADDR = 0x01

export const DW_FORM_BLOCK2 = 0x03

export const DW_FORM_BLOCK4 = 0x04

export const DW_FORM_DATA2 = 0x05

export const DW_FORM_DATA4 = 0x06

export const DW_FORM_DATA8 = 0x07

export const DW_FORM_STRING = 0x08

export const DW_FORM_BLOCK = 0x09

export const DW_FORM_BLOCK1 = 0x0a

export const DW_FORM_DATA1 = 0x0b

export const DW_FORM_FLAG = 0x0c

export const DW_FORM_SDATA = 0x0d

export const DW_FORM_STRP = 0x0e

export const DW_FORM_UDATA = 0x0f

export const DW_FORM_REF_ADDR = 0x10

export const DW_FORM_REF1 = 0x11

export const DW_FORM_REF2 = 0x12

export const DW_FORM_REF4 = 0x13

export const DW_FORM_REF8 = 0x14

export const DW_FORM_REF_UDATA = 0x15

export const DW_FORM_INDIRECT = 0x16

// Dwarf4
export const DW_FORM_SEC_OFFSET = 0x17

export const DW_FORM_EXPRLOC = 0x18

export const DW_FORM_FLAG_PRESENT = 0x19

// Dwarf5
export const DW_FORM_ADDRX = 0x1b

// Pseudo-form: expanded to data4 on IOS, udata elsewhere.
export const DW_FORM_UDATA_PSEUDO = 0x99

// Pseudo-form: expands to DW_FORM_addrx in DWARF5, DW_FORM_addr in DWARF4
export const DW_FORM_LO_PC_PSEUDO = 0x9a

// Pseudo-form: expands to DW_FORM_udata in DWARF5, DW_FORM_addr in DWARF4
export const DW_FORM_HI_PC_PSEUDO = 0x9b

export const DW_OP_ADDR = 0x03

export const DW_OP_DEREF = 0x06

export const DW_OP_CONST1U = 0x08

export const DW_OP_CONST1S = 0x09

export const DW_OP_CONST2U = 0x0a

export const DW_OP_CONST2S = 0x0b

export const DW_OP_CONST4U = 0x0c

export const DW_OP_CONST4S = 0x0d

export const DW_OP_CONST8U = 0x0e

export const DW_OP_CONST8S = 0x0f

export const DW_OP_CONSTU = 0x10

export const DW_OP_CONSTS = 0x11

export const DW_OP_DUP = 0x12

export const DW_OP_DROP = 0x13

export const DW_OP_OVER = 0x14

export const DW_OP_PICK = 0x15

export const DW_OP_SWAP = 0x16

export const DW_OP_ROT = 0x17

export const DW_OP_XDEREF = 0x18

export const DW_OP_ABS = 0x19

export const DW_OP_AND = 0x1a

export const DW_OP_DIV = 0x1b

export const DW_OP_MINUS = 0x1c

export const DW_OP_MOD = 0x1d

export const DW_OP_MUL = 0x1e

export const DW_OP_NEG = 0x1f

export const DW_OP_NOT = 0x20

export const DW_OP_OR = 0x21

export const DW_OP_PLUS = 0x22

export const DW_OP_PLUS_UCONST = 0x23

export const DW_OP_SHL = 0x24

export const DW_OP_SHR = 0x25

export const DW_OP_SHRA = 0x26

export const DW_OP_XOR = 0x27

export const DW_OP_SKIP = 0x2f

export const DW_OP_BRA = 0x28

export const DW_OP_EQ = 0x29

export const DW_OP_GE = 0x2a

export const DW_OP_GT = 0x2b

export const DW_OP_LE = 0x2c

export const DW_OP_LT = 0x2d

export const DW_OP_NE = 0x2e

export const DW_OP_LIT0 = 0x30

export const DW_OP_LIT31 = 0x4f

export const DW_OP_REG0 = 0x50

export const DW_OP_REG31 = 0x6f

export const DW_OP_BREG0 = 0x70

export const DW_OP_BREG31 = 0x8f

export const DW_OP_REGX = 0x90

export const DW_OP_FBREG = 0x91

export const DW_OP_BREGX = 0x92

export const DW_OP_PIECE = 0x93

export const DW_OP_DEREF_SIZE = 0x94

export const DW_OP_XDEREF_SIZE = 0x95

export const DW_OP_NOP = 0x96

export const DW_OP_PUSH_OBJECT_ADDRESS = 0x97

export const DW_OP_CALL2 = 0x98

export const DW_OP_CALL4 = 0x99

export const DW_OP_CALL_REF = 0x9a

export const DW_OP_FORM_TLS_ADDRESS = 0x9b

export const DW_OP_CALL_FRAME_CFA = 0x9c

export const DW_OP_BIT_PIECE = 0x9d

export const DW_OP_LO_USER = 0xe0

export const DW_OP_HI_USER = 0xff

export const DW_ATE_ADDRESS = 0x01

export const DW_ATE_BOOLEAN = 0x02

export const DW_ATE_COMPLEX_FLOAT = 0x03

export const DW_ATE_FLOAT = 0x04

export const DW_ATE_SIGNED = 0x05

export const DW_ATE_SIGNED_CHAR = 0x06

export const DW_ATE_UNSIGNED = 0x07

export const DW_ATE_UNSIGNED_CHAR = 0x08

export const DW_ATE_IMAGINARY_FLOAT = 0x09

export const DW_ATE_PACKED_DECIMAL = 0x0a

export const DW_ATE_NUMERIC_STRING = 0x0b

export const DW_ATE_EDITED = 0x0c

export const DW_ATE_SIGNED_FIXED = 0x0d

export const DW_ATE_UNSIGNED_FIXED = 0x0e

export const DW_ATE_DECIMAL_FLOAT = 0x0f

export const DW_ATE_LO_USER = 0x80

export const DW_ATE_HI_USER = 0xff

export const DW_DS_UNSIGNED = 0x01

export const DW_DS_LEADING_OVERPUNCH = 0x02

export const DW_DS_TRAILING_OVERPUNCH = 0x03

export const DW_DS_LEADING_SEPARATE = 0x04

export const DW_DS_TRAILING_SEPARATE = 0x05

export const DW_END_DEFAULT = 0x00

export const DW_END_BIG = 0x01

export const DW_END_LITTLE = 0x02

export const DW_END_LO_USER = 0x40

export const DW_END_HI_USER = 0xff

export const DW_ACCESS_PUBLIC = 0x01

export const DW_ACCESS_PROTECTED = 0x02

export const DW_ACCESS_PRIVATE = 0x03

export const DW_VIS_LOCAL = 0x01

export const DW_VIS_EXPORTED = 0x02

export const DW_VIS_QUALIFIED = 0x03

export const DW_VIRTUALITY_NONE = 0x00

export const DW_VIRTUALITY_VIRTUAL = 0x01

export const DW_VIRTUALITY_PURE_VIRTUAL = 0x02

export const DW_LANG_C89 = 0x0001

export const DW_LANG_C = 0x0002

export const DW_LANG_ADA83 = 0x0003

export const DW_LANG_C_PLUS_PLUS = 0x0004

export const DW_LANG_COBOL74 = 0x0005

export const DW_LANG_COBOL85 = 0x0006

export const DW_LANG_FORTRAN77 = 0x0007

export const DW_LANG_FORTRAN90 = 0x0008

export const DW_LANG_PASCAL83 = 0x0009

export const DW_LANG_MODULA2 = 0x000a

// Dwarf3
export const DW_LANG_JAVA = 0x000b

export const DW_LANG_C99 = 0x000c

export const DW_LANG_ADA95 = 0x000d

export const DW_LANG_FORTRAN95 = 0x000e

export const DW_LANG_PLI = 0x000f

export const DW_LANG_OBJ_C = 0x0010

export const DW_LANG_OBJ_C_PLUS_PLUS = 0x0011

export const DW_LANG_UPC = 0x0012

export const DW_LANG_D = 0x0013

// Dwarf4
export const DW_LANG_PYTHON = 0x0014

// Dwarf5
export const DW_LANG_GO = 0x0016

export const DW_LANG_LO_USER = 0x8000

export const DW_LANG_HI_USER = 0xffff

export const DW_ID_CASE_SENSITIVE = 0x00

export const DW_ID_UP_CASE = 0x01

export const DW_ID_DOWN_CASE = 0x02

export const DW_ID_CASE_INSENSITIVE = 0x03

export const DW_CC_NORMAL = 0x01

export const DW_CC_PROGRAM = 0x02

export const DW_CC_NOCALL = 0x03

export const DW_CC_LO_USER = 0x40

export const DW_CC_HI_USER = 0xff

export const DW_INL_NOT_INLINED = 0x00

export const DW_INL_INLINED = 0x01

export const DW_INL_DECLARED_NOT_INLINED = 0x02

export const DW_INL_DECLARED_INLINED = 0x03

export const DW_ORD_ROW_MAJOR = 0x00

export const DW_ORD_COL_MAJOR = 0x01

export const DW_DSC_LABEL = 0x00

export const DW_DSC_RANGE = 0x01

export const DW_LNS_COPY = 0x01

export const DW_LNS_ADVANCE_PC = 0x02

export const DW_LNS_ADVANCE_LINE = 0x03

export const DW_LNS_SET_FILE = 0x04

export const DW_LNS_SET_COLUMN = 0x05

export const DW_LNS_NEGATE_STMT = 0x06

export const DW_LNS_SET_BASIC_BLOCK = 0x07

export const DW_LNS_CONST_ADD_PC = 0x08

export const DW_LNS_FIXED_ADVANCE_PC = 0x09

// Dwarf3
export const DW_LNS_SET_PROLOGUE_END = 0x0a

export const DW_LNS_SET_EPILOGUE_BEGIN = 0x0b

export const DW_LNS_SET_ISA = 0x0c

export const DW_LNE_END_SEQUENCE = 0x01

export const DW_LNE_SET_ADDRESS = 0x02

export const DW_LNE_DEFINE_FILE = 0x03

export const DW_LNE_LO_USER = 0x80

export const DW_LNE_HI_USER = 0xff

export const DW_RLE_END_OF_LIST = 0x0

export const DW_RLE_BASE_ADDRESSX = 0x1

export const DW_RLE_STARTX_ENDX = 0x2

export const DW_RLE_STARTX_LENGTH = 0x3

export const DW_RLE_OFFSET_PAIR = 0x4

export const DW_RLE_BASE_ADDRESS = 0x5

export const DW_RLE_START_END = 0x6

export const DW_RLE_START_LENGTH = 0x7

export const DW_LLE_END_OF_LIST = 0x0

export const DW_LLE_BASE_ADDRESSX = 0x1

export const DW_LLE_STARTX_ENDX = 0x2

export const DW_LLE_STARTX_LENGTH = 0x3

export const DW_LLE_OFFSET_PAIR = 0x4

export const DW_LLE_DEFAULT_LOCATION = 0x5

export const DW_LLE_BASE_ADDRESS = 0x6

export const DW_LLE_START_END = 0x7

export const DW_LLE_START_LENGTH = 0x8

export const DW_LNCT_PATH = 0x01

export const DW_LNCT_DIRECTORY_INDEX = 0x02

export const DW_LNCT_TIMESTAMP = 0x03

export const DW_LNCT_SIZE = 0x04

export const DW_LNCT_MD5 = 0x05

export const DW_LNCT_LO_USER = 0x2000

export const DW_LNCT_HI_USER = 0x3fff

export const DW_UT_COMPILE = 0x01

export const DW_UT_TYPE = 0x02

export const DW_UT_PARTIAL = 0x03

export const DW_UT_SKELETON = 0x04

export const DW_UT_SPLIT_COMPILE = 0x05

export const DW_UT_SPLIT_TYPE = 0x06

export const DW_UT_LO_USER = 0x80

export const DW_UT_HI_USER = 0xff

export const DW_MACINFO_DEFINE = 0x01

export const DW_MACINFO_UNDEF = 0x02

export const DW_MACINFO_START_FILE = 0x03

export const DW_MACINFO_END_FILE = 0x04

export const DW_MACINFO_VENDOR_EXT = 0xff

// operand,...
export const DW_CFA_NOP = 0x00

export const DW_CFA_SET_LOC = 0x01

export const DW_CFA_ADVANCE_LOC1 = 0x02

export const DW_CFA_ADVANCE_LOC2 = 0x03

export const DW_CFA_ADVANCE_LOC4 = 0x04

export const DW_CFA_OFFSET_EXTENDED = 0x05

export const DW_CFA_RESTORE_EXTENDED = 0x06

export const DW_CFA_UNDEFINED = 0x07

export const DW_CFA_SAME_VALUE = 0x08

export const DW_CFA_REGISTER = 0x09

export const DW_CFA_REMEMBER_STATE = 0x0a

export const DW_CFA_RESTORE_STATE = 0x0b

export const DW_CFA_DEF_CFA = 0x0c

export const DW_CFA_DEF_CFA_REGISTER = 0x0d

export const DW_CFA_DEF_CFA_OFFSET = 0x0e

export const DW_CFA_DEF_CFA_EXPRESSION = 0x0f

export const DW_CFA_EXPRESSION = 0x10

export const DW_CFA_OFFSET_EXTENDED_SF = 0x11

export const DW_CFA_DEF_CFA_SF = 0x12

export const DW_CFA_DEF_CFA_OFFSET_SF = 0x13

export const DW_CFA_VAL_OFFSET = 0x14

export const DW_CFA_VAL_OFFSET_SF = 0x15

export const DW_CFA_VAL_EXPRESSION = 0x16

export const DW_CFA_LO_USER = 0x1c

export const DW_CFA_HI_USER = 0x3f

// Opcodes that take an addend operand.
export const DW_CFA_ADVANCE_LOC = 0x1 << 6

export const DW_CFA_OFFSET = 0x2 << 6

export const DW_CFA_RESTORE = 0x3 << 6
