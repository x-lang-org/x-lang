// X standard library: Rust core::arch::mips capability layer (module mips)
module mips

// Software break instruction with optional trap code.
function mips_break_(code: integer = 0) -> unit {
    _runtime_fail("mips: break")
}
