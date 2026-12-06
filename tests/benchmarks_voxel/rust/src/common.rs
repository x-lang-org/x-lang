// common.rs — shared contract for the Rust reference kernels.
//
// A kernel owns its state as a boxed `Any`; setup, run and teardown are
// ordinary Rust functions. `run` returns the same u64 checksum the C and X
// references print, so the harness can compare lanes bit-for-bit.

#[derive(Clone, Copy)]
pub struct Kernel {
    pub setup: fn() -> Box<dyn KernelState>,
    pub run: fn(&mut dyn KernelState) -> u64,
    pub teardown: fn(Box<dyn KernelState>),
}

pub trait KernelState {
    fn as_any(&self) -> &dyn std::any::Any;
    fn as_any_mut(&mut self) -> &mut dyn std::any::Any;
}
impl<T: 'static> KernelState for T {
    fn as_any(&self) -> &dyn std::any::Any {
        self
    }
    fn as_any_mut(&mut self) -> &mut dyn std::any::Any {
        self
    }
}

/// splitmix64 finaliser, identical to `mix64` in every other reference.
#[inline]
pub fn mix64(z0: u64) -> u64 {
    let mut z = z0;
    z ^= z >> 30;
    z = z.wrapping_mul(0xbf58476d1ce4e5b9);
    z ^= z >> 27;
    z = z.wrapping_mul(0x94d049bb133111eb);
    z ^= z >> 31;
    z
}

/// Fold `v` into the running checksum `h`.
#[inline]
pub fn hash_add(h: u64, v: u64) -> u64 {
    mix64(h ^ v)
}

/// IEEE-754 bit pattern of an f64.
#[inline]
pub fn f64_bits(d: f64) -> u64 {
    d.to_bits()
}

/// Counter-based deterministic generator (splitmix64 stream).
pub struct Rng {
    pub s: u64,
}

impl Rng {
    pub fn new(seed: u64) -> Self {
        Rng { s: seed }
    }

    #[inline]
    pub fn next(&mut self) -> u64 {
        self.s = self.s.wrapping_add(0x9e3779b97f4a7c15);
        mix64(self.s)
    }

    /// Uniform [0, 1) with 24 fractional bits so the value is exact in f32.
    #[inline]
    pub fn unit(&mut self) -> f32 {
        ((self.next() >> 40) as f32) * (1.0 / 16777216.0)
    }
}

/// Kernel registry: every kernel with a Rust reference, in suite order.
pub fn registry() -> &'static [(&'static str, Kernel)] {
    static ALL: std::sync::OnceLock<Vec<(&'static str, Kernel)>> = std::sync::OnceLock::new();
    ALL.get_or_init(|| {
        let mut v = Vec::new();
        v.extend_from_slice(crate::chunks::KERNELS);
        v.extend_from_slice(crate::physics::KERNELS);
        v.extend_from_slice(crate::app::KERNELS);
        v
    })
}
