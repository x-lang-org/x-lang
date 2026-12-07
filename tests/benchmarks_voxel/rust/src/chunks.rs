// chunks.rs — data-structure kernels: dda, sort, slotmap, flood, surface,
// mips, mass, islands, colour, chunkmap. Each mirrors its C reference
// exactly (same integer arithmetic, same float association order) so the
// checksums agree bit-for-bit.
use crate::common::{f64_bits, hash_add, mix64, Kernel};

// ======================================================================== dda

struct Dda {
    words: Vec<u64>,
}

const N: usize = 128;
const RAYS: usize = 100000;
const CELLS: usize = N * N * N;

fn dda_setup() -> Box<dyn crate::common::KernelState> {
    let mut words = vec![0u64; CELLS / 64];
    for i in 0..CELLS {
        if (mix64(i as u64) & 7) == 0 {
            words[i >> 6] |= 1u64 << (i & 63);
        }
    }
    Box::new(Dda { words })
}

#[inline]
fn dda_solid(d: &Dda, x: i32, y: i32, z: i32) -> bool {
    let i = ((x as u32) * N as u32 + y as u32) * N as u32 + z as u32;
    ((d.words[(i >> 6) as usize] >> (i & 63)) & 1) == 1
}

fn dda_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let d = state.as_any().downcast_ref::<Dda>().unwrap();
    let mut rng = crate::common::Rng::new(0x1234);
    let mut h = 0u64;
    for _ in 0..RAYS {
        let ox = rng.unit() * N as f32;
        let oy = rng.unit() * N as f32;
        let oz = rng.unit() * N as f32;
        let mut dx = rng.unit() * 2.0 - 1.0;
        let mut dy = rng.unit() * 2.0 - 1.0;
        let mut dz = rng.unit() * 2.0 - 1.0;
        let mut len = (dx * dx + dy * dy + dz * dz).sqrt();
        if len < 1e-3 {
            dx = 1.0;
            dy = 0.0;
            dz = 0.0;
            len = 1.0;
        }
        dx /= len;
        dy /= len;
        dz /= len;
        if dx.abs() < 1e-6 {
            dx = 1e-6;
        }
        if dy.abs() < 1e-6 {
            dy = 1e-6;
        }
        if dz.abs() < 1e-6 {
            dz = 1e-6;
        }

        let mut ix = ox as i32;
        let mut iy = oy as i32;
        let mut iz = oz as i32;
        let sx = if dx > 0.0 { 1 } else { -1 };
        let sy = if dy > 0.0 { 1 } else { -1 };
        let sz = if dz > 0.0 { 1 } else { -1 };
        let invx = 1.0 / dx;
        let invy = 1.0 / dy;
        let invz = 1.0 / dz;
        let tdx = invx.abs();
        let tdy = invy.abs();
        let tdz = invz.abs();
        let mut tx = if dx > 0.0 {
            ((ix + 1) as f32 - ox) * invx
        } else {
            (ix as f32 - ox) * invx
        };
        let mut ty = if dy > 0.0 {
            ((iy + 1) as f32 - oy) * invy
        } else {
            (iy as f32 - oy) * invy
        };
        let mut tz = if dz > 0.0 {
            ((iz + 1) as f32 - oz) * invz
        } else {
            (iz as f32 - oz) * invz
        };

        let mut steps = 0u32;
        loop {
            if dda_solid(d, ix, iy, iz) {
                let cell = (ix as u64 * N as u64 + iy as u64) * N as u64 + iz as u64;
                h = hash_add(h, cell | ((steps as u64) << 32));
                break;
            }
            if tx < ty {
                if tx < tz {
                    ix += sx;
                    tx += tdx;
                } else {
                    iz += sz;
                    tz += tdz;
                }
            } else if ty < tz {
                iy += sy;
                ty += tdy;
            } else {
                iz += sz;
                tz += tdz;
            }
            steps += 1;
            if ix < 0 || iy < 0 || iz < 0 || ix >= N as i32 || iy >= N as i32 || iz >= N as i32 {
                h = hash_add(h, 0xffffffffu64 ^ steps as u64);
                break;
            }
        }
    }
    h
}

fn dda_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ======================================================================= sort

struct SortState {
    keys: Vec<u64>,
    initial: Vec<u64>,
}

