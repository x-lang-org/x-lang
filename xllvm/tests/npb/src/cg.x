// NAS Parallel Benchmarks 3.3 (serial) -- CG, class S.
// Port of NPB3.3-SER/CG/cg.f (NASA; permission granted for any use with
// reference to NPB 3.3).  Class S: na = 1400, nonzer = 7, niter = 15,
// shift = 10, rcond = 0.1.  The sparse matrix is generated with the
// reference makea/sparse/sprnvc/vecset and the inverse power method uses
// the reference conj_grad (25 CG iterations per call).
let cg_na = 1400
let cg_shift = 10.0
let cg_rcond = 0.1
let cg_a = array_filled_double(89600, 0.0)
let cg_colidx = array_filled_int(89600, 0)
let cg_rowstr = array_filled_int(1401, 0)
let cg_x = array_filled_double(1402, 0.0)
let cg_z = array_filled_double(1402, 0.0)
let cg_p = array_filled_double(1402, 0.0)
let cg_q = array_filled_double(1402, 0.0)
let cg_r = array_filled_double(1402, 0.0)
let cg_iv = array_filled_int(1400, 0)
let cg_arow = array_filled_int(1400, 0)
let cg_acol = array_filled_int(11200, 0)
let cg_aelt = array_filled_double(11200, 0.0)
let cg_vc = array_filled_double(8, 0.0)
let cg_ivc = array_filled_int(8, 0)
let cg_nzloc = array_filled_int(1400, 0)
let mutable cg_r23 = 1.0
let mutable cg_r46 = 1.0
let mutable cg_t23 = 1.0
let mutable cg_t46 = 1.0
let mutable cg_seed = 0.0
let mutable cg_amult = 0.0

function cg_init_consts() -> unit {
    let mutable i = 0
    while i < 23 {
        cg_r23 = 0.5 * cg_r23
        cg_t23 = 2.0 * cg_t23
        i = i + 1
    }
    i = 0
    while i < 46 {
        cg_r46 = 0.5 * cg_r46
        cg_t46 = 2.0 * cg_t46
        i = i + 1
    }
    return
}

// NPB randlc (double-precision portable LCG, mod 2^46).
function cg_randlc() -> Float {
    let t1a = cg_r23 * cg_amult
    let j1 = t1a as integer
    let a1 = j1 as Float
    let a2 = cg_amult - cg_t23 * a1
    let t1x = cg_r23 * cg_seed
    let jx = t1x as integer
    let x1 = jx as Float
    let x2 = cg_seed - cg_t23 * x1
    let t1 = a1 * x2 + a2 * x1
    let j2 = (cg_r23 * t1) as integer
    let t2 = j2 as Float
    let z = t1 - cg_t23 * t2
    let t3 = cg_t23 * z + a2 * x2
    let j3 = (cg_r46 * t3) as integer
    let t4 = j3 as Float
    cg_seed = t3 - cg_t46 * t4
    return cg_r46 * cg_seed
}

function cg_icnvrt(x: Float, ipwr2: integer) -> integer {
    return (ipwr2 as Float * x) as integer
}

// Generate a sparse n-vector (cg_vc, cg_ivc) with nz nonzeros.
function cg_sprnvc(nz: integer, nn1: integer) -> integer {
    let mutable nzv = 0
    while true {
        if nzv >= nz { break }
        let vecelt = cg_randlc()
        let vecloc = cg_randlc()
        let i = cg_icnvrt(vecloc, nn1) + 1
        let mutable accept = 1
        if i > cg_na { accept = 0 }
        if accept == 1 {
            let mutable ii = 0
            while ii < nzv {
                if cg_ivc[ii] == i { accept = 0 }
                ii = ii + 1
            }
        }
        if accept == 1 {
            cg_vc[nzv] = vecelt
            cg_ivc[nzv] = i
            nzv = nzv + 1
        }
    }
    return nzv
}

// Set the i-th element of the sparse vector to val, appending if absent.
function cg_vecset(nzv0: integer, i: integer) -> integer {
    let mutable nzv = nzv0
    let mutable found = 0
    let mutable k = 0
    while k < nzv {
        if cg_ivc[k] == i {
            cg_vc[k] = 0.5
            found = 1
        }
        k = k + 1
    }
    if found == 0 {
        cg_vc[nzv] = 0.5
        cg_ivc[nzv] = i
        nzv = nzv + 1
    }
    return nzv
}

