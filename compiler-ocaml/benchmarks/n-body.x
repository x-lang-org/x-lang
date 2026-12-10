// N-body benchmark (Computer Language Benchmarks Game).
// Same initial conditions, timestep and 9-digit output as
// tests/benchmarks_game/c/n-body.c (1000 steps). Bodies are kept in
// parallel float lists (x, y, z, vx, vy, vz, mass) for the native backend.

function print_fixed(x: float, digits: integer) -> unit {
    let sign = if x < 0.0 { "-" } else { "" }
    let ax = if x < 0.0 { -x } else { x }
    let mutable scale_f = 1.0
    let mutable i = 0
    while i < digits {
        scale_f = scale_f * 10.0
        i = i + 1
    }
    let scaled = (floor(ax * scale_f + 0.5)) as integer
    let scale_i = scale_f as integer
    print(sign)
    let ip = scaled / scale_i
    print(ip)
    print(".")
    let mutable frac = scaled % scale_i
    let mutable divisor = scale_i
    let mutable d = digits
    while d > 0 {
        divisor = divisor / 10
        print(frac / divisor)
        frac = frac % divisor
        d = d - 1
    }
    println("")
}

function energy(xs, ys, zs, vxs, vys, vzs, ms) -> float {
    let n = xs.length
    let mutable e = 0.0
    let mutable i = 0
    while i < n {
        e = e + 0.5 * ms[i] * (vxs[i] * vxs[i] + vys[i] * vys[i] + vzs[i] * vzs[i])
        let mutable j = i + 1
        while j < n {
            let dx = xs[i] - xs[j]
            let dy = ys[i] - ys[j]
            let dz = zs[i] - zs[j]
            let distance = sqrt(dx * dx + dy * dy + dz * dz)
            e = e - (ms[i] * ms[j]) / distance
            j = j + 1
        }
        i = i + 1
    }
    e
}

function advance(xs, ys, zs, vxs, vys, vzs, ms, dt: float) -> unit {
    let n = xs.length
    let mutable i = 0
    while i < n {
        let mutable j = i + 1
        while j < n {
            let dx = xs[i] - xs[j]
            let dy = ys[i] - ys[j]
            let dz = zs[i] - zs[j]
            let dist_sq = dx * dx + dy * dy + dz * dz
            let distance = sqrt(dist_sq)
            let mag = dt / (dist_sq * distance)
            vxs[i] = vxs[i] - dx * ms[j] * mag
            vys[i] = vys[i] - dy * ms[j] * mag
            vzs[i] = vzs[i] - dz * ms[j] * mag
            vxs[j] = vxs[j] + dx * ms[i] * mag
            vys[j] = vys[j] + dy * ms[i] * mag
            vzs[j] = vzs[j] + dz * ms[i] * mag
            j = j + 1
        }
        i = i + 1
    }
    let mutable k = 0
    while k < n {
        xs[k] = xs[k] + dt * vxs[k]
        ys[k] = ys[k] + dt * vys[k]
        zs[k] = zs[k] + dt * vzs[k]
        k = k + 1
    }
}

function main() -> integer {
    let pi = 3.141592653589793
    let solar_mass = 4.0 * pi * pi
    let days_per_year = 365.24

    let xs = [0.0, 4.84143144246472090, 8.34336671824457987, 12.8943695621391310, 15.3796971141409417]
    let ys = [0.0, -1.16032004402742839, 4.12479856412430479, -15.1111514016986312, -25.9193146099879641]
    let zs = [0.0, -0.103622044471123109, -0.403523417114321381, -0.223307578892655734, 0.179258772950371181]
    let vxs = [0.0, 0.00166007664274403694 * days_per_year, -0.00276742510726862411 * days_per_year, 0.00296460137564761618 * days_per_year, 0.00268067772490389322 * days_per_year]
    let vys = [0.0, 0.00769901118419740425 * days_per_year, 0.00499852801234917238 * days_per_year, 0.00237847173959480950 * days_per_year, 0.00162824170038242295 * days_per_year]
    let vzs = [0.0, -0.0000690460016972063023 * days_per_year, 0.0000230417297573763929 * days_per_year, -0.0000296589568540237556 * days_per_year, -0.0000951592254519715870 * days_per_year]
    let ms = [solar_mass, 0.000954791938424326609 * solar_mass, 0.000285885980666130812 * solar_mass, 0.0000436624404335156298 * solar_mass, 0.0000515138902046611451 * solar_mass]

    // the sun's velocity compensates the total momentum (as in the
    // canonical initial conditions)
    let mutable px = 0.0
    let mutable py = 0.0
    let mutable pz = 0.0
    let mutable k0 = 0
    while k0 < 5 {
        px = px + vxs[k0] * ms[k0]
        py = py + vys[k0] * ms[k0]
        pz = pz + vzs[k0] * ms[k0]
        k0 = k0 + 1
    }
    vxs[0] = -px / solar_mass
    vys[0] = -py / solar_mass
    vzs[0] = -pz / solar_mass

    print_fixed(energy(xs, ys, zs, vxs, vys, vzs, ms), 9)

    let mutable step = 0
    while step < 1000 {
        advance(xs, ys, zs, vxs, vys, vzs, ms, 0.01)
        step = step + 1
    }

    print_fixed(energy(xs, ys, zs, vxs, vys, vzs, ms), 9)
    0
}