const KEYS: usize = 1 << 19;
const SAMPLE_STRIDE: usize = 977;

fn sort_setup() -> Box<dyn crate::common::KernelState> {
    let mut rng = crate::common::Rng::new(0x5027);
    let mut initial = Vec::with_capacity(KEYS);
    for _ in 0..KEYS {
        initial.push(rng.next() >> 1);
    }
    Box::new(SortState {
        keys: vec![0; KEYS],
        initial,
    })
}

fn sift_down(a: &mut [u64], root0: usize, n: usize) {
    let mut root = root0;
    loop {
        let child = root * 2 + 1;
        if child >= n {
            break;
        }
        let mut c = child;
        if child + 1 < n && a[child] < a[child + 1] {
            c = child + 1;
        }
        if a[root] >= a[c] {
            break;
        }
        a.swap(root, c);
        root = c;
    }
}

fn heapsort_range(a: &mut [u64]) {
    let n = a.len();
    for i in (0..n / 2).rev() {
        sift_down(a, i, n);
    }
    for end in (1..n).rev() {
        a.swap(0, end);
        sift_down(a, 0, end);
    }
}

fn introsort(mut a: &mut [u64], mut depth: i32) {
    let mut n = a.len();
    while n > 16 {
        if depth == 0 {
            heapsort_range(&mut a[..n]);
            return;
        }
        depth -= 1;
        let mid = n / 2;
        if a[mid] < a[0] {
            a.swap(mid, 0);
        }
        if a[n - 1] < a[0] {
            a.swap(n - 1, 0);
        }
        if a[n - 1] < a[mid] {
            a.swap(n - 1, mid);
        }
        let pivot = a[mid];
        a[mid] = a[n - 1];
        let mut i = 0usize;
        let mut j = n as i64 - 2;
        while (i as i64) <= j {
            while a[i] < pivot {
                i += 1;
            }
            while j >= 0 && a[j as usize] > pivot {
                j -= 1;
            }
            if (i as i64) <= j {
                a.swap(i, j as usize);
                i += 1;
                j -= 1;
            }
        }
        a[n - 1] = a[i];
        a[i] = pivot;
        let left_n = i;
        let right_n = n - i - 1;
        if left_n < right_n {
            introsort(&mut a[..left_n], depth);
            a = &mut a[i + 1..n];
            n = right_n;
        } else {
            introsort(&mut a[i + 1..n], depth);
            n = i;
        }
    }
    for i in 1..n {
        let key = a[i];
        let mut j = i;
        while j > 0 && a[j - 1] > key {
            a[j] = a[j - 1];
            j -= 1;
        }
        a[j] = key;
    }
}

fn depth_limit(mut n: u32) -> i32 {
    let mut d = 0;
    while n > 1 {
        n >>= 1;
        d += 1;
    }
    d * 2
}

fn sort_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<SortState>().unwrap();
    s.keys.copy_from_slice(&s.initial);
    introsort(&mut s.keys, depth_limit(KEYS as u32));
    let mut h = 0u64;
    let mut i = 0;
    while i < KEYS {
        h = hash_add(h, s.keys[i]);
        i += SAMPLE_STRIDE;
    }
    hash_add(h, s.keys[KEYS - 1])
}

fn sort_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}


// ============================================================== slotmap

const SLOTS: usize = 65536;
const OPS: usize = 1 << 22;

struct SlotState {
    generation: Vec<u32>,
    value: Vec<u64>,
    free_list: Vec<u32>,
    free_top: u32,
    used: u32,
    base_generation: Vec<u32>,
    base_value: Vec<u64>,
    base_used: u32,
}

fn slotmap_setup() -> Box<dyn crate::common::KernelState> {
    let mut generation = vec![0u32; SLOTS];
    let mut value = vec![0u64; SLOTS];
    let mut free_list = vec![0u32; SLOTS];
    let mut free_top = 0u32;
    let used = 0u32;
    for i in 0..SLOTS {
        generation[i] = if i & 1 == 1 { 1 } else { 0 };
        if i & 1 == 1 {
            value[i] = mix64(i as u64) ^ 0x9e37;
        } else {
            free_list[free_top as usize] = i as u32;
            free_top += 1;
        }
    }
    let base_used = used;
    Box::new(SlotState {
        base_generation: generation.clone(),
        base_value: value.clone(),
        generation,
        value,
        free_list,
        free_top,
        used,
        base_used,
    })
}

