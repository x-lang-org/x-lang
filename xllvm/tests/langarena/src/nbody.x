// LangArena: CLBG::Nbody (port of the LangArena C reference, MIT).
// Five planets, 1000 steps per run, 24,000 runs total.  The body state
// carries across warm-up and measured runs; the checksum compares the
// energy before and after the whole sequence.
import helper

let nb_x = array_filled_double(5, 0.0)
let nb_y = array_filled_double(5, 0.0)
let nb_z = array_filled_double(5, 0.0)
let nb_vx = array_filled_double(5, 0.0)
let nb_vy = array_filled_double(5, 0.0)
let nb_vz = array_filled_double(5, 0.0)
let nb_mass = array_filled_double(5, 0.0)
let nb_pi = 3.14159265358979323846
let nb_solar_mass = 4.0 * 3.14159265358979323846 * 3.14159265358979323846
let nb_days = 365.24
let mutable nb_energy_before = 0.0

function nb_init(i: integer, x: Float, y: Float, z: Float, vx: Float,
                 vy: Float, vz: Float, mass: Float) -> unit {
    nb_x[i] = x
    nb_y[i] = y
    nb_z[i] = z
    nb_vx[i] = vx * nb_days
    nb_vy[i] = vy * nb_days
    nb_vz[i] = vz * nb_days
    nb_mass[i] = mass * nb_solar_mass
    return
}

function nb_energy() -> Float {
    let mutable e = 0.0
    let mutable i = 0
    while i < 5 {
        e = e + 0.5 * nb_mass[i] * (nb_vx[i] * nb_vx[i] + nb_vy[i] * nb_vy[i] +
                                    nb_vz[i] * nb_vz[i])
        let mutable j = i + 1
        while j < 5 {
            let dx = nb_x[i] - nb_x[j]
            let dy = nb_y[i] - nb_y[j]
            let dz = nb_z[i] - nb_z[j]
            let distance = sqrt(dx * dx + dy * dy + dz * dz)
            e = e - (nb_mass[i] * nb_mass[j]) / distance
            j = j + 1
        }
        i = i + 1
    }
    return e
}

function nb_offset_momentum() -> unit {
    let mutable px = 0.0
    let mutable py = 0.0
    let mutable pz = 0.0
    let mutable i = 0
    while i < 5 {
        px = px + nb_vx[i] * nb_mass[i]
        py = py + nb_vy[i] * nb_mass[i]
        pz = pz + nb_vz[i] * nb_mass[i]
        i = i + 1
    }
    nb_vx[0] = -px / nb_solar_mass
    nb_vy[0] = -py / nb_solar_mass
    nb_vz[0] = -pz / nb_solar_mass
    return
}

function nb_move_from_i(dt: Float, start: integer) -> unit {
    let b1 = start - 1
    let mutable j = start
    while j < 5 {
        let dx = nb_x[b1] - nb_x[j]
        let dy = nb_y[b1] - nb_y[j]
        let dz = nb_z[b1] - nb_z[j]
        let distance_sq = dx * dx + dy * dy + dz * dz
        let distance = sqrt(distance_sq)
        let mag = dt / (distance * distance * distance)
        let b1_mass_mag = nb_mass[b1] * mag
        let b2_mass_mag = nb_mass[j] * mag
        nb_vx[b1] = nb_vx[b1] - dx * b2_mass_mag
        nb_vy[b1] = nb_vy[b1] - dy * b2_mass_mag
        nb_vz[b1] = nb_vz[b1] - dz * b2_mass_mag
        nb_vx[j] = nb_vx[j] + dx * b1_mass_mag
        nb_vy[j] = nb_vy[j] + dy * b1_mass_mag
        nb_vz[j] = nb_vz[j] + dz * b1_mass_mag
        j = j + 1
    }
    nb_x[b1] = nb_x[b1] + dt * nb_vx[b1]
    nb_y[b1] = nb_y[b1] + dt * nb_vy[b1]
    nb_z[b1] = nb_z[b1] + dt * nb_vz[b1]
    return
}

function nb_run() -> unit {
    let dt = 0.01
    let mutable n = 0
    while n < 1000 {
        let mutable i = 0
        while i < 5 {
            nb_move_from_i(dt, i + 1)
            i = i + 1
        }
        n = n + 1
    }
    return
}

function main() -> integer {
    nb_init(0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
    nb_init(1, 4.84143144246472090e+00, -1.16032004402742839e+00,
            -1.03622044471123109e-01, 1.66007664274403694e-03,
            7.69901118419740425e-03, -6.90460016972063023e-05,
            9.54791938424326609e-04)
    nb_init(2, 8.34336671824457987e+00, 4.12479856412430479e+00,
            -4.03523417114321381e-01, -2.76742510726862411e-03,
            4.99852801234917238e-03, 2.30417297573763929e-05,
            2.85885980666130812e-04)
    nb_init(3, 1.28943695621391310e+01, -1.51111514016986312e+01,
            -2.23307578892655734e-01, 2.96460137564761618e-03,
            2.37847173959480950e-03, -2.96589568540237556e-05,
            4.36624404335156298e-05)
    nb_init(4, 1.53796971148509165e+01, -2.59193146099879641e+01,
            1.79258772950371181e-01, 2.68067772490389322e-03,
            1.62824170038242295e-03, -9.51592254519715870e-05,
            5.15138902046611451e-05)
    nb_offset_momentum()
    nb_energy_before = nb_energy()
    let iterations = 20000
    let warmup = (iterations * 2) / 10
    let mutable run = 0
    while run < warmup + iterations {
        nb_run()
        run = run + 1
    }
    let energy_after = nb_energy()
    let cs_before = checksum_f64(nb_energy_before)
    let cs_after = checksum_f64(energy_after)
    print_checksum(((cs_before << 5) & cs_after) & 4294967295)
    return 0
}
