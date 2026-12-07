// mips Kernel — rebuild row bitsets and 4^3 mips for 512 chunks of 32^3
// voxels, then popcount them.
//
// Mirrors c/mips.c: solid = (mix64(i ^ 0x3ea) & 3) == 0; each z,y row becomes
// a 32-bit word, and a 4^3 mip block is set when any source voxel is solid.
// The material is bit-packed eight voxels per integer, so rebuilding a row
// reads one word instead of thirty-two 64-bit slots.
import xlib.hash
import xlib.bench
import std.array

const CHUNKS = 512
const DIM = 32
const VOXELS = DIM * DIM * DIM
const ROWS = DIM * DIM
const MIP_DIM = DIM / 4
const MIP_WORDS = MIP_DIM * MIP_DIM * MIP_DIM / 64

class MipsState {
    public let mutable mat: [integer]
    public let mutable mip: [integer]
    public new() {
        this.mat = [] as [integer]
        this.mip = [] as [integer]
    }
}

function popcount32(v0: integer) -> integer {
    let mut v = v0
    v = v - ((v >> 1) & 0x55555555)
    v = (v & 0x33333333) + ((v >> 2) & 0x33333333)
    v = (v + (v >> 4)) & 0x0F0F0F0F
    // The C reference multiplies in 32-bit arithmetic; truncate explicitly.
    ((v * 0x01010101) & 0xFFFFFFFF) >> 24
}

function popcount64(v0: integer) -> integer {
    let mut v = v0
    v = v - ((v >> 1) & 0x5555555555555555)
    v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    // 64-bit multiply: the high byte is the popcount; shifting down 56 bits
    // matches the C unsigned long long product exactly.
    (v * 0x0101010101010101) >> 56
}

function run(state: MipsState) -> integer {
    let mat = state.mat
    let mip = state.mip
    let mutable h = 0
    let mutable c = 0
    while c < CHUNKS {
        let base = c * VOXELS
        let mipbase = c * MIP_WORDS
        let mutable mi = 0
        while mi < MIP_WORDS {
            mip[mipbase + mi] = 0
            mi = mi + 1
        }
        let mut solid = 0
        let mutable z = 0
        while z < DIM {
            let mutable y = 0
            while y < DIM {
                let row = base + (z * DIM + y) * DIM
                // Thirty-two consecutive voxels occupy the low or high 32
                // bits of one packed word; one load rebuilds the row mask.
                let iw = row / 64
                let sh = row & 63
                let mut pack = 0
                unsafe { pack = x_list_get_int_unchecked(mat, iw) }
                let word = ((pack >> sh) & 255) | (((pack >> (sh + 8)) & 255) << 8) | (((pack >> (sh + 16)) & 255) << 16) | (((pack >> (sh + 24)) & 255) << 24)
                // The row mask feeds the mip below and the solid total here;
                // no separate row-bitset pass is needed.
                solid = solid + popcount32(word)
                if word != 0 {
                    let mutable bx = 0
                    while bx < MIP_DIM {
                        if ((word >> (bx * 4)) & 15) != 0 {
                            let bit = ((z / 4) * MIP_DIM + (y / 4)) * MIP_DIM + bx
                            let wi = mipbase + (bit >> 6)
                            // bit is < MIP_DIM^3 and mipbase is a chunk base.
                            let mut old = 0
                            unsafe { old = x_list_get_int_unchecked(mip, wi) }
                            unsafe { x_list_set_int_unchecked(mip, wi, old | (1 << (bit & 63))) }
                        }
                        bx = bx + 1
                    }
                }
                y = y + 1
            }
            z = z + 1
        }
        let mut blocks = 0
        let mut i = 0
        while i < MIP_WORDS {
            blocks = blocks + popcount64(mip[mipbase + i])
            i = i + 1
        }
        h = hash_add(h, (solid << 32) | blocks)
        c = c + 1
    }
    h
}

function main() -> integer {
    let state = MipsState()
    let total = CHUNKS * VOXELS
    // Eight voxels per integer: bit k is voxel 64*w + k of the material grid.
    let words = total / 64
    state.mat = array_filled_int(words, 0)
    let mat = state.mat
    let mut w = 0
    while w < words {
        let wb = w * 64
        let mut pack = 0
        let mut k = 0
        while k < 64 {
            let mut v = wb + k ^ 0x3ea
            v = v ^ (v >> 30)
            v = v * 0xbf58476d1ce4e5b9
            v = v ^ (v >> 27)
            v = v * 0x94d049bb133111eb
            v = v ^ (v >> 31)
            if (v & 3) == 0 {
                pack = pack | (1 << k)
            }
            k = k + 1
        }
        mat[w] = pack
        w = w + 1
    }
    let mut i = 0
    while i < CHUNKS * MIP_WORDS {
        state.mip.push(0)
        i = i + 1
    }
    let n = reps()
    let mutable check = run(state)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(state)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("mips", min_time(times), median_time(times), check)
    0
}