#[inline]
fn key_of(slot: u32, gen: u32) -> u64 {
    ((slot as u64) << 32) | gen as u64
}

#[inline]
fn sm_get(m: &SlotState, key: u64) -> u64 {
    let slot = (key >> 32) as u32;
    let gen = key as u32;
    if slot as usize >= SLOTS || m.generation[slot as usize] != gen {
        return 0;
    }
    m.value[slot as usize]
}

fn sm_insert(m: &mut SlotState, value: u64) -> u64 {
    let slot: u32;
    if m.free_top > 0 {
        m.free_top -= 1;
        slot = m.free_list[m.free_top as usize];
    } else if m.used < SLOTS as u32 {
        slot = m.used;
        m.used += 1;
    } else {
        return 0;
    }
    m.generation[slot as usize] = 1;
    m.value[slot as usize] = value;
    key_of(slot, 1)
}

fn sm_remove(m: &mut SlotState, key: u64) {
    let slot = (key >> 32) as u32;
    let gen = key as u32;
    if slot as usize >= SLOTS || m.generation[slot as usize] != gen {
        return;
    }
    m.generation[slot as usize] = gen.wrapping_add(1);
    m.value[slot as usize] = 0;
    if (m.free_top as usize) < SLOTS {
        m.free_list[m.free_top as usize] = slot;
        m.free_top += 1;
    }
}

fn slotmap_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<SlotState>().unwrap();
    s.generation.copy_from_slice(&s.base_generation);
    s.value.copy_from_slice(&s.base_value);
    s.used = s.base_used;
    s.free_top = 0;
    for i in 0..SLOTS {
        if (s.generation[i] & 1) == 0 {
            s.free_list[s.free_top as usize] = i as u32;
            s.free_top += 1;
        }
    }
    let mut rng = crate::common::Rng::new(0xabcdef);
    let mut h = 0u64;
    let mut live = [0u64; 64];
    for _ in 0..OPS {
        let r = rng.next();
        let op = (r & 3) as u32;
        if op < 2 {
            let key = sm_insert(s, r);
            live[(r >> 8) as usize & 63] = key;
            h = hash_add(h, key);
        } else if op == 2 {
            let pick = (r >> 8) as usize & 63;
            sm_remove(s, live[pick]);
            live[pick] = 0;
            h = hash_add(h, 1);
        } else {
            let pick = (r >> 8) as usize & 63;
            h = hash_add(h, sm_get(s, live[pick]));
        }
    }
    let mut live_count = 0u64;
    for i in 0..SLOTS {
        if s.generation[i] & 1 == 1 {
            live_count += 1;
        }
    }
    h = hash_add(h, live_count);
    hash_add(h, key_of(s.used, s.free_top))
}

fn slotmap_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// =============================================================== flood

const FN: usize = 128;
const FCELLS: usize = FN * FN * FN;

struct Flood {
    solid: Vec<u8>,
    queue: Vec<u32>,
    label: Vec<u32>,
}

fn flood_setup() -> Box<dyn crate::common::KernelState> {
    let mut solid = vec![0u8; FCELLS];
    for i in 0..FCELLS {
        solid[i] = ((mix64(i as u64) & 255) < 77) as u8;
    }
    Box::new(Flood {
        solid,
        queue: vec![0u32; FCELLS],
        label: vec![0u32; FCELLS],
    })
}

