// X standard library compatibility layer: Zig 0.17 math declarations (std.math) (module zigmathdecl)
//
// Generated declaration surface: records, enum choices, aliases and
// constants extracted from the Zig 0.17.1 standard library.

module zigmathdecl

record ZigMathDecl_CompareOperator {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_F80 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_FloatRepr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_Frexp {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_Modf {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_Order {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_Sign {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_Const {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_Exactness {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_Managed {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_Managed_ConvertError {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_Mutable {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_Mutable_ConvertError {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_Round {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_big_int_TwosCompIntLimit {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_complex {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isFinite {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isInf {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isNan {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isNegativeInf {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isNegativeZero {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isNormal {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isPositiveInf {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isPositiveZero {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_isSignalNan {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_lgamma {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_log10_int {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_nextAfter {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigMathDecl_scalbn {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

constant ZIGMATHDECL_ALIGNCASTERROR = 0
constant ZIGMATHDECL_BIG_DOUBLELIMB = 0
constant ZIGMATHDECL_BIG_HALFLIMB = 2
constant ZIGMATHDECL_BIG_LIMB = 0
constant ZIGMATHDECL_BIG_LOG2LIMB = 0
constant ZIGMATHDECL_BIG_SIGNEDDOUBLELIMB = 0
constant ZIGMATHDECL_BIG_SIGNEDLIMB = 0
constant ZIGMATHDECL_BIG_INT_CONST_CONVERTERROR = 0
constant ZIGMATHDECL_BIG_INT_MANAGED_DEFAULT_CAPACITY = 4
constant ZIGMATHDECL_BIG_INT_MANAGED_SIGN_BIT = 1
constant ZIGMATHDECL_DEG_PER_RAD = 57.29577951308232
constant ZIGMATHDECL_E = 2.718281828459045
constant ZIGMATHDECL_FLOATEPS = 0
constant ZIGMATHDECL_FLOATEPSAT = 0
constant ZIGMATHDECL_FLOATEXPONENTBITS = 0
constant ZIGMATHDECL_FLOATEXPONENTMAX = 0
constant ZIGMATHDECL_FLOATEXPONENTMIN = 0
constant ZIGMATHDECL_FLOATFRACTIONALBITS = 0
constant ZIGMATHDECL_FLOATMANTISSABITS = 0
constant ZIGMATHDECL_FLOATMAX = 0
constant ZIGMATHDECL_FLOATMIN = 0
constant ZIGMATHDECL_FLOATTRUEMIN = 0
constant ZIGMATHDECL_ILOGB_FP_ILOGB0 = 32
constant ZIGMATHDECL_ILOGB_FP_ILOGBNAN = 32
constant ZIGMATHDECL_INF = 0
constant ZIGMATHDECL_LN10 = 2.302585092994046
constant ZIGMATHDECL_LN2 = 0.6931471805599453
constant ZIGMATHDECL_LOG10E = 0.4342944819032518
constant ZIGMATHDECL_LOG2E = 1.4426950408889634
constant ZIGMATHDECL_LONG_DOUBLE = 0
constant ZIGMATHDECL_NAN = 0
constant ZIGMATHDECL_PHI = 1.618033988749895
constant ZIGMATHDECL_PI = 3.141592653589793
constant ZIGMATHDECL_RAD_PER_DEG = 0.017453292519943295
constant ZIGMATHDECL_SNAN = 0
constant ZIGMATHDECL_SQRT1_2 = 0.7071067811865476
constant ZIGMATHDECL_SQRT2 = 1.4142135623730951
constant ZIGMATHDECL_TAU = 6.283185307179586
constant ZIGMATHDECL_TWO_SQRTPI = 1.1283791670955126
