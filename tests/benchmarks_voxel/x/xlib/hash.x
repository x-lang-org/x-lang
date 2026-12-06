// xlib/hash.x — splitmix64 checksum primitives shared by every kernel.
//
// The same finaliser and random stream as the C/Zig/Rust references, so the
// checksums agree bit-for-bit. Integer arithmetic only; `>>` is the logical
// right shift on the 64-bit pattern.
module xlib.hash

/// splitmix64 finaliser.
export function mix64(z: integer) -> integer {
    let mutable v = z
    v = v ^ (v >> 30)
    v = v * 0xbf58476d1ce4e5b9
    v = v ^ (v >> 27)
    v = v * 0x94d049bb133111eb
    v = v ^ (v >> 31)
    v
}

/// Fold `v` into the running checksum `h`.
export function hash_add(h: integer, v: integer) -> integer {
    mix64(h ^ v)
}

/// Counter-based deterministic generator.
export class Rng {
    public let mutable state: integer

    public new(seed: integer) {
        this.state = seed
    }

    public function next() -> integer {
        this.state = this.state + 0x9e3779b97f4a7c15
        mix64(this.state)
    }

    /// Uniform [0, 1) with 24 fractional bits (exact in float).
    public function unit() -> float {
        (this.next() >> 40) as float * (1.0 / 16777216.0)
    }
}

/// IEEE-754 bit pattern of a float, as a 64-bit integer.
///
/// Declared here directly so kernels that import xlib.hash do not depend on
/// the prelude name; the interpreter and both compiled backends implement
/// `x_float_bits`.
external "c" function x_float_bits(value: float) -> integer

export function float_bits64(value: float) -> integer {
    unsafe {
        x_float_bits(value)
    }
}