fn flood_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let f = state.as_any_mut().downcast_mut::<Flood>().unwrap();
    for i in 0..FCELLS {
        f.label[i] = 0;
    }
    let mut h = 0u64;
    let mut next_label = 0u32;
    for seed in 0..FCELLS {
        if f.solid[seed] == 0 || f.label[seed] != 0 {
            continue;
        }
        next_label += 1;
        f.label[seed] = next_label;
        let mut qhead = 0usize;
        let mut qtail = 0usize;
        f.queue[qtail] = seed as u32;
        qtail += 1;
        let mut count = 0u32;
        while qhead < qtail {
            let cell = f.queue[qhead];
            qhead += 1;
            count += 1;
            let z = cell % FN as u32;
            let y = (cell / FN as u32) % FN as u32;
            let x = cell / (FN as u32 * FN as u32);
            let mut nb = [0u32; 6];
            nb[0] = if x > 0 { cell - (FN * FN) as u32 } else { FCELLS as u32 };
            nb[1] = if x + 1 < FN as u32 { cell + (FN * FN) as u32 } else { FCELLS as u32 };
            nb[2] = if y > 0 { cell - FN as u32 } else { FCELLS as u32 };
            nb[3] = if y + 1 < FN as u32 { cell + FN as u32 } else { FCELLS as u32 };
            nb[4] = if z > 0 { cell - 1 } else { FCELLS as u32 };
            nb[5] = if z + 1 < FN as u32 { cell + 1 } else { FCELLS as u32 };
            for k in 0..6 {
                let c = nb[k];
                if (c as usize) < FCELLS && f.solid[c as usize] != 0 && f.label[c as usize] == 0 {
                    f.label[c as usize] = next_label;
                    f.queue[qtail] = c;
                    qtail += 1;
                }
            }
        }
        h = hash_add(h, ((next_label as u64) << 32) | (count as u64 & 0xffff_ffff));
    }
    hash_add(h, next_label as u64)
}

fn flood_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ============================================================== surface

const SURF_N: usize = 128;
const SURF_CELLS: usize = SURF_N * SURF_N * SURF_N;

struct Surface {
    solid: Vec<u8>,
}

fn surface_setup() -> Box<dyn crate::common::KernelState> {
    let mut solid = vec![0u8; SURF_CELLS];
    for i in 0..SURF_CELLS {
        solid[i] = ((mix64(i as u64) & 3) != 0) as u8;
    }
    Box::new(Surface { solid })
}

#[inline]
fn surf_solid(s: &Surface, x: i32, y: i32, z: i32) -> bool {
    if x < 0 || y < 0 || z < 0 || x >= SURF_N as i32 || y >= SURF_N as i32 || z >= SURF_N as i32 {
        return false;
    }
    s.solid[((x as usize) * SURF_N + y as usize) * SURF_N + z as usize] != 0
}

fn surface_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<Surface>().unwrap();
    let mut h = 0u64;
    let mut total = 0u64;
    for x in 0..SURF_N as i32 {
        let mut slice = 0u64;
        for y in 0..SURF_N as i32 {
            for z in 0..SURF_N as i32 {
                if !surf_solid(s, x, y, z) {
                    continue;
                }
                slice += !surf_solid(s, x - 1, y, z) as u64;
                slice += !surf_solid(s, x + 1, y, z) as u64;
                slice += !surf_solid(s, x, y - 1, z) as u64;
                slice += !surf_solid(s, x, y + 1, z) as u64;
                slice += !surf_solid(s, x, y, z - 1) as u64;
                slice += !surf_solid(s, x, y, z + 1) as u64;
            }
        }
        total += slice;
        h = hash_add(h, slice);
    }
    hash_add(h, total)
}

fn surface_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================= mips

const CHUNKS: usize = 512;
const DIM: usize = 32;
const VOXELS: usize = DIM * DIM * DIM;
const ROWS: usize = DIM * DIM;
const MIP_DIM: usize = DIM / 4;
const MIP_WORDS: usize = MIP_DIM * MIP_DIM * MIP_DIM / 64;

struct Mips {
    mat: Vec<u8>,
    rows: Vec<u32>,
    mip: Vec<u64>,
}

fn mips_setup() -> Box<dyn crate::common::KernelState> {
    let mut mat = vec![0u8; CHUNKS * VOXELS];
    for i in 0..CHUNKS * VOXELS {
        mat[i] = ((mix64(i as u64 ^ 0x3ea) & 3) == 0) as u8;
    }
    Box::new(Mips {
        mat,
        rows: vec![0u32; CHUNKS * ROWS],
        mip: vec![0u64; CHUNKS * MIP_WORDS],
    })
}

#[inline]
fn popcount32(mut v: u32) -> u32 {
    v = v - ((v >> 1) & 0x5555_5555);
    v = (v & 0x3333_3333) + ((v >> 2) & 0x3333_3333);
    v = (v + (v >> 4)) & 0x0F0F_0F0F;
    (v.wrapping_mul(0x0101_0101)) >> 24
}

