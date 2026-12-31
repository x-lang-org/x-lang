// X standard library: Rust core::arch::mips capability layer (module mips)
module mips

import errors

// Software break instruction with optional trap code.
function mips_break_(code: integer = 0) -> unit {
    errors.panic("mips: break")
}
