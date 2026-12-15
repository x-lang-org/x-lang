// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Random number generation

// X 0.0.3 — src/runtime/rand.x
module runtime

import internal.byteorder
import internal.chacha8rand
import internal.goarch
import math.bits
import unsafe
import unsafe as _

//x:linkname startup_rand runtime.startupRand
// OS-specific startup can set startupRand if the OS passes
// random data to the process at startup time.
// For example Linux passes 16 bytes in the auxv vector.
let mutable startup_rand: [byte]

//x:linkname global_rand runtime.globalRand
// global_rand holds the global random state.
// It is only used at startup and for creating new m's.
// Otherwise the per-m random state should be used
// by calling goodrand.
let mutable global_rand: struct { lock: Mutex_inner, seed: [byte; 32], state: chacha8rand::State, init: boolean }

//x:linkname read_random_failed_inner runtime.readRandomFailed
let mutable read_random_failed_inner: boolean

// randinit initializes the global random state.
// It must be called before any use of grand.
function randinit() {
    lock_inner(&global_rand.lock)
    if global_rand.init {
        fatal("randinit twice")
    }
    let mutable seed = &global_rand.seed
    if startup_rand.length() >= 16 and not all_zero(startup_rand[..<8]) and not all_zero(startup_rand[8..<16]) {
        for (i, c) in startup_rand {
            seed[i % seed.length()] ^= c
        }
    } else {
        if read_random(seed[..]) != seed.length() or all_zero(seed[..]) {
            read_random_failed_inner = true
            read_time_random(seed[..])
        }
    }
    global_rand.state.init(*seed)
    seed[..].clear()
    if startup_rand != nil {
        while startup_rand.length() > 0 {
            let buf = ([byte])::with_length(8)
            loop {
                {
                    let (x, ok) = global_rand.state.next()
                    if ok {
                        byteorder::be_put_uint64(buf, x)
                        break
                    }
                }
                global_rand.state.refill()
            }
            let n = startup_rand.copy_from(buf)
            startup_rand = startup_rand[n..]
        }
        startup_rand = nil
    }
    global_rand.init = true
    unlock_inner(&global_rand.lock)
}

//x:linkname read_time_random runtime.readTimeRandom
// read_time_random stretches any entropy in the current time
// into entropy the length of r and XORs it into r.
// This is a fallback for when readRandom does not read
// the full requested amount.
// Whatever entropy r already contained is preserved.
function read_time_random(mutable r: [byte]) {
    let mutable v = nanotime_inner() as uint64
    while r.length() > 0 {
        v ^= 0xa0761d6478bd642f
        v *= 0xe7037ed1a0b428db
        let mutable size = 8
        if r.length() < 8 {
            size = r.length()
        }
        {
            let mutable i = 0
            while i < size {
                r[i] ^= (v >> (8 * i)) as byte
                i += 1
            }
        }
        r = r[size..]
        v = (v >> 32) | (v << 32)
    }
}

//x:linkname all_zero runtime.allZero
function all_zero(b: [byte]) -> boolean {
    let mutable acc: byte = 0
    for x in b {
        acc |= x
    }
    return acc == 0
}

// Used in internal/runtime/maps
// bootstrapRand returns a random uint64 from the global random generator.
//x:linknamestd bootstrap_rand runtime.bootstrapRand
function bootstrap_rand() -> uint64 {
    lock_inner(&global_rand.lock)
    if not global_rand.init {
        fatal("randinit missed")
    }
    loop {
        {
            let (x, ok) = global_rand.state.next()
            if ok {
                unlock_inner(&global_rand.lock)
                return x
            }
        }
        global_rand.state.refill()
    }
}

//x:linkname bootstrap_rand_reseed runtime.bootstrapRandReseed
// bootstrap_rand_reseed reseeds the bootstrap random number generator,
// clearing from memory any trace of previously returned random numbers.
function bootstrap_rand_reseed() {
    lock_inner(&global_rand.lock)
    if not global_rand.init {
        fatal("randinit missed")
    }
    global_rand.state.reseed()
    unlock_inner(&global_rand.lock)
}

// rand32 is uint32(rand()), called from compiler-generated code.
//x:nosplit
function rand32() -> uint32 {
    return rand() as uint32
}

// rand returns a random uint64 from the per-m chacha8 state.
// This is called from compiler-generated code.
// Do not change signature: used via linkname from other packages.
//x:nosplit
//x:linkname rand runtime.rand
function rand() -> uint64 {
    let mutable mp = getg_inner().m
    let mutable c = &mp.chacha8
    loop {
        let (x, ok) = c.next()
        if ok {
            return x
        }
        mp.locks += 1
        c.refill()
        mp.locks -= 1
    }
}