#[inline]
fn popcount64(mut v: u64) -> u32 {
    v = v - ((v >> 1) & 0x5555_5555_5555_5555);
    v = (v & 0x3333_3333_3333_3333) + ((v >> 2) & 0x3333_3333_3333_3333);
    v = (v + (v >> 4)) & 0x0F0F_0F0F_0F0F_0F0F;
    (v.wrapping_mul(0x0101_0101_0101_0101) >> 56) as u32
}

fn mips_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<Mips>().unwrap();
    let mut h = 0u64;
    for c in 0..CHUNKS {
        let mat = &s.mat[c * VOXELS..(c + 1) * VOXELS];
        let rows = &mut s.rows[c * ROWS..(c + 1) * ROWS];
        let mip = &mut s.mip[c * MIP_WORDS..(c + 1) * MIP_WORDS];
        for m in mip.iter_mut() {
            *m = 0;
        }
        for z in 0..DIM {
            for y in 0..DIM {
                let row = &mat[(z * DIM + y) * DIM..(z * DIM + y) * DIM + DIM];
                let mut word = 0u32;
                for x in 0..DIM {
                    word |= ((row[x] != 0) as u32) << x;
                }
                rows[z * DIM + y] = word;
                if word == 0 {
                    continue;
                }
                for bx in 0..MIP_DIM {
                    if ((word >> (bx * 4)) & 0xf) == 0 {
                        continue;
                    }
                    let bit = ((z / 4) * MIP_DIM + (y / 4)) * MIP_DIM + bx;
                    mip[bit >> 6] |= 1u64 << (bit & 63);
                }
            }
        }
        let mut solid = 0u32;
        let mut blocks = 0u32;
        for i in 0..ROWS {
            solid += popcount32(rows[i]);
        }
        for i in 0..MIP_WORDS {
            blocks += popcount64(mip[i]);
        }
        h = hash_add(h, ((solid as u64) << 32) | blocks as u64);
    }
    h
}

fn mips_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================= mass

const MBODIES: usize = 128;

struct Mass {
    occ: Vec<u8>,
}

fn mass_setup() -> Box<dyn crate::common::KernelState> {
    let mut occ = vec![0u8; MBODIES * VOXELS];
    for i in 0..MBODIES * VOXELS {
        occ[i] = ((mix64(i as u64 ^ 0x51f) & 7) < 3) as u8;
    }
    Box::new(Mass { occ })
}

fn mass_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<Mass>().unwrap();
    let mut h = 0u64;
    for b in 0..MBODIES {
        let occ = &s.occ[b * VOXELS..(b + 1) * VOXELS];
        let mut mass = 0.0f64;
        let mut cx = 0.0f64;
        let mut cy = 0.0f64;
        let mut cz = 0.0f64;
        let mut ixx = 0.0f64;
        let mut iyy = 0.0f64;
        let mut izz = 0.0f64;
        for z in 0..DIM {
            for y in 0..DIM {
                for x in 0..DIM {
                    if occ[(z * DIM + y) * DIM + x] == 0 {
                        continue;
                    }
                    let px = x as f64 + 0.5;
                    let py = y as f64 + 0.5;
                    let pz = z as f64 + 0.5;
                    mass += 1.0;
                    cx += px;
                    cy += py;
                    cz += pz;
                    ixx += py * py + pz * pz;
                    iyy += px * px + pz * pz;
                    izz += px * px + py * py;
                }
            }
        }
        let (comx, comy, comz) = if mass > 0.0 {
            (cx / mass, cy / mass, cz / mass)
        } else {
            (0.0, 0.0, 0.0)
        };
        h = hash_add(h, f64_of_u64(mass));
        h = hash_add(h, f64_bits(comx));
        h = hash_add(h, f64_bits(comy));
        h = hash_add(h, f64_bits(comz));
        h = hash_add(h, f64_bits(ixx));
        h = hash_add(h, f64_bits(iyy));
        h = hash_add(h, f64_bits(izz));
    }
    h
}

#[inline]
fn f64_of_u64(v: f64) -> u64 {
    v as u64
}

fn mass_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// =============================================================== islands

const IBODIES: usize = 65536;
const ICONTACTS: usize = 524288;

struct Islands {
    parent: Vec<u32>,
    pair: Vec<u32>,
    size: Vec<u32>,
}

