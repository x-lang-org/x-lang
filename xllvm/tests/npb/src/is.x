// NAS Parallel Benchmarks 3.3 (serial) -- IS, class S.
// Port of NPB3.3-SER/IS/is.c (NASA; permission granted for any use with
// reference to NPB 3.3).  Class S: 2^16 keys, 2^11 distinct key values,
// 10 ranked iterations with bucket sort and NPB's partial/full verify.
let is_keys = array_filled_int(65536, 0)
let is_keys2 = array_filled_int(65536, 0)
let is_rank_buf = array_filled_int(2048, 0)
let is_bucket_size = array_filled_int(512, 0)
let is_bucket_ptr = array_filled_int(512, 0)
let is_partial = array_filled_int(5, 0)
let mutable is_passed = 0
let mutable is_r23 = 1.0
let mutable is_r46 = 1.0
let mutable is_t23 = 1.0
let mutable is_t46 = 1.0
let mutable is_x = 0.0
let mutable is_a = 0.0

function is_init_consts() -> unit {
    let mutable i = 0
    while i < 23 {
        is_r23 = 0.5 * is_r23
        is_t23 = 2.0 * is_t23
        i = i + 1
    }
    i = 0
    while i < 46 {
        is_r46 = 0.5 * is_r46
        is_t46 = 2.0 * is_t46
        i = i + 1
    }
    return
}

// NPB randlc (double-precision portable LCG, mod 2^46).  Returns the
// normalized value and leaves the new seed in is_x.
function is_randlc() -> Float {
    let t1a = is_r23 * is_a
    let j1 = t1a as integer
    let a1 = j1 as Float
    let a2 = is_a - is_t23 * a1
    let t1x = is_r23 * is_x
    let jx = t1x as integer
    let x1 = jx as Float
    let x2 = is_x - is_t23 * x1
    let t1 = a1 * x2 + a2 * x1
    let j2 = (is_r23 * t1) as integer
    let t2 = j2 as Float
    let z = t1 - is_t23 * t2
    let t3 = is_t23 * z + a2 * x2
    let j3 = (is_r46 * t3) as integer
    let t4 = j3 as Float
    is_x = t3 - is_t46 * t4
    return is_r46 * is_x
}

function is_create_seq() -> unit {
    is_x = 314159265.0
    is_a = 1220703125.0
    let k = 512
    let kf = k as Float
    let mutable i = 0
    while i < 65536 {
        let mutable x = is_randlc()
        x = x + is_randlc()
        x = x + is_randlc()
        x = x + is_randlc()
        is_keys[i] = (kf * x) as integer
        i = i + 1
    }
    return
}

function is_rank(iteration: integer) -> unit {
    let shift = 2
    is_keys[iteration] = iteration
    is_keys[iteration + 10] = 2048 - iteration
    let mutable i = 0
    while i < 5 {
        is_partial[i] = is_keys[is_test_index(i)]
        i = i + 1
    }
    i = 0
    while i < 512 {
        is_bucket_size[i] = 0
        i = i + 1
    }
    i = 0
    while i < 65536 {
        let b = is_keys[i] >> shift
        is_bucket_size[b] = is_bucket_size[b] + 1
        i = i + 1
    }
    is_bucket_ptr[0] = 0
    i = 1
    while i < 512 {
        is_bucket_ptr[i] = is_bucket_ptr[i - 1] + is_bucket_size[i - 1]
        i = i + 1
    }
    i = 0
    while i < 65536 {
        let key = is_keys[i]
        let b = key >> shift
        let pos = is_bucket_ptr[b]
        is_keys2[pos] = key
        is_bucket_ptr[b] = pos + 1
        i = i + 1
    }
    i = 0
    while i < 2048 {
        is_rank_buf[i] = 0
        i = i + 1
    }
    i = 0
    while i < 65536 {
        let key = is_keys2[i]
        is_rank_buf[key] = is_rank_buf[key] + 1
        i = i + 1
    }
    i = 0
    while i < 2047 {
        is_rank_buf[i + 1] = is_rank_buf[i + 1] + is_rank_buf[i]
        i = i + 1
    }
    i = 0
    while i < 5 {
        let k = is_partial[i]
        if 0 < k && k <= 65535 {
            let key_rank = is_rank_buf[k - 1]
            let mutable ok = 0
            if i <= 2 {
                if key_rank == is_test_rank(i) + iteration { ok = 1 }
            } else {
                if key_rank == is_test_rank(i) - iteration { ok = 1 }
            }
            if ok == 1 {
                is_passed = is_passed + 1
            }
        }
        i = i + 1
    }
    return
}

function is_test_index(i: integer) -> integer {
    if i == 0 { return 48427 }
    if i == 1 { return 17148 }
    if i == 2 { return 23627 }
    if i == 3 { return 62548 }
    return 4431
}

function is_test_rank(i: integer) -> integer {
    if i == 0 { return 0 }
    if i == 1 { return 18 }
    if i == 2 { return 346 }
    if i == 3 { return 64917 }
    return 65463
}

function is_full_verify() -> integer {
    let mutable i = 0
    while i < 65536 {
        let key = is_keys2[i]
        is_rank_buf[key] = is_rank_buf[key] - 1
        is_keys[is_rank_buf[key]] = key
        i = i + 1
    }
    let mutable bad = 0
    i = 1
    while i < 65536 {
        if is_keys[i - 1] > is_keys[i] { bad = bad + 1 }
        i = i + 1
    }
    return bad
}

function main() -> integer {
    is_init_consts()
    is_create_seq()
    is_rank(1)
    is_passed = 0
    let mutable iteration = 1
    while iteration <= 10 {
        is_rank(iteration)
        iteration = iteration + 1
    }
    let bad = is_full_verify()
    let mutable passed = 0
    if bad == 0 { passed = 1 }
    let total = is_passed + passed
    println("IS Benchmark Results:")
    println("Size: 65536 (class S)")
    println("Iterations: 10")
    println("Number of keys out of sort: " + to_string(bad))
    if total == 51 {
        println("Verification = SUCCESSFUL")
    } else {
        println("Verification = UNSUCCESSFUL")
    }
    return 0
}
