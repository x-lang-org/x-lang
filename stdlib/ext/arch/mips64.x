// X standard library: Rust core::arch::mips64 capability layer (module mips64)
module mips64

// Software break instruction with optional trap code.
function mips64_break_(code: integer = 0) -> unit {
    _runtime_fail("mips64: break")
}