fn islands_setup() -> Box<dyn crate::common::KernelState> {
    let mut pair = vec![0u32; ICONTACTS * 2];
    for i in 0..ICONTACTS {
        let h = mix64(i as u64 ^ 0x15a11);
        pair[i * 2] = (h & (IBODIES as u64 - 1)) as u32;
        pair[i * 2 + 1] = ((h >> 32) & (IBODIES as u64 - 1)) as u32;
    }
    Box::new(Islands {
        parent: vec![0u32; IBODIES],
        pair,
        size: vec![0u32; IBODIES],
    })
}

#[inline]
fn is_find(parent: &mut [u32], mut x: u32) -> u32 {
    while parent[x as usize] != x {
        parent[x as usize] = parent[parent[x as usize] as usize];
        x = parent[x as usize];
    }
    x
}

fn islands_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<Islands>().unwrap();
    for i in 0..IBODIES {
        s.parent[i] = i as u32;
    }
    for c in 0..ICONTACTS {
        let a = s.pair[c * 2];
        let b = s.pair[c * 2 + 1];
        let ra = is_find(&mut s.parent, a);
        let rb = is_find(&mut s.parent, b);
        if ra == rb {
            continue;
        }
        if ra < rb {
            s.parent[rb as usize] = ra;
        } else {
            s.parent[ra as usize] = rb;
        }
    }
    for i in 0..IBODIES {
        s.size[i] = 0;
    }
    for i in 0..IBODIES {
        let r = is_find(&mut s.parent, i as u32);
        s.size[r as usize] += 1;
    }
    let mut h = 0u64;
    let mut labeled = 0u64;
    for i in 0..IBODIES {
        if s.size[i] != 0 {
            h = hash_add(h, ((i as u64) << 32) | s.size[i] as u64);
            labeled += 1;
        }
    }
    hash_add(h, labeled)
}

fn islands_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================ colour

const MAX_COLOURS: usize = 16;
const CBODIES: usize = 65536;
const CCONTACTS: usize = 524288;

struct Colour {
    pair: Vec<u32>,
    inc_start: Vec<u32>,
    inc: Vec<u32>,
    colour: Vec<u32>,
}

fn colour_setup() -> Box<dyn crate::common::KernelState> {
    let mut pair = vec![0u32; CCONTACTS * 2];
    for i in 0..CCONTACTS {
        let h = mix64(i as u64 ^ 0xc0f1e);
        pair[i * 2] = (h & (CBODIES as u64 - 1)) as u32;
        pair[i * 2 + 1] = ((h >> 32) & (CBODIES as u64 - 1)) as u32;
    }
    let mut inc_start = vec![0u32; CBODIES + 1];
    for c in 0..CCONTACTS {
        inc_start[pair[c * 2] as usize + 1] += 1;
        inc_start[pair[c * 2 + 1] as usize + 1] += 1;
    }
    for i in 1..=CBODIES {
        inc_start[i] += inc_start[i - 1];
    }
    let mut fill = vec![0u32; CBODIES];
    for i in 0..CBODIES {
        fill[i] = inc_start[i];
    }
    let mut inc = vec![0u32; CCONTACTS * 2];
    for c in 0..CCONTACTS {
        let a = pair[c * 2];
        let b = pair[c * 2 + 1];
        inc[fill[a as usize] as usize] = b;
        fill[a as usize] += 1;
        inc[fill[b as usize] as usize] = a;
        fill[b as usize] += 1;
    }
    Box::new(Colour {
        pair,
        inc_start,
        inc,
        colour: vec![0u32; CBODIES],
    })
}

fn colour_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<Colour>().unwrap();
    for i in 0..CBODIES {
        s.colour[i] = u32::MAX;
    }
    let mut h = 0u64;
    for b in 0..CBODIES {
        let mut used = 0u32;
        for e in s.inc_start[b] as usize..s.inc_start[b + 1] as usize {
            let nb = s.inc[e];
            let c = s.colour[nb as usize];
            if c != u32::MAX && c < 32 {
                used |= 1u32 << c;
            }
        }
        let mut c = 0u32;
        while (used & (1u32 << c)) != 0 {
            c += 1;
        }
        s.colour[b] = c;
        if c as usize >= MAX_COLOURS {
            h = hash_add(h, 0x8000_0000u64 | b as u64);
        }
    }
    let mut counts = [0u32; MAX_COLOURS];
    for b in 0..CBODIES {
        let c = s.colour[b] as usize;
        if c < MAX_COLOURS {
            counts[c] += 1;
        }
    }
    for i in 0..MAX_COLOURS {
        h = hash_add(h, ((i as u64) << 32) | counts[i] as u64);
    }
    h
}