function cg_makea() -> unit {
    let nn1 = 2048
    let mutable i = 0
    while i < cg_na {
        let nzv0 = cg_sprnvc(7, nn1)
        let nzv = cg_vecset(nzv0, i + 1)
        cg_arow[i] = nzv
        let mutable e = 0
        while e < nzv {
            cg_acol[i * 8 + e] = cg_ivc[e]
            cg_aelt[i * 8 + e] = cg_vc[e]
            e = e + 1
        }
        i = i + 1
    }
    cg_sparse()
    return
}

function cg_sparse() -> unit {
    let n = cg_na
    let mutable j = 0
    while j <= n {
        cg_rowstr[j] = 0
        j = j + 1
    }
    let mutable i = 0
    while i < n {
        let mutable e = 0
        while e < cg_arow[i] {
            let row1 = cg_acol[i * 8 + e]
            cg_rowstr[row1] = cg_rowstr[row1] + cg_arow[i]
            e = e + 1
        }
        i = i + 1
    }
    cg_rowstr[0] = 0
    j = 1
    while j <= n {
        cg_rowstr[j] = cg_rowstr[j] + cg_rowstr[j - 1]
        j = j + 1
    }
    j = 0
    while j < n {
        let mutable k = cg_rowstr[j]
        while k < cg_rowstr[j + 1] {
            cg_a[k] = 0.0
            cg_colidx[k] = 0
            k = k + 1
        }
        cg_nzloc[j] = 0
        j = j + 1
    }
    let mutable size = 1.0
    let ratio = pow(cg_rcond, 1.0 / (n as Float))
    i = 0
    while i < n {
        let mutable nza = 0
        while nza < cg_arow[i] {
            let j1 = cg_acol[i * 8 + nza]
            let r = j1 - 1
            let scale = size * cg_aelt[i * 8 + nza]
            let mutable nzrow = 0
            while nzrow < cg_arow[i] {
                let jcol = cg_acol[i * 8 + nzrow]
                let mutable va = cg_aelt[i * 8 + nzrow] * scale
                if jcol == j1 && j1 == i + 1 {
                    va = va + cg_rcond - cg_shift
                }
                let start = cg_rowstr[r]
                let endp = cg_rowstr[r + 1]
                let mutable k = start
                let mutable done = 0
                while k < endp && done == 0 {
                    if cg_colidx[k] > jcol {
                        let mutable kk = endp - 2
                        while kk >= k {
                            if cg_colidx[kk] > 0 {
                                cg_a[kk + 1] = cg_a[kk]
                                cg_colidx[kk + 1] = cg_colidx[kk]
                            }
                            kk = kk - 1
                        }
                        cg_colidx[k] = jcol
                        cg_a[k] = 0.0
                        cg_a[k] = cg_a[k] + va
                        done = 1
                    } else if cg_colidx[k] == 0 {
                        cg_colidx[k] = jcol
                        cg_a[k] = cg_a[k] + va
                        done = 1
                    } else if cg_colidx[k] == jcol {
                        cg_nzloc[r] = cg_nzloc[r] + 1
                        cg_a[k] = cg_a[k] + va
                        done = 1
                    }
                    k = k + 1
                }
                nzrow = nzrow + 1
            }
            nza = nza + 1
        }
        size = size * ratio
        i = i + 1
    }
    j = 1
    while j < n {
        cg_nzloc[j] = cg_nzloc[j] + cg_nzloc[j - 1]
        j = j + 1
    }
    j = 0
    while j < n {
        let mutable dest = cg_rowstr[j]
        if j > 0 {
            dest = cg_rowstr[j] - cg_nzloc[j - 1]
        }
        let dest_end = cg_rowstr[j + 1] - cg_nzloc[j] - 1
        let orig = cg_rowstr[j]
        let mutable k = dest
        let mutable src = orig
        while k <= dest_end {
            cg_a[k] = cg_a[src]
            cg_colidx[k] = cg_colidx[src]
            src = src + 1
            k = k + 1
        }
        j = j + 1
    }
    j = 1
    while j <= n {
        cg_rowstr[j] = cg_rowstr[j] - cg_nzloc[j - 1]
        j = j + 1
    }
    return
}