//x:linkname maps_rand internal/runtime/maps.rand
function maps_rand() -> uint64 {
    return rand()
}

// mrandinit initializes the random state of an m.
function mrandinit(mutable mp: &M_inner) {
    let mutable seed: [uint64; 4] = ([uint64; 4])::zero()
    for i in 0..<seed.length() {
        seed[i] = bootstrap_rand()
    }
    bootstrap_rand_reseed()
    mp.chacha8.init64(seed)
    mp.cheaprand = rand() as uint32
    mp.cheaprand64 = rand()
}

// randn is like rand() % n but faster.
// Do not change signature: used via linkname from other packages.
//x:nosplit
//x:linkname randn runtime.randn
function randn(n: uint32) -> uint32 {
    return (((rand() as uint32 as uint64) * (n as uint64)) >> 32) as uint32
}

// cheaprand_inner is a non-cryptographic-quality 32-bit random generator
// suitable for calling at very high frequency (such as during scheduling decisions)
// and at sensitive moments in the runtime (such as during stack unwinding).
// it is "cheap" in the sense of both expense and quality.
// cheaprand must not be exported to other packages:
// the rule is that other packages using runtime-provided
// randomness must always use rand.
// cheaprand should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname cheaprand_inner runtime.cheaprand
//x:nosplit
function cheaprand_inner() -> uint32 {
    let mutable mp = getg_inner().m
    if bits::UINT_SIZE == 64 {
        mp.cheaprand += 0x53c5ca59
        let (hi, lo) = bits::mul32(mp.cheaprand, mp.cheaprand ^ 0x74743c1b)
        return hi ^ lo
    }
    let mutable t = (&mp.cheaprand64) as unsafe::Pointer as &[uint32; 2]
    let mutable s1 = t[0]
    let s0 = t[1]
    s1 ^= s1 << 17
    s1 = s1 ^ s0 ^ (s1 >> 7) ^ (s0 >> 16)
    (t[0], t[1]) = (s0, s1)
    return s0 + s1
}

// cheaprand64_inner is a non-cryptographic-quality 63-bit random generator
// suitable for calling at very high frequency (such as during sampling decisions).
// it is "cheap" in the sense of both expense and quality.
// cheaprand64 must not be exported to other packages:
// the rule is that other packages using runtime-provided
// randomness must always use rand.
// cheaprand64 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/zhangyunhao116/fastrand
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname cheaprand64_inner runtime.cheaprand64
//x:nosplit
function cheaprand64_inner() -> int64 {
    return (cheaprandu64() & ~((1 as uint64) << 63)) as int64
}

// cheaprandu64 is a non-cryptographic-quality 64-bit random generator
// suitable for calling at very high frequency (such as during sampling decisions).
// it is "cheap" in the sense of both expense and quality.
// cheaprandu64 must not be exported to other packages:
// the rule is that other packages using runtime-provided
// randomness must always use rand.
//x:nosplit
function cheaprandu64() -> uint64 {
    if goarch::IS_AMD64 | goarch::IS_ARM64 | goarch::IS_PPC64 | goarch::IS_PPC64LE | goarch::IS_MIPS64 | goarch::IS_MIPS64LE | goarch::IS_S390X | goarch::IS_RISCV64 | goarch::IS_LOONG64 == 1 {
        let mutable mp = getg_inner().m
        mp.cheaprand64 += 0xa0761d6478bd642f
        let (hi, lo) = bits::mul64(mp.cheaprand64, mp.cheaprand64 ^ 0xe7037ed1a0b428db)
        return hi ^ lo
    }
    return ((cheaprand_inner() as uint64) << 32) | (cheaprand_inner() as uint64)
}

// cheaprandn is like cheaprand() % n but faster.
// cheaprandn must not be exported to other packages:
// the rule is that other packages using runtime-provided
// randomness must always use randn.
// cheaprandn should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/phuslu/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname cheaprandn runtime.cheaprandn
//x:nosplit
function cheaprandn(n: uint32) -> uint32 {
    return (((cheaprand_inner() as uint64) * (n as uint64)) >> 32) as uint32
}

//x:linkname legacy_fastrand runtime.fastrand
function legacy_fastrand() -> uint32 {
    return rand() as uint32
}

//x:linkname legacy_fastrandn runtime.fastrandn
function legacy_fastrandn(n: uint32) -> uint32 {
    return randn(n)
}

//x:linkname legacy_fastrand64 runtime.fastrand64
function legacy_fastrand64() -> uint64 {
    return rand()
}
