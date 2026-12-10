// NAS Parallel Benchmarks 3.3 (serial) -- LU, class S.
// Port of NPB3.3-SER/LU (lu.f, read_input.f, domain.f, setcoeff.f,
// setbv.f, setiv.f, erhs.f, rhs.f, jacld.f, blts.f, jacu.f, buts.f,
// l2norm.f, ssor.f, error.f, pintgr.f, exact.f, verify.f).
// 12x12x12 grid, 50 SSOR iterations, dt = 0.5, omega = 1.2.
//
// Flat-array layout follows Fortran column-major order; i, j, k are the
// Fortran 1-based indices:
//   u/rsd/frct(m,i,j,k) at (m-1) + 5*(i-1) + 65*(j-1) + 845*(k-1)
//                                                              (5x13x13x12)
//   qs/rho_i(i,j,k)     at (i-1) + 13*(j-1) + 169*(k-1)        (13x13x12)
//   a/b/c/d(m,n,i,j)    at (m-1) + 5*(n-1) + 25*(i-1) + 325*(j-1)
//                                                              (5x5x13x12)
//   flux(m,i)           at (m-1) + 5*(i-1)                     (5x12)
//   ce(m,n)             at (m-1)*13 + (n-1)                    (5x13)
//   tv(m,i,j)  (buts)   at (m-1) + 5*(i-1) + 65*(j-1)          (5x13x12)
//   utmp(m,k)           at (m-1) + 6*(k-1)                     (6x12)
//   rtmp(m,k)           at (m-1) + 5*(k-1)                     (5x12)
//   phi1/phi2(i,j)      at i + 14*j                            (14x14)

// ---------------- fields ----------------
let lu_u = array_filled_double(10140, 0.0)
let lu_rsd = array_filled_double(10140, 0.0)
let lu_frct = array_filled_double(10140, 0.0)
let lu_qs = array_filled_double(2028, 0.0)
let lu_rho_i = array_filled_double(2028, 0.0)

// ---------------- Jacobian blocks ----------------
let lu_a = array_filled_double(3900, 0.0)
let lu_b = array_filled_double(3900, 0.0)
let lu_c = array_filled_double(3900, 0.0)
let lu_d = array_filled_double(3900, 0.0)

// ---------------- 1-D work arrays ----------------
let lu_flux = array_filled_double(60, 0.0)
let lu_utmp = array_filled_double(72, 0.0)
let lu_rtmp = array_filled_double(60, 0.0)
let lu_tmat = array_filled_double(25, 0.0)
let lu_tv = array_filled_double(5, 0.0)
let lu_tvb = array_filled_double(780, 0.0)
let lu_dtmp = array_filled_double(5, 0.0)
let lu_ue = array_filled_double(30, 0.0)
let lu_phi1 = array_filled_double(256, 0.0)
let lu_phi2 = array_filled_double(256, 0.0)

// ---------------- exact-solution coefficients and norms ----------------
let lu_ce = array_filled_double(65, 0.0)
let lu_rsdnm = array_filled_double(5, 0.0)
let lu_errnm = array_filled_double(5, 0.0)

// ---------------- constants ----------------
let lu_dt = 0.5
let lu_omega = 1.2
let lu_c1 = 1.4
let lu_c2 = 0.4
let lu_c3 = 0.1
let lu_c4 = 1.0
let lu_c5 = 1.4
let lu_dssp = 0.25
let lu_dxi = 0.0
let lu_deta = 0.0
let lu_dzeta = 0.0
let lu_tx1 = 0.0
let lu_tx2 = 0.0
let lu_tx3 = 0.0
let lu_ty1 = 0.0
let lu_ty2 = 0.0
let lu_ty3 = 0.0
let lu_tz1 = 0.0
let lu_tz2 = 0.0
let lu_tz3 = 0.0
let lu_frc = 0.0

// ---------------------------------------------------------------------
// setcoeff: mesh coefficients, dissipation, exact-solution coefficients.
// ---------------------------------------------------------------------
function lu_setcoeff() -> unit {
    lu_dxi = 1.0 / 11.0
    lu_deta = 1.0 / 11.0
    lu_dzeta = 1.0 / 11.0

    lu_tx1 = 1.0 / (lu_dxi * lu_dxi)
    lu_tx2 = 1.0 / (2.0 * lu_dxi)
    lu_tx3 = 1.0 / lu_dxi
    lu_ty1 = 1.0 / (lu_deta * lu_deta)
    lu_ty2 = 1.0 / (2.0 * lu_deta)
    lu_ty3 = 1.0 / lu_deta
    lu_tz1 = 1.0 / (lu_dzeta * lu_dzeta)
    lu_tz2 = 1.0 / (2.0 * lu_dzeta)
    lu_tz3 = 1.0 / lu_dzeta

    let ce = lu_ce

    ce[0] = 2.0
    ce[1] = 0.0
    ce[2] = 0.0
    ce[3] = 4.0
    ce[4] = 5.0
    ce[5] = 3.0
    ce[6] = 5.0e-1
    ce[7] = 2.0e-2
    ce[8] = 1.0e-2
    ce[9] = 3.0e-2
    ce[10] = 5.0e-1
    ce[11] = 4.0e-1
    ce[12] = 3.0e-1

    ce[13] = 1.0
    ce[14] = 0.0
    ce[15] = 0.0
    ce[16] = 0.0
    ce[17] = 1.0
    ce[18] = 2.0
    ce[19] = 3.0
    ce[20] = 1.0e-2
    ce[21] = 3.0e-2
    ce[22] = 2.0e-2
    ce[23] = 4.0e-1
    ce[24] = 3.0e-1
    ce[25] = 5.0e-1

    ce[26] = 2.0
    ce[27] = 2.0
    ce[28] = 0.0
    ce[29] = 0.0
    ce[30] = 0.0
    ce[31] = 2.0
    ce[32] = 3.0
    ce[33] = 4.0e-2
    ce[34] = 3.0e-2
    ce[35] = 5.0e-2
    ce[36] = 3.0e-1
    ce[37] = 5.0e-1
    ce[38] = 4.0e-1

    ce[39] = 2.0
    ce[40] = 2.0
    ce[41] = 0.0
    ce[42] = 0.0
    ce[43] = 0.0
    ce[44] = 2.0
    ce[45] = 3.0
    ce[46] = 3.0e-2
    ce[47] = 5.0e-2
    ce[48] = 4.0e-2
    ce[49] = 2.0e-1
    ce[50] = 1.0e-1
    ce[51] = 3.0e-1

    ce[52] = 5.0
    ce[53] = 4.0
    ce[54] = 3.0
    ce[55] = 2.0
    ce[56] = 1.0e-1
    ce[57] = 4.0e-1
    ce[58] = 3.0e-1
    ce[59] = 5.0e-2
    ce[60] = 4.0e-2
    ce[61] = 3.0e-2
    ce[62] = 1.0e-1
    ce[63] = 3.0e-1
    ce[64] = 2.0e-1
}

// ---------------------------------------------------------------------
// exact: exact solution at (i,j,k) into lu_dtmp(1..5).
// ---------------------------------------------------------------------
function lu_exact(i: integer, j: integer, k: integer) -> unit {
    let xi = ((i - 1) as Float) / 11.0
    let eta = ((j - 1) as Float) / 11.0
    let zeta = ((k - 1) as Float) / 11.0

    let mutable m = 1
    while m <= 5 {
        let b = (m - 1) * 13
        lu_dtmp[m - 1] = lu_ce[b]
            + (lu_ce[b + 1] + (lu_ce[b + 4] + (lu_ce[b + 7]
                + lu_ce[b + 10] * xi) * xi) * xi) * xi
            + (lu_ce[b + 2] + (lu_ce[b + 5] + (lu_ce[b + 8]
                + lu_ce[b + 11] * eta) * eta) * eta) * eta
            + (lu_ce[b + 3] + (lu_ce[b + 6] + (lu_ce[b + 9]
                + lu_ce[b + 12] * zeta) * zeta) * zeta) * zeta
        m = m + 1
    }
}

