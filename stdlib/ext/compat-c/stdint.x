// X standard library: fixed-width integer names and constants (module stdint)
//
// X has a single 64-bit signed integer type; fixed-width names are aliases
// to integer with the documented two's-complement bit-pattern semantics
// used by binary and bits.

module stdint

alias Int8 = integer
alias Int16 = integer
alias Int32 = integer
alias Int64 = integer
alias Uint8 = integer
alias Uint16 = integer
alias Uint32 = integer
alias Uint64 = integer
alias IntLeast8 = integer
alias IntLeast16 = integer
alias IntLeast32 = integer
alias IntLeast64 = integer
alias UintLeast8 = integer
alias UintLeast16 = integer
alias UintLeast32 = integer
alias UintLeast64 = integer
alias IntFast8 = integer
alias IntFast16 = integer
alias IntFast32 = integer
alias IntFast64 = integer
alias UintFast8 = integer
alias UintFast16 = integer
alias UintFast32 = integer
alias UintFast64 = integer
alias IntMax = integer
alias UintMax = integer
alias IntPtr = integer
alias UintPtr = integer

constant STDINT_VERSION = "C23"

function stdint_int8(value: integer) -> integer { return value }
function stdint_int16(value: integer) -> integer { return value }
function stdint_int32(value: integer) -> integer { return value }
function stdint_int64(value: integer) -> integer { return value }
function stdint_uint8(value: integer) -> integer { return value }
function stdint_uint16(value: integer) -> integer { return value }
function stdint_uint32(value: integer) -> integer { return value }
function stdint_uint64(value: integer) -> integer { return value }
function stdint_intmax(value: integer) -> integer { return value }
function stdint_uintmax(value: integer) -> integer { return value }