fn colour_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ============================================================== chunkmap

const MSLOTS: usize = 1 << 20;
const INSERTS: usize = 200_000;
const LOOKUPS: usize = 2_000_000;
const TOMB: u64 = u64::MAX;
const EMPTY: u64 = 0;

struct ChunkMap {
    key: Vec<u64>,
    val: Vec<u32>,
    insert_keys: Vec<u64>,
}

fn chunkmap_setup() -> Box<dyn crate::common::KernelState> {
    let mut insert_keys = vec![0u64; INSERTS];
    for i in 0..INSERTS {
        insert_keys[i] = mix64(i as u64 ^ 0xa11ce) | (1u64 << 63);
    }
    Box::new(ChunkMap {
        key: vec![EMPTY; MSLOTS],
        val: vec![0u32; MSLOTS],
        insert_keys,
    })
}

#[inline]
fn slot_of(key: u64) -> u32 {
    (key & (MSLOTS as u64 - 1)) as u32
}

fn chunkmap_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let m = state.as_any_mut().downcast_mut::<ChunkMap>().unwrap();
    for i in 0..MSLOTS {
        m.key[i] = EMPTY;
    }
    let mut h = 0u64;
    for i in 0..INSERTS {
        let key = m.insert_keys[i];
        let mut slot = slot_of(key);
        while m.key[slot as usize] != EMPTY && m.key[slot as usize] != key {
            slot = (slot + 1) & (MSLOTS as u32 - 1);
        }
        m.key[slot as usize] = key;
        m.val[slot as usize] = i as u32;
    }
    let mut hits = 0u32;
    let mut misses = 0u32;
    for i in 0..LOOKUPS {
        let probe = if i & 1 == 0 {
            m.insert_keys[(i >> 1) % INSERTS]
        } else {
            mix64(i as u64 ^ 0x10101) | (1u64 << 63)
        };
        let mut slot = slot_of(probe);
        let mut probes = 0u32;
        while m.key[slot as usize] != EMPTY && (probes as usize) < MSLOTS {
            if m.key[slot as usize] == probe {
                break;
            }
            slot = (slot + 1) & (MSLOTS as u32 - 1);
            probes += 1;
        }
        if (probes as usize) < MSLOTS && m.key[slot as usize] == probe {
            hits += 1;
            if hits & 4095 == 0 {
                h = hash_add(h, m.val[slot as usize] as u64);
            }
        } else {
            misses += 1;
        }
    }
    h = hash_add(h, ((hits as u64) << 32) | misses as u64);
    for i in 0..5u32 {
        h = hash_add(h, m.key[(i * (MSLOTS as u32 / 5)) as usize % MSLOTS]);
    }
    h
}

fn chunkmap_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// =============================================================== registry

fn dda_teardown_box(state: Box<dyn crate::common::KernelState>) { drop(state); }

pub const KERNELS: &[(&str, Kernel)] = &[
    ("dda", Kernel { setup: dda_setup, run: dda_run, teardown: dda_teardown_box }),
    ("sort", Kernel { setup: sort_setup, run: sort_run, teardown: sort_teardown }),
    ("slotmap", Kernel { setup: slotmap_setup, run: slotmap_run, teardown: slotmap_teardown }),
    ("flood", Kernel { setup: flood_setup, run: flood_run, teardown: flood_teardown }),
    ("surface", Kernel { setup: surface_setup, run: surface_run, teardown: surface_teardown }),
    ("mips", Kernel { setup: mips_setup, run: mips_run, teardown: mips_teardown }),
    ("mass", Kernel { setup: mass_setup, run: mass_run, teardown: mass_teardown }),
    ("islands", Kernel { setup: islands_setup, run: islands_run, teardown: islands_teardown }),
    ("colour", Kernel { setup: colour_setup, run: colour_run, teardown: colour_teardown }),
    ("chunkmap", Kernel { setup: chunkmap_setup, run: chunkmap_run, teardown: chunkmap_teardown }),
];