function cg_conj_grad() -> Float {
    let n = cg_na
    let mutable rho = 0.0
    let mutable j = 0
    while j < n {
        cg_q[j] = 0.0
        cg_z[j] = 0.0
        cg_r[j] = cg_x[j]
        cg_p[j] = cg_r[j]
        j = j + 1
    }
    j = 0
    while j < n {
        rho = rho + cg_r[j] * cg_r[j]
        j = j + 1
    }
    let mutable cgit = 0
    while cgit < 25 {
        j = 0
        while j < n {
            let mutable sum = 0.0
            let mutable k = cg_rowstr[j]
            while k < cg_rowstr[j + 1] {
                sum = sum + cg_a[k] * cg_p[cg_colidx[k] - 1]
                k = k + 1
            }
            cg_q[j] = sum
            j = j + 1
        }
        let mutable d = 0.0
        j = 0
        while j < n {
            d = d + cg_p[j] * cg_q[j]
            j = j + 1
        }
        let alpha = rho / d
        let rho0 = rho
        rho = 0.0
        j = 0
        while j < n {
            cg_z[j] = cg_z[j] + alpha * cg_p[j]
            cg_r[j] = cg_r[j] - alpha * cg_q[j]
            j = j + 1
        }
        j = 0
        while j < n {
            rho = rho + cg_r[j] * cg_r[j]
            j = j + 1
        }
        let beta = rho / rho0
        j = 0
        while j < n {
            cg_p[j] = cg_r[j] + beta * cg_p[j]
            j = j + 1
        }
        cgit = cgit + 1
    }
    let mutable sum = 0.0
    j = 0
    while j < n {
        let mutable d = 0.0
        let mutable k = cg_rowstr[j]
        while k < cg_rowstr[j + 1] {
            d = d + cg_a[k] * cg_z[cg_colidx[k] - 1]
            k = k + 1
        }
        cg_r[j] = d
        j = j + 1
    }
    j = 0
    while j < n {
        let d = cg_x[j] - cg_r[j]
        sum = sum + d * d
        j = j + 1
    }
    return sqrt(sum)
}

function main() -> integer {
    let n = cg_na
    cg_init_consts()
    cg_seed = 314159265.0
    cg_amult = 1220703125.0
    let ignored = cg_randlc()
    cg_makea()
    let mutable i = 0
    while i <= n {
        cg_x[i] = 1.0
        i = i + 1
    }
    i = 0
    while i < n {
        cg_q[i] = 0.0
        cg_z[i] = 0.0
        cg_r[i] = 0.0
        cg_p[i] = 0.0
        i = i + 1
    }
    // Untimed initialization iteration.
    let ignored_norm = cg_conj_grad()
    let mutable norm_temp1 = 0.0
    let mutable norm_temp2 = 0.0
    i = 0
    while i < n {
        norm_temp1 = norm_temp1 + cg_x[i] * cg_z[i]
        norm_temp2 = norm_temp2 + cg_z[i] * cg_z[i]
        i = i + 1
    }
    norm_temp2 = 1.0 / sqrt(norm_temp2)
    i = 0
    while i < n {
        cg_x[i] = norm_temp2 * cg_z[i]
        i = i + 1
    }
    // Main inverse-power iteration loop.
    i = 0
    while i <= n {
        cg_x[i] = 1.0
        i = i + 1
    }
    let mutable zeta = 0.0
    let mutable it = 1
    while it <= 15 {
        let rnorm = cg_conj_grad()
        norm_temp1 = 0.0
        norm_temp2 = 0.0
        i = 0
        while i < n {
            norm_temp1 = norm_temp1 + cg_x[i] * cg_z[i]
            norm_temp2 = norm_temp2 + cg_z[i] * cg_z[i]
            i = i + 1
        }
        norm_temp2 = 1.0 / sqrt(norm_temp2)
        zeta = cg_shift + 1.0 / norm_temp1
        i = 0
        while i < n {
            cg_x[i] = norm_temp2 * cg_z[i]
            i = i + 1
        }
        it = it + 1
    }
    let zeta_verify = 8.5971775078648
    let err = fabs(zeta - zeta_verify) / zeta_verify
    println("CG Benchmark Results:")
    println("Zeta is " + format_float(zeta, 13))
    println("Error is " + format_float(err, 13))
    if err <= 0.0000000001 {
        println("Verification = SUCCESSFUL")
    } else {
        println("Verification = UNSUCCESSFUL")
    }
    return 0
}
