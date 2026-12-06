// voxel_bench — Rust reference for the voxel-engine benchmark suite.
//
// Same protocol as the C harness: one binary runs every available kernel
// `warmup + reps` times, checks that the checksum is stable, and prints
// `name min_ns median_ns checksum_hex`. Checksums are bit-identical across
// languages; floats are folded in by their IEEE-754 bit pattern. Kernels
// without a Rust reference yet are simply absent from the registry, so the
// binary still serves the implemented subset.
mod common;
mod chunks;
mod physics;
mod app;
mod vecmath;

use std::time::Instant;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let mut it = args.iter();
    let reps: u32 = it.next().and_then(|s| s.parse().ok()).unwrap_or(5);
    let warmup: u32 = it.next().and_then(|s| s.parse().ok()).unwrap_or(1);
    let selected: Vec<&String> = it.collect();

    for &(name, ref kernel) in common::registry() {
        if !selected.is_empty() && !selected.iter().any(|s| s.as_str() == name) {
            continue;
        }
        run_kernel(name, kernel.clone(), reps, warmup);
    }
}

fn run_kernel(name: &str, kernel: common::Kernel, reps: u32, warmup: u32) {
    let mut state = (kernel.setup)();
    let mut checksum = 0u64;
    let mut times: Vec<u64> = Vec::with_capacity(reps as usize);
    for i in 0..warmup + reps {
        let t0 = Instant::now();
        let sum = (kernel.run)(&mut *state);
        let t1 = Instant::now();
        if i == 0 {
            checksum = sum;
        } else if sum != checksum {
            eprintln!("{}: nondeterministic checksum", name);
            std::process::exit(3);
        }
        if i >= warmup {
            times.push((t1 - t0).as_nanos() as u64);
        }
    }
    (kernel.teardown)(state);
    times.sort_unstable();
    let min = times.first().copied().unwrap_or(0);
    let median = times.get(times.len() / 2).copied().unwrap_or(0);
    println!("{} {} {} {:016x}", name, min, median, checksum);
}