// ---------------------------------------------------------------------
// setbv: boundary values of the dependent variables from exact().
// ---------------------------------------------------------------------
function lu_setbv() -> unit {
    let mutable j = 1
    while j <= 12 {
        let mutable i = 1
        while i <= 12 {
            let ub = 5 * (i - 1) + 65 * (j - 1)

            lu_exact(i, j, 1)
            let mutable m = 1
            while m <= 5 {
                lu_u[ub + 845 * 0 + (m - 1)] = lu_dtmp[m - 1]
                m = m + 1
            }

            lu_exact(i, j, 12)
            m = 1
            while m <= 5 {
                lu_u[ub + 845 * 11 + (m - 1)] = lu_dtmp[m - 1]
                m = m + 1
            }
            i = i + 1
        }
        j = j + 1
    }

    let mutable k = 1
    while k <= 12 {
        let mutable i = 1
        while i <= 12 {
            let ub = 5 * (i - 1) + 845 * (k - 1)

            lu_exact(i, 1, k)
            let mutable m = 1
            while m <= 5 {
                lu_u[ub + 65 * 0 + (m - 1)] = lu_dtmp[m - 1]
                m = m + 1
            }

            lu_exact(i, 12, k)
            m = 1
            while m <= 5 {
                lu_u[ub + 65 * 11 + (m - 1)] = lu_dtmp[m - 1]
                m = m + 1
            }
            i = i + 1
        }
        k = k + 1
    }

    k = 1
    while k <= 12 {
        let mutable j = 1
        while j <= 12 {
            let ub = 65 * (j - 1) + 845 * (k - 1)

            lu_exact(1, j, k)
            let mutable m = 1
            while m <= 5 {
                lu_u[ub + 5 * 0 + (m - 1)] = lu_dtmp[m - 1]
                m = m + 1
            }

            lu_exact(12, j, k)
            m = 1
            while m <= 5 {
                lu_u[ub + 5 * 11 + (m - 1)] = lu_dtmp[m - 1]
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

// ---------------------------------------------------------------------
// setiv: interior values by tri-linear interpolation of boundary values.
// ---------------------------------------------------------------------
function lu_setiv() -> unit {
    let mutable k = 2
    while k <= 11 {
        let zeta = ((k - 1) as Float) / 11.0
        let mutable j = 2
        while j <= 11 {
            let eta = ((j - 1) as Float) / 11.0
            let mutable i = 2
            while i <= 11 {
                let xi = ((i - 1) as Float) / 11.0

                lu_exact(1, j, k)
                let mutable m = 1
                while m <= 5 {
                    lu_ue[0 + (m - 1)] = lu_dtmp[m - 1]
                    m = m + 1
                }
                lu_exact(12, j, k)
                m = 1
                while m <= 5 {
                    lu_ue[5 + (m - 1)] = lu_dtmp[m - 1]
                    m = m + 1
                }
                lu_exact(i, 1, k)
                m = 1
                while m <= 5 {
                    lu_ue[10 + (m - 1)] = lu_dtmp[m - 1]
                    m = m + 1
                }
                lu_exact(i, 12, k)
                m = 1
                while m <= 5 {
                    lu_ue[15 + (m - 1)] = lu_dtmp[m - 1]
                    m = m + 1
                }
                lu_exact(i, j, 1)
                m = 1
                while m <= 5 {
                    lu_ue[20 + (m - 1)] = lu_dtmp[m - 1]
                    m = m + 1
                }
                lu_exact(i, j, 12)
                m = 1
                while m <= 5 {
                    lu_ue[25 + (m - 1)] = lu_dtmp[m - 1]
                    m = m + 1
                }

                let ub = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                m = 1
                while m <= 5 {
                    let pxi = (1.0 - xi) * lu_ue[0 + (m - 1)]
                        + xi * lu_ue[5 + (m - 1)]
                    let peta = (1.0 - eta) * lu_ue[10 + (m - 1)]
                        + eta * lu_ue[15 + (m - 1)]
                    let pzeta = (1.0 - zeta) * lu_ue[20 + (m - 1)]
                        + zeta * lu_ue[25 + (m - 1)]
                    lu_u[ub + (m - 1)] = pxi + peta + pzeta
                        - pxi * peta - peta * pzeta - pzeta * pxi
                        + pxi * peta * pzeta
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}
// ---------------------------------------------------------------------
// erhs: right-hand side from the exact solution.
// ---------------------------------------------------------------------
function lu_erhs() -> unit {
    let mutrs = lu_rsd
    let mutfr = lu_frct
    let flx = lu_flux

    let mutable k = 1
    while k <= 12 {
        let mutable j = 1
        while j <= 12 {
            let mutable i = 1
            while i <= 12 {
                let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                let mutable m = 1
                while m <= 5 {
                    mutfr[o + (m - 1)] = 0.0
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    k = 1
    while k <= 12 {
        let zeta = ((k - 1) as Float) / 11.0
        let mutable j = 1
        while j <= 12 {
            let eta = ((j - 1) as Float) / 11.0
            let mutable i = 1
            while i <= 12 {
                let xi = ((i - 1) as Float) / 11.0
                let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                let mutable m = 1
                while m <= 5 {
                    let b = (m - 1) * 13
                    mutrs[o + (m - 1)] = lu_ce[b]
                        + (lu_ce[b + 1] + (lu_ce[b + 4] + (lu_ce[b + 7]
                            + lu_ce[b + 10] * xi) * xi) * xi) * xi
                        + (lu_ce[b + 2] + (lu_ce[b + 5] + (lu_ce[b + 8]
                            + lu_ce[b + 11] * eta) * eta) * eta) * eta
                        + (lu_ce[b + 3] + (lu_ce[b + 6] + (lu_ce[b + 9]
                            + lu_ce[b + 12] * zeta) * zeta) * zeta) * zeta
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // xi-direction flux differences
    k = 2
    while k <= 11 {
        let mutable j = 2
        while j <= 11 {
            let p = 65 * (j - 1) + 845 * (k - 1)
            let muti = 1
            while muti <= 12 {
                let o = p + 5 * (muti - 1)
                let r1 = mutrs[o]
                let r2 = mutrs[o + 1]
                let r3 = mutrs[o + 2]
                let r4 = mutrs[o + 3]
                let r5 = mutrs[o + 4]
                let u21 = r2 / r1
                let q = 0.5 * (r2 * r2 + r3 * r3 + r4 * r4) / r1
                flx[5 * (muti - 1)] = r2
                flx[5 * (muti - 1) + 1] = r2 * u21 + lu_c2 * (r5 - q)
                flx[5 * (muti - 1) + 2] = r3 * u21
                flx[5 * (muti - 1) + 3] = r4 * u21
                flx[5 * (muti - 1) + 4] = (lu_c1 * r5 - lu_c2 * q) * u21
                muti = muti + 1
            }

            let muti2 = 2
            while muti2 <= 11 {
                let o = p + 5 * (muti2 - 1)
                let f0 = 5 * (muti2 - 1)
                let mutable m = 0
                while m < 5 {
                    mutfr[o + m] = mutfr[o + m]
                        - lu_tx2 * (flx[f0 + 5 + m] - flx[f0 - 5 + m])
                    m = m + 1
                }
                muti2 = muti2 + 1
            }

            let muti3 = 2
            while muti3 <= 12 {
                let o = p + 5 * (muti3 - 1)
                let o1 = p + 5 * (muti3 - 2)
                let tmp = 1.0 / mutrs[o]
                let u21i = tmp * mutrs[o + 1]
                let u31i = tmp * mutrs[o + 2]
                let u41i = tmp * mutrs[o + 3]
                let u51i = tmp * mutrs[o + 4]
                let tmp1 = 1.0 / mutrs[o1]
                let u21im1 = tmp1 * mutrs[o1 + 1]
                let u31im1 = tmp1 * mutrs[o1 + 2]
                let u41im1 = tmp1 * mutrs[o1 + 3]
                let u51im1 = tmp1 * mutrs[o1 + 4]
                let f = 5 * (muti3 - 1)
                flx[f + 1] = (4.0 / 3.0) * lu_tx3 * (u21i - u21im1)
                flx[f + 2] = lu_tx3 * (u31i - u31im1)
                flx[f + 3] = lu_tx3 * (u41i - u41im1)
                flx[f + 4] = 0.5 * (1.0 - lu_c1 * lu_c5)
                    * lu_tx3 * ((u21i * u21i + u31i * u31i + u41i * u41i)
                        - (u21im1 * u21im1 + u31im1 * u31im1 + u41im1 * u41im1))
                    + (1.0 / 6.0) * lu_tx3 * (u21i * u21i - u21im1 * u21im1)
                    + lu_c1 * lu_c5 * lu_tx3 * (u51i - u51im1)
                muti3 = muti3 + 1
            }

            let muti4 = 2
            while muti4 <= 11 {
                let o = p + 5 * (muti4 - 1)
                let om = o - 5
                let op = o + 5
                let f = 5 * (muti4 - 1)
                mutfr[o] = mutfr[o]
                    + 0.75 * lu_tx1 * (mutrs[om]
                        - 2.0 * mutrs[o] + mutrs[op])
                let mutable m = 1
                while m < 5 {
                    mutfr[o + m] = mutfr[o + m]
                        + lu_tx3 * lu_c3 * lu_c4 * (flx[f + 5 + m] - flx[f + m])
                        + 0.75 * lu_tx1 * (mutrs[om + m]
                            - 2.0 * mutrs[o + m] + mutrs[op + m])
                    m = m + 1
                }
                muti4 = muti4 + 1
            }

            // fourth-order dissipation
            let o2 = p + 5 * 1
            let o3 = p + 5 * 2
            let mutable m = 0
            while m < 5 {
                mutfr[o2 + m] = mutfr[o2 + m]
                    - lu_dssp * (5.0 * mutrs[o2 + m]
                        - 4.0 * mutrs[o3 + m] + mutrs[o3 + 5 + m])
                mutfr[o3 + m] = mutfr[o3 + m]
                    - lu_dssp * (-4.0 * mutrs[o2 + m]
                        + 6.0 * mutrs[o3 + m] - 4.0 * mutrs[o3 + 5 + m]
                        + mutrs[o3 + 10 + m])
                m = m + 1
            }

            let muti5 = 4
            while muti5 <= 9 {
                let o = p + 5 * (muti5 - 1)
                let mutable m2 = 0
                while m2 < 5 {
                    mutfr[o + m2] = mutfr[o + m2]
                        - lu_dssp * (mutrs[o - 10 + m2]
                            - 4.0 * mutrs[o - 5 + m2] + 6.0 * mutrs[o + m2]
                            - 4.0 * mutrs[o + 5 + m2] + mutrs[o + 10 + m2])
                    m2 = m2 + 1
                }
                muti5 = muti5 + 1
            }

            let o10 = p + 5 * 9
            let o11 = p + 5 * 10
            m = 0
            while m < 5 {
                mutfr[o10 + m] = mutfr[o10 + m]
                    - lu_dssp * (mutrs[o10 - 10 + m]
                        - 4.0 * mutrs[o10 - 5 + m] + 6.0 * mutrs[o10 + m]
                        - 4.0 * mutrs[o10 + 5 + m])
                mutfr[o11 + m] = mutfr[o11 + m]
                    - lu_dssp * (mutrs[o11 - 10 + m]
                        - 4.0 * mutrs[o11 - 5 + m] + 5.0 * mutrs[o11 + m])
                m = m + 1
            }

            j = j + 1
        }
        k = k + 1
    }

    // eta-direction flux differences
    k = 2
    while k <= 11 {
        let mutable i = 2
        while i <= 11 {
            let p = 5 * (i - 1) + 845 * (k - 1)
            let mutj = 1
            while mutj <= 12 {
                let o = p + 65 * (mutj - 1)
                let r1 = mutrs[o]
                let r2 = mutrs[o + 1]
                let r3 = mutrs[o + 2]
                let r4 = mutrs[o + 3]
                let r5 = mutrs[o + 4]
                let u31 = r3 / r1
                let q = 0.5 * (r2 * r2 + r3 * r3 + r4 * r4) / r1
                flx[5 * (mutj - 1)] = r3
                flx[5 * (mutj - 1) + 1] = r2 * u31
                flx[5 * (mutj - 1) + 2] = r3 * u31 + lu_c2 * (r5 - q)
                flx[5 * (mutj - 1) + 3] = r4 * u31
                flx[5 * (mutj - 1) + 4] = (lu_c1 * r5 - lu_c2 * q) * u31
                mutj = mutj + 1
            }

            let mutj2 = 2
            while mutj2 <= 11 {
                let o = p + 65 * (mutj2 - 1)
                let f0 = 5 * (mutj2 - 1)
                let mutable m = 0
                while m < 5 {
                    mutfr[o + m] = mutfr[o + m]
                        - lu_ty2 * (flx[f0 + 5 + m] - flx[f0 - 5 + m])
                    m = m + 1
                }
                mutj2 = mutj2 + 1
            }

            let mutj3 = 2
            while mutj3 <= 12 {
                let o = p + 65 * (mutj3 - 1)
                let o1 = p + 65 * (mutj3 - 2)
                let tmp = 1.0 / mutrs[o]
                let u21j = tmp * mutrs[o + 1]
                let u31j = tmp * mutrs[o + 2]
                let u41j = tmp * mutrs[o + 3]
                let u51j = tmp * mutrs[o + 4]
                let tmp1 = 1.0 / mutrs[o1]
                let u21jm1 = tmp1 * mutrs[o1 + 1]
                let u31jm1 = tmp1 * mutrs[o1 + 2]
                let u41jm1 = tmp1 * mutrs[o1 + 3]
                let u51jm1 = tmp1 * mutrs[o1 + 4]
                let f = 5 * (mutj3 - 1)
                flx[f + 1] = lu_ty3 * (u21j - u21jm1)
                flx[f + 2] = (4.0 / 3.0) * lu_ty3 * (u31j - u31jm1)
                flx[f + 3] = lu_ty3 * (u41j - u41jm1)
                flx[f + 4] = 0.5 * (1.0 - lu_c1 * lu_c5)
                    * lu_ty3 * ((u21j * u21j + u31j * u31j + u41j * u41j)
                        - (u21jm1 * u21jm1 + u31jm1 * u31jm1 + u41jm1 * u41jm1))
                    + (1.0 / 6.0) * lu_ty3 * (u31j * u31j - u31jm1 * u31jm1)
                    + lu_c1 * lu_c5 * lu_ty3 * (u51j - u51jm1)
                mutj3 = mutj3 + 1
            }

            let mutj4 = 2
            while mutj4 <= 11 {
                let o = p + 65 * (mutj4 - 1)
                let om = o - 65
                let op = o + 65
                let f = 5 * (mutj4 - 1)
                mutfr[o] = mutfr[o]
                    + 0.75 * lu_ty1 * (mutrs[om]
                        - 2.0 * mutrs[o] + mutrs[op])
                let mutable m = 1
                while m < 5 {
                    mutfr[o + m] = mutfr[o + m]
                        + lu_ty3 * lu_c3 * lu_c4 * (flx[f + 5 + m] - flx[f + m])
                        + 0.75 * lu_ty1 * (mutrs[om + m]
                            - 2.0 * mutrs[o + m] + mutrs[op + m])
                    m = m + 1
                }
                mutj4 = mutj4 + 1
            }

            // fourth-order dissipation
            let o2 = p + 65 * 1
            let o3 = p + 65 * 2
            let mutable m = 0
            while m < 5 {
                mutfr[o2 + m] = mutfr[o2 + m]
                    - lu_dssp * (5.0 * mutrs[o2 + m]
                        - 4.0 * mutrs[o3 + m] + mutrs[o3 + 65 + m])
                mutfr[o3 + m] = mutfr[o3 + m]
                    - lu_dssp * (-4.0 * mutrs[o2 + m]
                        + 6.0 * mutrs[o3 + m] - 4.0 * mutrs[o3 + 65 + m]
                        + mutrs[o3 + 130 + m])
                m = m + 1
            }

            let mutj5 = 4
            while mutj5 <= 9 {
                let o = p + 65 * (mutj5 - 1)
                let mutable m2 = 0
                while m2 < 5 {
                    mutfr[o + m2] = mutfr[o + m2]
                        - lu_dssp * (mutrs[o - 130 + m2]
                            - 4.0 * mutrs[o - 65 + m2] + 6.0 * mutrs[o + m2]
                            - 4.0 * mutrs[o + 65 + m2] + mutrs[o + 130 + m2])
                    m2 = m2 + 1
                }
                mutj5 = mutj5 + 1
            }

            let o10 = p + 65 * 9
            let o11 = p + 65 * 10
            m = 0
            while m < 5 {
                mutfr[o10 + m] = mutfr[o10 + m]
                    - lu_dssp * (mutrs[o10 - 130 + m]
                        - 4.0 * mutrs[o10 - 65 + m] + 6.0 * mutrs[o10 + m]
                        - 4.0 * mutrs[o10 + 65 + m])
                mutfr[o11 + m] = mutfr[o11 + m]
                    - lu_dssp * (mutrs[o11 - 130 + m]
                        - 4.0 * mutrs[o11 - 65 + m] + 5.0 * mutrs[o11 + m])
                m = m + 1
            }

            i = i + 1
        }
        k = k + 1
    }

    // zeta-direction flux differences
    let mutable j = 2
    while j <= 11 {
        let mutable i = 2
        while i <= 11 {
            let p = 5 * (i - 1) + 65 * (j - 1)
            let mutk = 1
            while mutk <= 12 {
                let o = p + 845 * (mutk - 1)
                let r1 = mutrs[o]
                let r2 = mutrs[o + 1]
                let r3 = mutrs[o + 2]
                let r4 = mutrs[o + 3]
                let r5 = mutrs[o + 4]
                let u41 = r4 / r1
                let q = 0.5 * (r2 * r2 + r3 * r3 + r4 * r4) / r1
                flx[5 * (mutk - 1)] = r4
                flx[5 * (mutk - 1) + 1] = r2 * u41
                flx[5 * (mutk - 1) + 2] = r3 * u41
                flx[5 * (mutk - 1) + 3] = r4 * u41 + lu_c2 * (r5 - q)
                flx[5 * (mutk - 1) + 4] = (lu_c1 * r5 - lu_c2 * q) * u41
                mutk = mutk + 1
            }

            let mutk2 = 2
            while mutk2 <= 11 {
                let o = p + 845 * (mutk2 - 1)
                let f0 = 5 * (mutk2 - 1)
                let mutable m = 0
                while m < 5 {
                    mutfr[o + m] = mutfr[o + m]
                        - lu_tz2 * (flx[f0 + 5 + m] - flx[f0 - 5 + m])
                    m = m + 1
                }
                mutk2 = mutk2 + 1
            }

            let mutk3 = 2
            while mutk3 <= 12 {
                let o = p + 845 * (mutk3 - 1)
                let o1 = p + 845 * (mutk3 - 2)
                let tmp = 1.0 / mutrs[o]
                let u21k = tmp * mutrs[o + 1]
                let u31k = tmp * mutrs[o + 2]
                let u41k = tmp * mutrs[o + 3]
                let u51k = tmp * mutrs[o + 4]
                let tmp1 = 1.0 / mutrs[o1]
                let u21km1 = tmp1 * mutrs[o1 + 1]
                let u31km1 = tmp1 * mutrs[o1 + 2]
                let u41km1 = tmp1 * mutrs[o1 + 3]
                let u51km1 = tmp1 * mutrs[o1 + 4]
                let f = 5 * (mutk3 - 1)
                flx[f + 1] = lu_tz3 * (u21k - u21km1)
                flx[f + 2] = lu_tz3 * (u31k - u31km1)
                flx[f + 3] = (4.0 / 3.0) * lu_tz3 * (u41k - u41km1)
                flx[f + 4] = 0.5 * (1.0 - lu_c1 * lu_c5)
                    * lu_tz3 * ((u21k * u21k + u31k * u31k + u41k * u41k)
                        - (u21km1 * u21km1 + u31km1 * u31km1 + u41km1 * u41km1))
                    + (1.0 / 6.0) * lu_tz3 * (u41k * u41k - u41km1 * u41km1)
                    + lu_c1 * lu_c5 * lu_tz3 * (u51k - u51km1)
                mutk3 = mutk3 + 1
            }

            let mutk4 = 2
            while mutk4 <= 11 {
                let o = p + 845 * (mutk4 - 1)
                let om = o - 845
                let op = o + 845
                let f = 5 * (mutk4 - 1)
                mutfr[o] = mutfr[o]
                    + 1.0 * lu_tz1 * (mutrs[op]
                        - 2.0 * mutrs[o] + mutrs[om])
                let mutable m = 1
                while m < 5 {
                    mutfr[o + m] = mutfr[o + m]
                        + lu_tz3 * lu_c3 * lu_c4 * (flx[f + 5 + m] - flx[f + m])
                        + 1.0 * lu_tz1 * (mutrs[op + m]
                            - 2.0 * mutrs[o + m] + mutrs[om + m])
                    m = m + 1
                }
                mutk4 = mutk4 + 1
            }

            // fourth-order dissipation
            let o2 = p + 845 * 1
            let o3 = p + 845 * 2
            let mutable m = 0
            while m < 5 {
                mutfr[o2 + m] = mutfr[o2 + m]
                    - lu_dssp * (5.0 * mutrs[o2 + m]
                        - 4.0 * mutrs[o3 + m] + mutrs[o3 + 845 + m])
                mutfr[o3 + m] = mutfr[o3 + m]
                    - lu_dssp * (-4.0 * mutrs[o2 + m]
                        + 6.0 * mutrs[o3 + m] - 4.0 * mutrs[o3 + 845 + m]
                        + mutrs[o3 + 1690 + m])
                m = m + 1
            }

            let mutk5 = 4
            while mutk5 <= 9 {
                let o = p + 845 * (mutk5 - 1)
                let mutable m2 = 0
                while m2 < 5 {
                    mutfr[o + m2] = mutfr[o + m2]
                        - lu_dssp * (mutrs[o - 1690 + m2]
                            - 4.0 * mutrs[o - 845 + m2] + 6.0 * mutrs[o + m2]
                            - 4.0 * mutrs[o + 845 + m2] + mutrs[o + 1690 + m2])
                    m2 = m2 + 1
                }
                mutk5 = mutk5 + 1
            }

            let o10 = p + 845 * 9
            let o11 = p + 845 * 10
            m = 0
            while m < 5 {
                mutfr[o10 + m] = mutfr[o10 + m]
                    - lu_dssp * (mutrs[o10 - 1690 + m]
                        - 4.0 * mutrs[o10 - 845 + m] + 6.0 * mutrs[o10 + m]
                        - 4.0 * mutrs[o10 + 845 + m])
                mutfr[o11 + m] = mutfr[o11 + m]
                    - lu_dssp * (mutrs[o11 - 1690 + m]
                        - 4.0 * mutrs[o11 - 845 + m] + 5.0 * mutrs[o11 + m])
                m = m + 1
            }

            i = i + 1
        }
        j = j + 1
    }
}
// ---------------------------------------------------------------------
// rhs: right-hand side of the steady-state equations.
// ---------------------------------------------------------------------
function lu_rhs() -> unit {
    let u = lu_u
    let mutrs = lu_rsd
    let mutfr = lu_frct
    let flx = lu_flux
    let rh = lu_rho_i
    let qsa = lu_qs

    let mutable k = 1
    while k <= 12 {
        let mutable j = 1
        while j <= 12 {
            let mutable i = 1
            while i <= 12 {
                let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                let so = (i - 1) + 13 * (j - 1) + 169 * (k - 1)
                let mutable m = 0
                while m < 5 {
                    mutrs[o + m] = -mutfr[o + m]
                    m = m + 1
                }
                let tmp = 1.0 / u[o]
                rh[so] = tmp
                qsa[so] = 0.5 * (u[o + 1] * u[o + 1] + u[o + 2] * u[o + 2]
                    + u[o + 3] * u[o + 3]) * tmp
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // xi-direction flux differences
    k = 2
    while k <= 11 {
        let mutable j = 2
        while j <= 11 {
            let p = 65 * (j - 1) + 845 * (k - 1)
            let sp = 13 * (j - 1) + 169 * (k - 1)
            let mutable i = 1
            while i <= 12 {
                let o = p + 5 * (i - 1)
                let so = sp + (i - 1)
                let u21 = u[o + 1] * rh[so]
                let q = qsa[so]
                let f = 5 * (i - 1)
                flx[f] = u[o + 1]
                flx[f + 1] = u[o + 1] * u21 + lu_c2 * (u[o + 4] - q)
                flx[f + 2] = u[o + 2] * u21
                flx[f + 3] = u[o + 3] * u21
                flx[f + 4] = (lu_c1 * u[o + 4] - lu_c2 * q) * u21
                i = i + 1
            }

            let mutable i2 = 2
            while i2 <= 11 {
                let o = p + 5 * (i2 - 1)
                let f = 5 * (i2 - 1)
                let mutable m = 0
                while m < 5 {
                    mutrs[o + m] = mutrs[o + m]
                        - lu_tx2 * (flx[f + 5 + m] - flx[f - 5 + m])
                    m = m + 1
                }
                i2 = i2 + 1
            }

            let mutable i3 = 2
            while i3 <= 12 {
                let o = p + 5 * (i3 - 1)
                let so = sp + (i3 - 1)
                let so1 = so - 1
                let tmp = rh[so]
                let u21i = tmp * u[o + 1]
                let u31i = tmp * u[o + 2]
                let u41i = tmp * u[o + 3]
                let u51i = tmp * u[o + 4]
                let tmp1 = rh[so1]
                let u21im1 = tmp1 * u[o - 4]
                let u31im1 = tmp1 * u[o - 3]
                let u41im1 = tmp1 * u[o - 2]
                let u51im1 = tmp1 * u[o - 1]
                let f = 5 * (i3 - 1)
                flx[f + 1] = (4.0 / 3.0) * lu_tx3 * (u21i - u21im1)
                flx[f + 2] = lu_tx3 * (u31i - u31im1)
                flx[f + 3] = lu_tx3 * (u41i - u41im1)
                flx[f + 4] = 0.5 * (1.0 - lu_c1 * lu_c5)
                    * lu_tx3 * ((u21i * u21i + u31i * u31i + u41i * u41i)
                        - (u21im1 * u21im1 + u31im1 * u31im1 + u41im1 * u41im1))
                    + (1.0 / 6.0) * lu_tx3 * (u21i * u21i - u21im1 * u21im1)
                    + lu_c1 * lu_c5 * lu_tx3 * (u51i - u51im1)
                i3 = i3 + 1
            }

            let mutable i4 = 2
            while i4 <= 11 {
                let o = p + 5 * (i4 - 1)
                let f = 5 * (i4 - 1)
                mutrs[o] = mutrs[o]
                    + 0.75 * lu_tx1 * (u[o - 5] - 2.0 * u[o] + u[o + 5])
                let mutable m = 1
                while m < 5 {
                    mutrs[o + m] = mutrs[o + m]
                        + lu_tx3 * lu_c3 * lu_c4 * (flx[f + 5 + m] - flx[f + m])
                        + 0.75 * lu_tx1 * (u[o - 5 + m]
                            - 2.0 * u[o + m] + u[o + 5 + m])
                    m = m + 1
                }
                i4 = i4 + 1
            }

            let o2 = p + 5 * 1
            let o3 = p + 5 * 2
            let mutable m = 0
            while m < 5 {
                mutrs[o2 + m] = mutrs[o2 + m]
                    - lu_dssp * (5.0 * u[o2 + m]
                        - 4.0 * u[o3 + m] + u[o3 + 5 + m])
                mutrs[o3 + m] = mutrs[o3 + m]
                    - lu_dssp * (-4.0 * u[o2 + m]
                        + 6.0 * u[o3 + m] - 4.0 * u[o3 + 5 + m]
                        + u[o3 + 10 + m])
                m = m + 1
            }

            let mutable i5 = 4
            while i5 <= 9 {
                let o = p + 5 * (i5 - 1)
                let mutable m2 = 0
                while m2 < 5 {
                    mutrs[o + m2] = mutrs[o + m2]
                        - lu_dssp * (u[o - 10 + m2]
                            - 4.0 * u[o - 5 + m2] + 6.0 * u[o + m2]
                            - 4.0 * u[o + 5 + m2] + u[o + 10 + m2])
                    m2 = m2 + 1
                }
                i5 = i5 + 1
            }

            let o10 = p + 5 * 9
            let o11 = p + 5 * 10
            m = 0
            while m < 5 {
                mutrs[o10 + m] = mutrs[o10 + m]
                    - lu_dssp * (u[o10 - 10 + m]
                        - 4.0 * u[o10 - 5 + m] + 6.0 * u[o10 + m]
                        - 4.0 * u[o10 + 5 + m])
                mutrs[o11 + m] = mutrs[o11 + m]
                    - lu_dssp * (u[o11 - 10 + m]
                        - 4.0 * u[o11 - 5 + m] + 5.0 * u[o11 + m])
                m = m + 1
            }

            j = j + 1
        }
        k = k + 1
    }

    // eta-direction flux differences
    k = 2
    while k <= 11 {
        let mutable i = 2
        while i <= 11 {
            let p = 5 * (i - 1) + 845 * (k - 1)
            let sp = (i - 1) + 169 * (k - 1)
            let mutable j = 1
            while j <= 12 {
                let o = p + 65 * (j - 1)
                let so = sp + 13 * (j - 1)
                let u31 = u[o + 2] * rh[so]
                let q = qsa[so]
                let f = 5 * (j - 1)
                flx[f] = u[o + 2]
                flx[f + 1] = u[o + 1] * u31
                flx[f + 2] = u[o + 2] * u31 + lu_c2 * (u[o + 4] - q)
                flx[f + 3] = u[o + 3] * u31
                flx[f + 4] = (lu_c1 * u[o + 4] - lu_c2 * q) * u31
                j = j + 1
            }

            let mutable j2 = 2
            while j2 <= 11 {
                let o = p + 65 * (j2 - 1)
                let f = 5 * (j2 - 1)
                let mutable m = 0
                while m < 5 {
                    mutrs[o + m] = mutrs[o + m]
                        - lu_ty2 * (flx[f + 5 + m] - flx[f - 5 + m])
                    m = m + 1
                }
                j2 = j2 + 1
            }

            let mutable j3 = 2
            while j3 <= 12 {
                let o = p + 65 * (j3 - 1)
                let so = sp + 13 * (j3 - 1)
                let so1 = so - 13
                let tmp = rh[so]
                let u21j = tmp * u[o + 1]
                let u31j = tmp * u[o + 2]
                let u41j = tmp * u[o + 3]
                let u51j = tmp * u[o + 4]
                let tmp1 = rh[so1]
                let u21jm1 = tmp1 * u[o - 65 + 1]
                let u31jm1 = tmp1 * u[o - 65 + 2]
                let u41jm1 = tmp1 * u[o - 65 + 3]
                let u51jm1 = tmp1 * u[o - 65 + 4]
                let f = 5 * (j3 - 1)
                flx[f + 1] = lu_ty3 * (u21j - u21jm1)
                flx[f + 2] = (4.0 / 3.0) * lu_ty3 * (u31j - u31jm1)
                flx[f + 3] = lu_ty3 * (u41j - u41jm1)
                flx[f + 4] = 0.5 * (1.0 - lu_c1 * lu_c5)
                    * lu_ty3 * ((u21j * u21j + u31j * u31j + u41j * u41j)
                        - (u21jm1 * u21jm1 + u31jm1 * u31jm1 + u41jm1 * u41jm1))
                    + (1.0 / 6.0) * lu_ty3 * (u31j * u31j - u31jm1 * u31jm1)
                    + lu_c1 * lu_c5 * lu_ty3 * (u51j - u51jm1)
                j3 = j3 + 1
            }

            let mutable j4 = 2
            while j4 <= 11 {
                let o = p + 65 * (j4 - 1)
                let f = 5 * (j4 - 1)
                mutrs[o] = mutrs[o]
                    + 0.75 * lu_ty1 * (u[o - 65] - 2.0 * u[o] + u[o + 65])
                let mutable m = 1
                while m < 5 {
                    mutrs[o + m] = mutrs[o + m]
                        + lu_ty3 * lu_c3 * lu_c4 * (flx[f + 5 + m] - flx[f + m])
                        + 0.75 * lu_ty1 * (u[o - 65 + m]
                            - 2.0 * u[o + m] + u[o + 65 + m])
                    m = m + 1
                }
                j4 = j4 + 1
            }

            let o2 = p + 65 * 1
            let o3 = p + 65 * 2
            let mutable m = 0
            while m < 5 {
                mutrs[o2 + m] = mutrs[o2 + m]
                    - lu_dssp * (5.0 * u[o2 + m]
                        - 4.0 * u[o3 + m] + u[o3 + 65 + m])
                mutrs[o3 + m] = mutrs[o3 + m]
                    - lu_dssp * (-4.0 * u[o2 + m]
                        + 6.0 * u[o3 + m] - 4.0 * u[o3 + 65 + m]
                        + u[o3 + 130 + m])
                m = m + 1
            }

            let mutable j5 = 4
            while j5 <= 9 {
                let o = p + 65 * (j5 - 1)
                let mutable m2 = 0
                while m2 < 5 {
                    mutrs[o + m2] = mutrs[o + m2]
                        - lu_dssp * (u[o - 130 + m2]
                            - 4.0 * u[o - 65 + m2] + 6.0 * u[o + m2]
                            - 4.0 * u[o + 65 + m2] + u[o + 130 + m2])
                    m2 = m2 + 1
                }
                j5 = j5 + 1
            }

            let o10 = p + 65 * 9
            let o11 = p + 65 * 10
            m = 0
            while m < 5 {
                mutrs[o10 + m] = mutrs[o10 + m]
                    - lu_dssp * (u[o10 - 130 + m]
                        - 4.0 * u[o10 - 65 + m] + 6.0 * u[o10 + m]
                        - 4.0 * u[o10 + 65 + m])
                mutrs[o11 + m] = mutrs[o11 + m]
                    - lu_dssp * (u[o11 - 130 + m]
                        - 4.0 * u[o11 - 65 + m] + 5.0 * u[o11 + m])
                m = m + 1
            }

            i = i + 1
        }
        k = k + 1
    }

    // zeta-direction flux differences
    let mutable j = 2
    while j <= 11 {
        let mutable i = 2
        while i <= 11 {
            let p = 5 * (i - 1) + 65 * (j - 1)
            let sp = (i - 1) + 13 * (j - 1)
            let ut = lu_utmp
            let rt = lu_rtmp
            let mutk = 1
            while mutk <= 12 {
                let o = p + 845 * (mutk - 1)
                let so = sp + 169 * (mutk - 1)
                ut[6 * (mutk - 1)] = u[o]
                ut[6 * (mutk - 1) + 1] = u[o + 1]
                ut[6 * (mutk - 1) + 2] = u[o + 2]
                ut[6 * (mutk - 1) + 3] = u[o + 3]
                ut[6 * (mutk - 1) + 4] = u[o + 4]
                ut[6 * (mutk - 1) + 5] = rh[so]
                mutk = mutk + 1
            }

            mutk = 1
            while mutk <= 12 {
                let t = 6 * (mutk - 1)
                let so = sp + 169 * (mutk - 1)
                let u41 = ut[t + 3] * ut[t + 5]
                let q = qsa[so]
                let f = 5 * (mutk - 1)
                flx[f] = ut[t + 3]
                flx[f + 1] = ut[t + 1] * u41
                flx[f + 2] = ut[t + 2] * u41
                flx[f + 3] = ut[t + 3] * u41 + lu_c2 * (ut[t + 4] - q)
                flx[f + 4] = (lu_c1 * ut[t + 4] - lu_c2 * q) * u41
                mutk = mutk + 1
            }

            let mutk2 = 2
            while mutk2 <= 11 {
                let o = p + 845 * (mutk2 - 1)
                let f = 5 * (mutk2 - 1)
                let mutable m = 0
                while m < 5 {
                    rt[f + m] = mutrs[o + m]
                        - lu_tz2 * (flx[f + 5 + m] - flx[f - 5 + m])
                    m = m + 1
                }
                mutk2 = mutk2 + 1
            }

            let mutk3 = 2
            while mutk3 <= 12 {
                let t = 6 * (mutk3 - 1)
                let t1 = 6 * (mutk3 - 2)
                let tmp = ut[t + 5]
                let u21k = tmp * ut[t + 1]
                let u31k = tmp * ut[t + 2]
                let u41k = tmp * ut[t + 3]
                let u51k = tmp * ut[t + 4]
                let tmp1 = ut[t1 + 5]
                let u21km1 = tmp1 * ut[t1 + 1]
                let u31km1 = tmp1 * ut[t1 + 2]
                let u41km1 = tmp1 * ut[t1 + 3]
                let u51km1 = tmp1 * ut[t1 + 4]
                let f = 5 * (mutk3 - 1)
                flx[f + 1] = lu_tz3 * (u21k - u21km1)
                flx[f + 2] = lu_tz3 * (u31k - u31km1)
                flx[f + 3] = (4.0 / 3.0) * lu_tz3 * (u41k - u41km1)
                flx[f + 4] = 0.5 * (1.0 - lu_c1 * lu_c5)
                    * lu_tz3 * ((u21k * u21k + u31k * u31k + u41k * u41k)
                        - (u21km1 * u21km1 + u31km1 * u31km1 + u41km1 * u41km1))
                    + (1.0 / 6.0) * lu_tz3 * (u41k * u41k - u41km1 * u41km1)
                    + lu_c1 * lu_c5 * lu_tz3 * (u51k - u51km1)
                mutk3 = mutk3 + 1
            }

            let mutk4 = 2
            while mutk4 <= 11 {
                let f = 5 * (mutk4 - 1)
                let t = 6 * (mutk4 - 1)
                rt[f] = rt[f]
                    + lu_tz1 * (ut[t - 6] - 2.0 * ut[t] + ut[t + 6])
                let mutable m = 1
                while m < 5 {
                    rt[f + m] = rt[f + m]
                        + lu_tz3 * lu_c3 * lu_c4 * (flx[f + 5 + m] - flx[f + m])
                        + lu_tz1 * (ut[t - 6 + m]
                            - 2.0 * ut[t + m] + ut[t + 6 + m])
                    m = m + 1
                }
                mutk4 = mutk4 + 1
            }

            let f2 = 5 * 1
            let f3 = 5 * 2
            let mutm = 0
            while mutm < 5 {
                mutrs[p + 845 * 1 + mutm] = rt[f2 + mutm]
                    - lu_dssp * (5.0 * ut[6 * 1 + mutm]
                        - 4.0 * ut[6 * 2 + mutm] + ut[6 * 3 + mutm])
                mutrs[p + 845 * 2 + mutm] = rt[f3 + mutm]
                    - lu_dssp * (-4.0 * ut[6 * 1 + mutm]
                        + 6.0 * ut[6 * 2 + mutm] - 4.0 * ut[6 * 3 + mutm]
                        + ut[6 * 4 + mutm])
                mutm = mutm + 1
            }

            let mutk5 = 4
            while mutk5 <= 9 {
                let f = 5 * (mutk5 - 1)
                let t = 6 * (mutk5 - 1)
                let mutable m2 = 0
                while m2 < 5 {
                    mutrs[p + 845 * (mutk5 - 1) + m2] = rt[f + m2]
                        - lu_dssp * (ut[t - 12 + m2] - 4.0 * ut[t - 6 + m2]
                            + 6.0 * ut[t + m2] - 4.0 * ut[t + 6 + m2]
                            + ut[t + 12 + m2])
                    m2 = m2 + 1
                }
                mutk5 = mutk5 + 1
            }

            let f10 = 5 * 9
            let f11 = 5 * 10
            mutm = 0
            while mutm < 5 {
                mutrs[p + 845 * 9 + mutm] = rt[f10 + mutm]
                    - lu_dssp * (ut[6 * 7 + mutm] - 4.0 * ut[6 * 8 + mutm]
                        + 6.0 * ut[6 * 9 + mutm] - 4.0 * ut[6 * 10 + mutm])
                mutrs[p + 845 * 10 + mutm] = rt[f11 + mutm]
                    - lu_dssp * (ut[6 * 8 + mutm] - 4.0 * ut[6 * 9 + mutm]
                        + 5.0 * ut[6 * 10 + mutm])
                mutm = mutm + 1
            }

            i = i + 1
        }
        j = j + 1
    }
}

// ---------------------------------------------------------------------
// l2norm: RMS norm of v over the interior (2..nz-1, jst..jend, ist..iend),
// divided by (nx0-2)(ny0-2)(nz0-2) = 1000.
// ---------------------------------------------------------------------
function lu_l2norm() -> unit {
    let sum = lu_rsdnm
    let v = lu_rsd
    let mutable m = 0
    while m < 5 {
        sum[m] = 0.0
        m = m + 1
    }
    let mutable k = 2
    while k <= 11 {
        let mutable j = 2
        while j <= 11 {
            let mutable i = 2
            while i <= 11 {
                let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                let mutable mm = 0
                while mm < 5 {
                    sum[mm] = sum[mm] + v[o + mm] * v[o + mm]
                    mm = mm + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
    m = 0
    while m < 5 {
        sum[m] = sqrt(sum[m] / 1000.0)
        m = m + 1
    }
}
// Index of block (m,n) of a Jacobian at grid point (i,j):
//   (m-1) + 5*(n-1) + 25*(i-1) + 325*(j-1)
// d-array at (i,j,k) uses rho_i(i,j,k); a at (i,j,k-1); b at (i,j-1,k);
// c at (i-1,j,k). lu_jacbuild fills them for the given k and shift set.

// Lower-triangular Jacobians: d from (i,j,k), a from (i,j,k-1),
// b from (i,j-1,k), c from (i-1,j,k).
function lu_jacld(k: integer) -> unit {
    let u = lu_u
    let rh = lu_rho_i
    let qsa = lu_qs
    let da = lu_d
    let aa = lu_a
    let ba = lu_b
    let ca = lu_c
    let r43 = 4.0 / 3.0
    let c1345 = lu_c1 * lu_c3 * lu_c4 * lu_c5
    let c34 = lu_c3 * lu_c4
    let dt = lu_dt
    let tx1 = lu_tx1
    let ty1 = lu_ty1
    let tz1 = lu_tz1
    let tx2 = lu_tx2
    let ty2 = lu_ty2
    let tz2 = lu_tz2

    let mutable j = 2
    while j <= 11 {
        let mutable i = 2
        while i <= 11 {
            let bg = 25 * (i - 1) + 325 * (j - 1)
            let uk = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
            let sk = (i - 1) + 13 * (j - 1) + 169 * (k - 1)

            // diagonal block
            let tmp1 = rh[sk]
            let tmp2 = tmp1 * tmp1
            let tmp3 = tmp1 * tmp2
            let u2 = u[uk + 1]
            let u3 = u[uk + 2]
            let u4 = u[uk + 3]
            let u5 = u[uk + 4]

            da[bg] = 1.0 + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 1] = 0.0
            da[bg + 2] = 0.0
            da[bg + 3] = 0.0
            da[bg + 4] = 0.0

            da[bg + 5] = -dt * 2.0 * (tx1 * r43 + ty1 + tz1) * c34 * tmp2 * u2
            da[bg + 6] = 1.0 + dt * 2.0 * c34 * tmp1 * (tx1 * r43 + ty1 + tz1)
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 7] = 0.0
            da[bg + 8] = 0.0
            da[bg + 9] = 0.0

            da[bg + 10] = -dt * 2.0 * (tx1 + ty1 * r43 + tz1) * c34 * tmp2 * u3
            da[bg + 11] = 0.0
            da[bg + 12] = 1.0 + dt * 2.0 * c34 * tmp1 * (tx1 + ty1 * r43 + tz1)
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 13] = 0.0
            da[bg + 14] = 0.0

            da[bg + 15] = -dt * 2.0 * (tx1 + ty1 + tz1 * r43) * c34 * tmp2 * u4
            da[bg + 16] = 0.0
            da[bg + 17] = 0.0
            da[bg + 18] = 1.0 + dt * 2.0 * c34 * tmp1 * (tx1 + ty1 + tz1 * r43)
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 19] = 0.0

            da[bg + 20] = -dt * 2.0 *
                (((tx1 * (r43 * c34 - c1345) + ty1 * (c34 - c1345)
                    + tz1 * (c34 - c1345)) * (u2 * u2)
                + (tx1 * (c34 - c1345) + ty1 * (r43 * c34 - c1345)
                    + tz1 * (c34 - c1345)) * (u3 * u3)
                + (tx1 * (c34 - c1345) + ty1 * (c34 - c1345)
                    + tz1 * (r43 * c34 - c1345)) * (u4 * u4)) * tmp3
                + (tx1 + ty1 + tz1) * c1345 * tmp2 * u5)
            da[bg + 21] = dt * 2.0 * tmp2 * u2 *
                (tx1 * (r43 * c34 - c1345) + ty1 * (c34 - c1345)
                    + tz1 * (c34 - c1345))
            da[bg + 22] = dt * 2.0 * tmp2 * u3 *
                (tx1 * (c34 - c1345) + ty1 * (r43 * c34 - c1345)
                    + tz1 * (c34 - c1345))
            da[bg + 23] = dt * 2.0 * tmp2 * u4 *
                (tx1 * (c34 - c1345) + ty1 * (c34 - c1345)
                    + tz1 * (r43 * c34 - c1345))
            da[bg + 24] = 1.0 + dt * 2.0 * (tx1 + ty1 + tz1) * c1345 * tmp1
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)

            // first block sub-diagonal, from k-1
            let o1 = uk - 845
            let s1 = sk - 169
            let t1 = rh[s1]
            let t2 = t1 * t1
            let t3 = t1 * t2
            let a2 = u[o1 + 1]
            let a3 = u[o1 + 2]
            let a4 = u[o1 + 3]
            let a5 = u[o1 + 4]
            let q1 = qsa[s1]

            aa[bg] = -dt * tz1 * 1.0
            aa[bg + 1] = 0.0
            aa[bg + 2] = 0.0
            aa[bg + 3] = -dt * tz2
            aa[bg + 4] = 0.0

            aa[bg + 5] = -dt * tz2 * (-(a2 * a4) * t2)
                - dt * tz1 * (-c34 * t2 * a2)
            aa[bg + 6] = -dt * tz2 * (a4 * t1) - dt * tz1 * c34 * t1
                - dt * tz1 * 1.0
            aa[bg + 7] = 0.0
            aa[bg + 8] = -dt * tz2 * (a2 * t1)
            aa[bg + 9] = 0.0

            aa[bg + 10] = -dt * tz2 * (-(a3 * a4) * t2)
                - dt * tz1 * (-c34 * t2 * a3)
            aa[bg + 11] = 0.0
            aa[bg + 12] = -dt * tz2 * (a4 * t1) - dt * tz1 * (c34 * t1)
                - dt * tz1 * 1.0
            aa[bg + 13] = -dt * tz2 * (a3 * t1)
            aa[bg + 14] = 0.0

            aa[bg + 15] = -dt * tz2 * (-(a4 * t1) * (a4 * t1) + lu_c2 * q1 * t1)
                - dt * tz1 * (-r43 * c34 * t2 * a4)
            aa[bg + 16] = -dt * tz2 * (-lu_c2 * (a2 * t1))
            aa[bg + 17] = -dt * tz2 * (-lu_c2 * (a3 * t1))
            aa[bg + 18] = -dt * tz2 * (2.0 - lu_c2) * (a4 * t1)
                - dt * tz1 * (r43 * c34 * t1) - dt * tz1 * 1.0
            aa[bg + 19] = -dt * tz2 * lu_c2

            aa[bg + 20] = -dt * tz2 *
                ((lu_c2 * 2.0 * q1 - lu_c1 * a5) * a4 * t2)
                - dt * tz1 *
                (-(c34 - c1345) * t3 * (a2 * a2)
                    - (c34 - c1345) * t3 * (a3 * a3)
                    - (r43 * c34 - c1345) * t3 * (a4 * a4)
                    - c1345 * t2 * a5)
            aa[bg + 21] = -dt * tz2 * (-lu_c2 * (a2 * a4) * t2)
                - dt * tz1 * (c34 - c1345) * t2 * a2
            aa[bg + 22] = -dt * tz2 * (-lu_c2 * (a3 * a4) * t2)
                - dt * tz1 * (c34 - c1345) * t2 * a3
            aa[bg + 23] = -dt * tz2 *
                (lu_c1 * (a5 * t1) - lu_c2 * (q1 * t1 + a4 * a4 * t2))
                - dt * tz1 * (r43 * c34 - c1345) * t2 * a4
            aa[bg + 24] = -dt * tz2 * (lu_c1 * (a4 * t1))
                - dt * tz1 * c1345 * t1 - dt * tz1 * 1.0

            // second block sub-diagonal, from j-1
            let o2 = uk - 65
            let s2 = sk - 13
            let w1 = rh[s2]
            let w2 = w1 * w1
            let w3 = w1 * w2
            let b2 = u[o2 + 1]
            let b3 = u[o2 + 2]
            let b4 = u[o2 + 3]
            let b5 = u[o2 + 4]
            let q2 = qsa[s2]

            ba[bg] = -dt * ty1 * 0.75
            ba[bg + 1] = 0.0
            ba[bg + 2] = -dt * ty2
            ba[bg + 3] = 0.0
            ba[bg + 4] = 0.0

            ba[bg + 5] = -dt * ty2 * (-(b2 * b3) * w2)
                - dt * ty1 * (-c34 * w2 * b2)
            ba[bg + 6] = -dt * ty2 * (b3 * w1) - dt * ty1 * (c34 * w1)
                - dt * ty1 * 0.75
            ba[bg + 7] = -dt * ty2 * (b2 * w1)
            ba[bg + 8] = 0.0
            ba[bg + 9] = 0.0

            ba[bg + 10] = -dt * ty2 * (-(b3 * w1) * (b3 * w1) + lu_c2 * (q2 * w1))
                - dt * ty1 * (-r43 * c34 * w2 * b3)
            ba[bg + 11] = -dt * ty2 * (-lu_c2 * (b2 * w1))
            ba[bg + 12] = -dt * ty2 * ((2.0 - lu_c2) * (b3 * w1))
                - dt * ty1 * (r43 * c34 * w1) - dt * ty1 * 0.75
            ba[bg + 13] = -dt * ty2 * (-lu_c2 * (b4 * w1))
            ba[bg + 14] = -dt * ty2 * lu_c2

            ba[bg + 15] = -dt * ty2 * (-(b3 * b4) * w2)
                - dt * ty1 * (-c34 * w2 * b4)
            ba[bg + 16] = 0.0
            ba[bg + 17] = -dt * ty2 * (b4 * w1)
            ba[bg + 18] = -dt * ty2 * (b3 * w1) - dt * ty1 * (c34 * w1)
                - dt * ty1 * 0.75
            ba[bg + 19] = 0.0

            ba[bg + 20] = -dt * ty2 *
                ((lu_c2 * 2.0 * q2 - lu_c1 * b5) * (b3 * w2))
                - dt * ty1 *
                (-(c34 - c1345) * w3 * (b2 * b2)
                    - (r43 * c34 - c1345) * w3 * (b3 * b3)
                    - (c34 - c1345) * w3 * (b4 * b4)
                    - c1345 * w2 * b5)
            ba[bg + 21] = -dt * ty2 * (-lu_c2 * (b2 * b3) * w2)
                - dt * ty1 * (c34 - c1345) * w2 * b2
            ba[bg + 22] = -dt * ty2 *
                (lu_c1 * (b5 * w1) - lu_c2 * (q2 * w1 + b3 * b3 * w2))
                - dt * ty1 * (r43 * c34 - c1345) * w2 * b3
            ba[bg + 23] = -dt * ty2 * (-lu_c2 * (b3 * b4) * w2)
                - dt * ty1 * (c34 - c1345) * w2 * b4
            ba[bg + 24] = -dt * ty2 * (lu_c1 * (b3 * w1))
                - dt * ty1 * c1345 * w1 - dt * ty1 * 0.75

            // third block sub-diagonal, from i-1
            let o3 = uk - 5
            let s3 = sk - 1
            let v1 = rh[s3]
            let v2 = v1 * v1
            let v3 = v1 * v2
            let c2x = u[o3 + 1]
            let c3x = u[o3 + 2]
            let c4x = u[o3 + 3]
            let c5x = u[o3 + 4]
            let q3 = qsa[s3]

            ca[bg] = -dt * tx1 * 0.75
            ca[bg + 1] = -dt * tx2
            ca[bg + 2] = 0.0
            ca[bg + 3] = 0.0
            ca[bg + 4] = 0.0

            ca[bg + 5] = -dt * tx2 * (-(c2x * v1) * (c2x * v1) + lu_c2 * q3 * v1)
                - dt * tx1 * (-r43 * c34 * v2 * c2x)
            ca[bg + 6] = -dt * tx2 * ((2.0 - lu_c2) * (c2x * v1))
                - dt * tx1 * (r43 * c34 * v1) - dt * tx1 * 0.75
            ca[bg + 7] = -dt * tx2 * (-lu_c2 * (c3x * v1))
            ca[bg + 8] = -dt * tx2 * (-lu_c2 * (c4x * v1))
            ca[bg + 9] = -dt * tx2 * lu_c2

            ca[bg + 10] = -dt * tx2 * (-(c2x * c3x) * v2)
                - dt * tx1 * (-c34 * v2 * c3x)
            ca[bg + 11] = -dt * tx2 * (c3x * v1)
            ca[bg + 12] = -dt * tx2 * (c2x * v1) - dt * tx1 * (c34 * v1)
                - dt * tx1 * 0.75
            ca[bg + 13] = 0.0
            ca[bg + 14] = 0.0

            ca[bg + 15] = -dt * tx2 * (-(c2x * c4x) * v2)
                - dt * tx1 * (-c34 * v2 * c4x)
            ca[bg + 16] = -dt * tx2 * (c4x * v1)
            ca[bg + 17] = 0.0
            ca[bg + 18] = -dt * tx2 * (c2x * v1) - dt * tx1 * (c34 * v1)
                - dt * tx1 * 0.75
            ca[bg + 19] = 0.0

            ca[bg + 20] = -dt * tx2 *
                ((lu_c2 * 2.0 * q3 - lu_c1 * c5x) * c2x * v2)
                - dt * tx1 *
                (-(r43 * c34 - c1345) * v3 * (c2x * c2x)
                    - (c34 - c1345) * v3 * (c3x * c3x)
                    - (c34 - c1345) * v3 * (c4x * c4x)
                    - c1345 * v2 * c5x)
            ca[bg + 21] = -dt * tx2 *
                (lu_c1 * (c5x * v1) - lu_c2 * (c2x * c2x * v2 + q3 * v1))
                - dt * tx1 * (r43 * c34 - c1345) * v2 * c2x
            ca[bg + 22] = -dt * tx2 * (-lu_c2 * (c3x * c2x) * v2)
                - dt * tx1 * (c34 - c1345) * v2 * c3x
            ca[bg + 23] = -dt * tx2 * (-lu_c2 * (c4x * c2x) * v2)
                - dt * tx1 * (c34 - c1345) * v2 * c4x
            ca[bg + 24] = -dt * tx2 * (lu_c1 * (c2x * v1))
                - dt * tx1 * c1345 * v1 - dt * tx1 * 0.75

            i = i + 1
        }
        j = j + 1
    }
}

// Upper-triangular Jacobians: d from (i,j,k), a from (i+1,j,k),
// b from (i,j+1,k), c from (i,j,k+1). (lu_jacu passes a,b,c and the
// solver is called with udx=a, udy=b, udz=c.)
function lu_jacu(k: integer) -> unit {
    let u = lu_u
    let rh = lu_rho_i
    let qsa = lu_qs
    let da = lu_d
    let aa = lu_a
    let ba = lu_b
    let ca = lu_c
    let r43 = 4.0 / 3.0
    let c1345 = lu_c1 * lu_c3 * lu_c4 * lu_c5
    let c34 = lu_c3 * lu_c4
    let dt = lu_dt
    let tx1 = lu_tx1
    let ty1 = lu_ty1
    let tz1 = lu_tz1
    let tx2 = lu_tx2
    let ty2 = lu_ty2
    let tz2 = lu_tz2

    let mutable j = 2
    while j <= 11 {
        let mutable i = 2
        while i <= 11 {
            let bg = 25 * (i - 1) + 325 * (j - 1)
            let uk = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
            let sk = (i - 1) + 13 * (j - 1) + 169 * (k - 1)

            let tmp1 = rh[sk]
            let tmp2 = tmp1 * tmp1
            let tmp3 = tmp1 * tmp2
            let u2 = u[uk + 1]
            let u3 = u[uk + 2]
            let u4 = u[uk + 3]
            let u5 = u[uk + 4]

            da[bg] = 1.0 + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 1] = 0.0
            da[bg + 2] = 0.0
            da[bg + 3] = 0.0
            da[bg + 4] = 0.0

            da[bg + 5] = dt * 2.0 * (-tx1 * r43 - ty1 - tz1) * (c34 * tmp2 * u2)
            da[bg + 6] = 1.0 + dt * 2.0 * c34 * tmp1 * (tx1 * r43 + ty1 + tz1)
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 7] = 0.0
            da[bg + 8] = 0.0
            da[bg + 9] = 0.0

            da[bg + 10] = dt * 2.0 * (-tx1 - ty1 * r43 - tz1) * (c34 * tmp2 * u3)
            da[bg + 11] = 0.0
            da[bg + 12] = 1.0 + dt * 2.0 * c34 * tmp1 * (tx1 + ty1 * r43 + tz1)
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 13] = 0.0
            da[bg + 14] = 0.0

            da[bg + 15] = dt * 2.0 * (-tx1 - ty1 - tz1 * r43) * (c34 * tmp2 * u4)
            da[bg + 16] = 0.0
            da[bg + 17] = 0.0
            da[bg + 18] = 1.0 + dt * 2.0 * c34 * tmp1 * (tx1 + ty1 + tz1 * r43)
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)
            da[bg + 19] = 0.0

            da[bg + 20] = -dt * 2.0 *
                (((tx1 * (r43 * c34 - c1345) + ty1 * (c34 - c1345)
                    + tz1 * (c34 - c1345)) * (u2 * u2)
                + (tx1 * (c34 - c1345) + ty1 * (r43 * c34 - c1345)
                    + tz1 * (c34 - c1345)) * (u3 * u3)
                + (tx1 * (c34 - c1345) + ty1 * (c34 - c1345)
                    + tz1 * (r43 * c34 - c1345)) * (u4 * u4)) * tmp3
                + (tx1 + ty1 + tz1) * c1345 * tmp2 * u5)
            da[bg + 21] = dt * 2.0 * (tx1 * (r43 * c34 - c1345)
                + ty1 * (c34 - c1345) + tz1 * (c34 - c1345)) * tmp2 * u2
            da[bg + 22] = dt * 2.0 * (tx1 * (c34 - c1345)
                + ty1 * (r43 * c34 - c1345) + tz1 * (c34 - c1345)) * tmp2 * u3
            da[bg + 23] = dt * 2.0 * (tx1 * (c34 - c1345)
                + ty1 * (c34 - c1345) + tz1 * (r43 * c34 - c1345)) * tmp2 * u4
            da[bg + 24] = 1.0 + dt * 2.0 * (tx1 + ty1 + tz1) * c1345 * tmp1
                + dt * 2.0 * (tx1 * 0.75 + ty1 * 0.75 + tz1 * 1.0)

            // first block sub-diagonal, from i+1
            let o1 = uk + 5
            let s1 = sk + 1
            let t1 = rh[s1]
            let t2 = t1 * t1
            let t3 = t1 * t2
            let a2 = u[o1 + 1]
            let a3 = u[o1 + 2]
            let a4 = u[o1 + 3]
            let a5 = u[o1 + 4]
            let q1 = qsa[s1]

            aa[bg] = -dt * tx1 * 0.75
            aa[bg + 1] = dt * tx2
            aa[bg + 2] = 0.0
            aa[bg + 3] = 0.0
            aa[bg + 4] = 0.0

            aa[bg + 5] = dt * tx2 * (-(a2 * t1) * (a2 * t1) + lu_c2 * q1 * t1)
                - dt * tx1 * (-r43 * c34 * t2 * a2)
            aa[bg + 6] = dt * tx2 * ((2.0 - lu_c2) * (a2 * t1))
                - dt * tx1 * (r43 * c34 * t1) - dt * tx1 * 0.75
            aa[bg + 7] = dt * tx2 * (-lu_c2 * (a3 * t1))
            aa[bg + 8] = dt * tx2 * (-lu_c2 * (a4 * t1))
            aa[bg + 9] = dt * tx2 * lu_c2

            aa[bg + 10] = dt * tx2 * (-(a2 * a3) * t2)
                - dt * tx1 * (-c34 * t2 * a3)
            aa[bg + 11] = dt * tx2 * (a3 * t1)
            aa[bg + 12] = dt * tx2 * (a2 * t1) - dt * tx1 * (c34 * t1)
                - dt * tx1 * 0.75
            aa[bg + 13] = 0.0
            aa[bg + 14] = 0.0

            aa[bg + 15] = dt * tx2 * (-(a2 * a4) * t2)
                - dt * tx1 * (-c34 * t2 * a4)
            aa[bg + 16] = dt * tx2 * (a4 * t1)
            aa[bg + 17] = 0.0
            aa[bg + 18] = dt * tx2 * (a2 * t1) - dt * tx1 * (c34 * t1)
                - dt * tx1 * 0.75
            aa[bg + 19] = 0.0

            aa[bg + 20] = dt * tx2 * ((lu_c2 * 2.0 * q1 - lu_c1 * a5) * (a2 * t2))
                - dt * tx1 *
                (-(r43 * c34 - c1345) * t3 * (a2 * a2)
                    - (c34 - c1345) * t3 * (a3 * a3)
                    - (c34 - c1345) * t3 * (a4 * a4)
                    - c1345 * t2 * a5)
            aa[bg + 21] = dt * tx2 *
                (lu_c1 * (a5 * t1) - lu_c2 * (a2 * a2 * t2 + q1 * t1))
                - dt * tx1 * (r43 * c34 - c1345) * t2 * a2
            aa[bg + 22] = dt * tx2 * (-lu_c2 * (a3 * a2) * t2)
                - dt * tx1 * (c34 - c1345) * t2 * a3
            aa[bg + 23] = dt * tx2 * (-lu_c2 * (a4 * a2) * t2)
                - dt * tx1 * (c34 - c1345) * t2 * a4
            aa[bg + 24] = dt * tx2 * (lu_c1 * (a2 * t1))
                - dt * tx1 * c1345 * t1 - dt * tx1 * 0.75

            // second block sub-diagonal, from j+1
            let o2 = uk + 65
            let s2 = sk + 13
            let w1 = rh[s2]
            let w2 = w1 * w1
            let w3 = w1 * w2
            let b2 = u[o2 + 1]
            let b3 = u[o2 + 2]
            let b4 = u[o2 + 3]
            let b5 = u[o2 + 4]
            let q2 = qsa[s2]

            ba[bg] = -dt * ty1 * 0.75
            ba[bg + 1] = 0.0
            ba[bg + 2] = dt * ty2
            ba[bg + 3] = 0.0
            ba[bg + 4] = 0.0

            ba[bg + 5] = dt * ty2 * (-(b2 * b3) * w2)
                - dt * ty1 * (-c34 * w2 * b2)
            ba[bg + 6] = dt * ty2 * (b3 * w1) - dt * ty1 * (c34 * w1)
                - dt * ty1 * 0.75
            ba[bg + 7] = dt * ty2 * (b2 * w1)
            ba[bg + 8] = 0.0
            ba[bg + 9] = 0.0

            ba[bg + 10] = dt * ty2 * (-(b3 * w1) * (b3 * w1) + lu_c2 * (q2 * w1))
                - dt * ty1 * (-r43 * c34 * w2 * b3)
            ba[bg + 11] = dt * ty2 * (-lu_c2 * (b2 * w1))
            ba[bg + 12] = dt * ty2 * ((2.0 - lu_c2) * (b3 * w1))
                - dt * ty1 * (r43 * c34 * w1) - dt * ty1 * 0.75
            ba[bg + 13] = dt * ty2 * (-lu_c2 * (b4 * w1))
            ba[bg + 14] = dt * ty2 * lu_c2

            ba[bg + 15] = dt * ty2 * (-(b3 * b4) * w2)
                - dt * ty1 * (-c34 * w2 * b4)
            ba[bg + 16] = 0.0
            ba[bg + 17] = dt * ty2 * (b4 * w1)
            ba[bg + 18] = dt * ty2 * (b3 * w1) - dt * ty1 * (c34 * w1)
                - dt * ty1 * 0.75
            ba[bg + 19] = 0.0

            ba[bg + 20] = dt * ty2 * ((lu_c2 * 2.0 * q2 - lu_c1 * b5) * (b3 * w2))
                - dt * ty1 *
                (-(c34 - c1345) * w3 * (b2 * b2)
                    - (r43 * c34 - c1345) * w3 * (b3 * b3)
                    - (c34 - c1345) * w3 * (b4 * b4)
                    - c1345 * w2 * b5)
            ba[bg + 21] = dt * ty2 * (-lu_c2 * (b2 * b3) * w2)
                - dt * ty1 * (c34 - c1345) * w2 * b2
            ba[bg + 22] = dt * ty2 *
                (lu_c1 * (b5 * w1) - lu_c2 * (q2 * w1 + b3 * b3 * w2))
                - dt * ty1 * (r43 * c34 - c1345) * w2 * b3
            ba[bg + 23] = dt * ty2 * (-lu_c2 * (b3 * b4) * w2)
                - dt * ty1 * (c34 - c1345) * w2 * b4
            ba[bg + 24] = dt * ty2 * (lu_c1 * (b3 * w1))
                - dt * ty1 * c1345 * w1 - dt * ty1 * 0.75

            // third block sub-diagonal, from k+1
            let o3 = uk + 845
            let s3 = sk + 169
            let v1 = rh[s3]
            let v2 = v1 * v1
            let v3 = v1 * v2
            let c2x = u[o3 + 1]
            let c3x = u[o3 + 2]
            let c4x = u[o3 + 3]
            let c5x = u[o3 + 4]
            let q3 = qsa[s3]

            ca[bg] = -dt * tz1 * 1.0
            ca[bg + 1] = 0.0
            ca[bg + 2] = 0.0
            ca[bg + 3] = dt * tz2
            ca[bg + 4] = 0.0

            ca[bg + 5] = dt * tz2 * (-(c2x * c4x) * v2)
                - dt * tz1 * (-c34 * v2 * c2x)
            ca[bg + 6] = dt * tz2 * (c4x * v1) - dt * tz1 * c34 * v1
                - dt * tz1 * 1.0
            ca[bg + 7] = 0.0
            ca[bg + 8] = dt * tz2 * (c2x * v1)
            ca[bg + 9] = 0.0

            ca[bg + 10] = dt * tz2 * (-(c3x * c4x) * v2)
                - dt * tz1 * (-c34 * v2 * c3x)
            ca[bg + 11] = 0.0
            ca[bg + 12] = dt * tz2 * (c4x * v1) - dt * tz1 * (c34 * v1)
                - dt * tz1 * 1.0
            ca[bg + 13] = dt * tz2 * (c3x * v1)
            ca[bg + 14] = 0.0

            ca[bg + 15] = dt * tz2 * (-(c4x * v1) * (c4x * v1) + lu_c2 * (q3 * v1))
                - dt * tz1 * (-r43 * c34 * v2 * c4x)
            ca[bg + 16] = dt * tz2 * (-lu_c2 * (c2x * v1))
            ca[bg + 17] = dt * tz2 * (-lu_c2 * (c3x * v1))
            ca[bg + 18] = dt * tz2 * (2.0 - lu_c2) * (c4x * v1)
                - dt * tz1 * (r43 * c34 * v1) - dt * tz1 * 1.0
            ca[bg + 19] = dt * tz2 * lu_c2

            ca[bg + 20] = dt * tz2 * ((lu_c2 * 2.0 * q3 - lu_c1 * c5x) * (c4x * v2))
                - dt * tz1 *
                (-(c34 - c1345) * v3 * (c2x * c2x)
                    - (c34 - c1345) * v3 * (c3x * c3x)
                    - (r43 * c34 - c1345) * v3 * (c4x * c4x)
                    - c1345 * v2 * c5x)
            ca[bg + 21] = dt * tz2 * (-lu_c2 * (c2x * c4x) * v2)
                - dt * tz1 * (c34 - c1345) * v2 * c2x
            ca[bg + 22] = dt * tz2 * (-lu_c2 * (c3x * c4x) * v2)
                - dt * tz1 * (c34 - c1345) * v2 * c3x
            ca[bg + 23] = dt * tz2 *
                (lu_c1 * (c5x * v1) - lu_c2 * (q3 * v1 + c4x * c4x * v2))
                - dt * tz1 * (r43 * c34 - c1345) * v2 * c4x
            ca[bg + 24] = dt * tz2 * (lu_c1 * (c4x * v1))
                - dt * tz1 * c1345 * v1 - dt * tz1 * 1.0

            i = i + 1
        }
        j = j + 1
    }
}
// ---------------------------------------------------------------------
// blts: block lower-triangular solve for plane k.
//   rsd <- (L^-1) rsd, using lu_a (k-1), lu_b (j-1), lu_c (i-1), lu_d.
// ---------------------------------------------------------------------
function lu_blts(k: integer) -> unit {
    let v = lu_rsd
    let ldz = lu_a
    let ldy = lu_b
    let ldx = lu_c
    let da = lu_d
    let tm = lu_tmat
    let tv = lu_tv
    let omega = lu_omega

    let mutable j = 2
    while j <= 11 {
        let mutable i = 2
        while i <= 11 {
            let bg = 25 * (i - 1) + 325 * (j - 1)
            let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
            let om = o - 845
            let mutable m = 0
            while m < 5 {
                v[o + m] = v[o + m] - omega * (ldz[bg + 5 * m] * v[om]
                    + ldz[bg + 5 * m + 1] * v[om + 1]
                    + ldz[bg + 5 * m + 2] * v[om + 2]
                    + ldz[bg + 5 * m + 3] * v[om + 3]
                    + ldz[bg + 5 * m + 4] * v[om + 4])
                m = m + 1
            }
            i = i + 1
        }
        j = j + 1
    }

    j = 2
    while j <= 11 {
        let mutable i = 2
        while i <= 11 {
            let bg = 25 * (i - 1) + 325 * (j - 1)
            let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
            let oj = o - 65
            let oi = o - 5
            let mutable m = 0
            while m < 5 {
                tv[m] = v[o + m] - omega * (ldy[bg + 5 * m] * v[oj]
                    + ldx[bg + 5 * m] * v[oi]
                    + ldy[bg + 5 * m + 1] * v[oj + 1]
                    + ldx[bg + 5 * m + 1] * v[oi + 1]
                    + ldy[bg + 5 * m + 2] * v[oj + 2]
                    + ldx[bg + 5 * m + 2] * v[oi + 2]
                    + ldy[bg + 5 * m + 3] * v[oj + 3]
                    + ldx[bg + 5 * m + 3] * v[oi + 3]
                    + ldy[bg + 5 * m + 4] * v[oj + 4]
                    + ldx[bg + 5 * m + 4] * v[oi + 4])
                m = m + 1
            }

            // diagonal block: forward elimination
            let mutable r = 0
            while r < 5 {
                let mutable c = 0
                while c < 5 {
                    tm[5 * r + c] = da[bg + 5 * r + c]
                    c = c + 1
                }
                r = r + 1
            }
            let mutable p = 0
            while p < 4 {
                let tmp1 = 1.0 / tm[5 * p + p]
                let mutable r2 = p + 1
                while r2 < 5 {
                    let tmp = tmp1 * tm[5 * r2 + p]
                    let mutable c2 = p + 1
                    while c2 < 5 {
                        tm[5 * r2 + c2] = tm[5 * r2 + c2]
                            - tmp * tm[5 * p + c2]
                        c2 = c2 + 1
                    }
                    tv[r2] = tv[r2] - tv[p] * tmp
                    r2 = r2 + 1
                }
                p = p + 1
            }

            // back substitution
            let mutable rr = 4
            while rr >= 0 {
                let mutable s = tv[rr]
                let mutable c3 = rr + 1
                while c3 < 5 {
                    s = s - tm[5 * rr + c3] * v[o + c3]
                    c3 = c3 + 1
                }
                v[o + rr] = s / tm[5 * rr + rr]
                rr = rr - 1
            }
            i = i + 1
        }
        j = j + 1
    }
}

// ---------------------------------------------------------------------
// buts: block upper-triangular solve for plane k.
//   rsd <- rsd - (U^-1) rsd, using lu_d, lu_a (i+1), lu_b (j+1), lu_c (k+1).
//   tvb(m,i,j) at (m-1) + 5*(i-1) + 65*(j-1).
// ---------------------------------------------------------------------
function lu_buts(k: integer) -> unit {
    let v = lu_rsd
    let udx = lu_a
    let udy = lu_b
    let udz = lu_c
    let da = lu_d
    let tm = lu_tmat
    let tvb = lu_tvb
    let omega = lu_omega

    let mutable j = 11
    while j >= 2 {
        let mutable i = 11
        while i >= 2 {
            let bg = 25 * (i - 1) + 325 * (j - 1)
            let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
            let op = o + 845
            let tb = 5 * (i - 1) + 65 * (j - 1)
            let mutable m = 0
            while m < 5 {
                tvb[tb + m] = omega * (udz[bg + 5 * m] * v[op]
                    + udz[bg + 5 * m + 1] * v[op + 1]
                    + udz[bg + 5 * m + 2] * v[op + 2]
                    + udz[bg + 5 * m + 3] * v[op + 3]
                    + udz[bg + 5 * m + 4] * v[op + 4])
                m = m + 1
            }
            i = i - 1
        }
        j = j - 1
    }

    j = 11
    while j >= 2 {
        let mutable i = 11
        while i >= 2 {
            let bg = 25 * (i - 1) + 325 * (j - 1)
            let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
            let oj = o + 65
            let oi = o + 5
            let tb = 5 * (i - 1) + 65 * (j - 1)
            let mutable m = 0
            while m < 5 {
                tvb[tb + m] = tvb[tb + m] + omega * (udy[bg + 5 * m] * v[oj]
                    + udx[bg + 5 * m] * v[oi]
                    + udy[bg + 5 * m + 1] * v[oj + 1]
                    + udx[bg + 5 * m + 1] * v[oi + 1]
                    + udy[bg + 5 * m + 2] * v[oj + 2]
                    + udx[bg + 5 * m + 2] * v[oi + 2]
                    + udy[bg + 5 * m + 3] * v[oj + 3]
                    + udx[bg + 5 * m + 3] * v[oi + 3]
                    + udy[bg + 5 * m + 4] * v[oj + 4]
                    + udx[bg + 5 * m + 4] * v[oi + 4])
                m = m + 1
            }

            let mutable r = 0
            while r < 5 {
                let mutable c = 0
                while c < 5 {
                    tm[5 * r + c] = da[bg + 5 * r + c]
                    c = c + 1
                }
                r = r + 1
            }
            let mutable p = 0
            while p < 4 {
                let tmp1 = 1.0 / tm[5 * p + p]
                let mutable r2 = p + 1
                while r2 < 5 {
                    let tmp = tmp1 * tm[5 * r2 + p]
                    let mutable c2 = p + 1
                    while c2 < 5 {
                        tm[5 * r2 + c2] = tm[5 * r2 + c2]
                            - tmp * tm[5 * p + c2]
                        c2 = c2 + 1
                    }
                    tvb[tb + r2] = tvb[tb + r2] - tvb[tb + p] * tmp
                    r2 = r2 + 1
                }
                p = p + 1
            }

            let mutable rr = 4
            while rr >= 0 {
                let mutable s = tvb[tb + rr]
                let mutable c3 = rr + 1
                while c3 < 5 {
                    s = s - tm[5 * rr + c3] * tvb[tb + c3]
                    c3 = c3 + 1
                }
                tvb[tb + rr] = s / tm[5 * rr + rr]
                rr = rr - 1
            }

            let mutable m2 = 0
            while m2 < 5 {
                v[o + m2] = v[o + m2] - tvb[tb + m2]
                m2 = m2 + 1
            }
            i = i - 1
        }
        j = j - 1
    }
}

// ---------------------------------------------------------------------
// ssor: pseudo-time SSOR iterations.
// ---------------------------------------------------------------------
function lu_ssor(niter: integer) -> unit {
    let tmp = 1.0 / (lu_omega * (2.0 - lu_omega))
    let u2 = lu_u
    let rsd2 = lu_rsd

    let mutable idx = 0
    while idx < 3900 {
        lu_a[idx] = 0.0
        lu_b[idx] = 0.0
        lu_c[idx] = 0.0
        lu_d[idx] = 0.0
        idx = idx + 1
    }

    lu_rhs()
    lu_l2norm()

    let mutable istep = 1
    while istep <= niter {
        if (istep % 20 == 0 || istep == 50 || istep == 1) && niter > 1 {
            println(" Time step    " + to_string(istep))
        }

        let mutable k = 2
        while k <= 11 {
            let mutable j = 2
            while j <= 11 {
                let mutable i = 2
                while i <= 11 {
                    let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                    let mutable m = 0
                    while m < 5 {
                        rsd2[o + m] = lu_dt * rsd2[o + m]
                        m = m + 1
                    }
                    i = i + 1
                }
                j = j + 1
            }
            k = k + 1
        }

        k = 2
        while k <= 11 {
            lu_jacld(k)
            lu_blts(k)
            k = k + 1
        }

        k = 11
        while k >= 2 {
            lu_jacu(k)
            lu_buts(k)
            k = k - 1
        }

        k = 2
        while k <= 11 {
            let mutable j = 2
            while j <= 11 {
                let mutable i = 2
                while i <= 11 {
                    let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                    let mutable m = 0
                    while m < 5 {
                        u2[o + m] = u2[o + m] + tmp * rsd2[o + m]
                        m = m + 1
                    }
                    i = i + 1
                }
                j = j + 1
            }
            k = k + 1
        }

        lu_rhs()

        if istep % 50 == 0 || istep == 50 {
            lu_l2norm()
        }

        if lu_rsdnm[0] < 1.0e-8 && lu_rsdnm[1] < 1.0e-8
            && lu_rsdnm[2] < 1.0e-8 && lu_rsdnm[3] < 1.0e-8
            && lu_rsdnm[4] < 1.0e-8 {
            println(" convergence was achieved after "
                + to_string(istep) + " pseudo-time steps")
            break
        }

        istep = istep + 1
    }
}

// ---------------------------------------------------------------------
// error: RMS difference between computed and exact solutions.
// ---------------------------------------------------------------------
function lu_error() -> unit {
    let u2 = lu_u
    let mutable m = 0
    while m < 5 {
        lu_errnm[m] = 0.0
        m = m + 1
    }

    let mutable k = 2
    while k <= 11 {
        let mutable j = 2
        while j <= 11 {
            let mutable i = 2
            while i <= 11 {
                lu_exact(i, j, k)
                let o = 5 * (i - 1) + 65 * (j - 1) + 845 * (k - 1)
                let mutable mm = 0
                while mm < 5 {
                    let t = lu_dtmp[mm] - u2[o + mm]
                    lu_errnm[mm] = lu_errnm[mm] + t * t
                    mm = mm + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    m = 0
    while m < 5 {
        lu_errnm[m] = sqrt(lu_errnm[m] / 1000.0)
        m = m + 1
    }
}

// ---------------------------------------------------------------------
// pintgr: surface integral of pressure over the domain boundary.
// phi1/phi2 stored at i + 14*j.
// ---------------------------------------------------------------------
function lu_pintgr() -> unit {
    let u2 = lu_u
    let p1 = lu_phi1
    let p2 = lu_phi2

    // frc1: k=3 and k=11 faces (i,j)
    let mutable idx = 0
    while idx < 256 {
        p1[idx] = 0.0
        p2[idx] = 0.0
        idx = idx + 1
    }
    let mutable j = 2
    while j <= 10 {
        let mutable i = 2
        while i <= 11 {
            let o3 = 5 * (i - 1) + 65 * (j - 1) + 845 * 2
            let o11 = 5 * (i - 1) + 65 * (j - 1) + 845 * 10
            p1[i + 14 * j] = lu_c2 * (u2[o3 + 4]
                - 0.5 * (u2[o3 + 1] * u2[o3 + 1] + u2[o3 + 2] * u2[o3 + 2]
                    + u2[o3 + 3] * u2[o3 + 3]) / u2[o3])
            p2[i + 14 * j] = lu_c2 * (u2[o11 + 4]
                - 0.5 * (u2[o11 + 1] * u2[o11 + 1]
                    + u2[o11 + 2] * u2[o11 + 2]
                    + u2[o11 + 3] * u2[o11 + 3]) / u2[o11])
            i = i + 1
        }
        j = j + 1
    }

    let mutable frc1 = 0.0
    j = 2
    while j <= 9 {
        let mutable i = 2
        while i <= 10 {
            frc1 = frc1 + (p1[i + 14 * j] + p1[i + 1 + 14 * j]
                + p1[i + 14 * (j + 1)] + p1[i + 1 + 14 * (j + 1)]
                + p2[i + 14 * j] + p2[i + 1 + 14 * j]
                + p2[i + 14 * (j + 1)] + p2[i + 1 + 14 * (j + 1)])
            i = i + 1
        }
        j = j + 1
    }
    frc1 = lu_dxi * lu_deta * frc1

    // frc2: j=2 and j=10 faces (i,k)
    idx = 0
    while idx < 256 {
        p1[idx] = 0.0
        p2[idx] = 0.0
        idx = idx + 1
    }
    let mutable k = 3
    while k <= 11 {
        let mutable i = 2
        while i <= 11 {
            let o2 = 5 * (i - 1) + 65 * 1 + 845 * (k - 1)
            let o10 = 5 * (i - 1) + 65 * 9 + 845 * (k - 1)
            p1[i + 14 * k] = lu_c2 * (u2[o2 + 4]
                - 0.5 * (u2[o2 + 1] * u2[o2 + 1] + u2[o2 + 2] * u2[o2 + 2]
                    + u2[o2 + 3] * u2[o2 + 3]) / u2[o2])
            p2[i + 14 * k] = lu_c2 * (u2[o10 + 4]
                - 0.5 * (u2[o10 + 1] * u2[o10 + 1]
                    + u2[o10 + 2] * u2[o10 + 2]
                    + u2[o10 + 3] * u2[o10 + 3]) / u2[o10])
            i = i + 1
        }
        k = k + 1
    }

    let mutable frc2 = 0.0
    k = 3
    while k <= 10 {
        let mutable i = 2
        while i <= 10 {
            frc2 = frc2 + (p1[i + 14 * k] + p1[i + 1 + 14 * k]
                + p1[i + 14 * (k + 1)] + p1[i + 1 + 14 * (k + 1)]
                + p2[i + 14 * k] + p2[i + 1 + 14 * k]
                + p2[i + 14 * (k + 1)] + p2[i + 1 + 14 * (k + 1)])
            i = i + 1
        }
        k = k + 1
    }
    frc2 = lu_dxi * lu_dzeta * frc2

    // frc3: i=2 and i=11 faces (j,k)
    idx = 0
    while idx < 256 {
        p1[idx] = 0.0
        p2[idx] = 0.0
        idx = idx + 1
    }
    k = 3
    while k <= 11 {
        let mutable j = 2
        while j <= 10 {
            let o2 = 5 * 1 + 65 * (j - 1) + 845 * (k - 1)
            let o11 = 5 * 10 + 65 * (j - 1) + 845 * (k - 1)
            p1[j + 14 * k] = lu_c2 * (u2[o2 + 4]
                - 0.5 * (u2[o2 + 1] * u2[o2 + 1] + u2[o2 + 2] * u2[o2 + 2]
                    + u2[o2 + 3] * u2[o2 + 3]) / u2[o2])
            p2[j + 14 * k] = lu_c2 * (u2[o11 + 4]
                - 0.5 * (u2[o11 + 1] * u2[o11 + 1]
                    + u2[o11 + 2] * u2[o11 + 2]
                    + u2[o11 + 3] * u2[o11 + 3]) / u2[o11])
            j = j + 1
        }
        k = k + 1
    }

    let mutable frc3 = 0.0
    k = 3
    while k <= 10 {
        let mutable j = 2
        while j <= 9 {
            frc3 = frc3 + (p1[j + 14 * k] + p1[j + 1 + 14 * k]
                + p1[j + 14 * (k + 1)] + p1[j + 1 + 14 * (k + 1)]
                + p2[j + 14 * k] + p2[j + 1 + 14 * k]
                + p2[j + 14 * (k + 1)] + p2[j + 1 + 14 * (k + 1)])
            j = j + 1
        }
        k = k + 1
    }
    frc3 = lu_deta * lu_dzeta * frc3

    lu_frc = 0.25 * (frc1 + frc2 + frc3)
}

// ---------------------------------------------------------------------
// verify + main
// ---------------------------------------------------------------------
function lu_verify() -> unit {
    let xcrref = array_filled_double(5, 1.6196343210976702e-02)
    xcrref[1] = 2.1976745164821318e-03
    xcrref[2] = 1.5179927653399185e-03
    xcrref[3] = 1.5029584435994323e-03
    xcrref[4] = 3.4264073155896461e-02
    let xceref = array_filled_double(5, 6.4223319957960924e-04)
    xceref[1] = 8.4144342047347926e-05
    xceref[2] = 5.8588269616485186e-05
    xceref[3] = 5.8474222595157350e-05
    xceref[4] = 1.3103347914111294e-03
    let xciref = 7.8418928865937083e+00

    let mutable verified = 1
    if fabs(lu_dt - 0.5) > 1.0e-8 { verified = 0 }
    let mutable m = 0
    while m < 5 {
        let d1 = fabs((lu_rsdnm[m] - xcrref[m]) / xcrref[m])
        let d2 = fabs((lu_errnm[m] - xceref[m]) / xceref[m])
        if d1 > 1.0e-8 { verified = 0 }
        if d2 > 1.0e-8 { verified = 0 }
        m = m + 1
    }
    if fabs((lu_frc - xciref) / xciref) > 1.0e-8 { verified = 0 }

    println(" Verification being performed for class S")
    println(" accuracy setting for epsilon =  0.1000000000000E-07")
    println(" Comparison of RMS-norms of residual")
    m = 0
    while m < 5 {
        println(" RMS residual " + to_string(m + 1) + " "
            + format_float(lu_rsdnm[m], 17))
        m = m + 1
    }
    println(" Comparison of RMS-norms of solution error")
    m = 0
    while m < 5 {
        println(" RMS error " + to_string(m + 1) + " "
            + format_float(lu_errnm[m], 17))
        m = m + 1
    }
    println(" Comparison of surface integral")
    println(" surface integral " + format_float(lu_frc, 17))
    if verified == 1 {
        println(" Verification = SUCCESSFUL")
    } else {
        println(" Verification = UNSUCCESSFUL")
    }
}

function main() -> integer {
    lu_setcoeff()
    lu_setbv()
    lu_setiv()
    lu_erhs()
    lu_ssor(1)
    lu_setbv()
    lu_setiv()

    println("")
    println(" NAS Parallel Benchmarks (NPB3.3-SER) - LU Benchmark")
    println("")
    println(" Size:   12x  12x  12")
    println(" Iterations:   50")
    println("")

    lu_ssor(50)
    lu_error()
    lu_pintgr()
    lu_verify()
    return 0
}
