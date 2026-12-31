import math

record Body {
    x: float,
    y: float,
    z: float,
    vx: float,
    vy: float,
    vz: float,
    mass: float,
}

function energy(bs: [Body]) -> float {
    let mutable e = 0.0
    let n = bs.length()
    let mutable i = 0
    while i < n {
        let bi = bs[i]
        e += 0.5 * bi.mass * (bi.vx * bi.vx + bi.vy * bi.vy + bi.vz * bi.vz)
        let mutable j = i + 1
        while j < n {
            let bj = bs[j]
            let dx = bi.x - bj.x
            let dy = bi.y - bj.y
            let dz = bi.z - bj.z
            let dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            e -= (bi.mass * bj.mass) / dist
            j += 1
        }
        i += 1
    }
    return e
}

function advance(mutable bs: [Body], dt: float) {
    let n = bs.length()
    let mutable i = 0
    while i < n {
        let mutable bi = bs[i]
        let mutable j = i + 1
        while j < n {
            let mutable bj = bs[j]
            let dx = bi.x - bj.x
            let dy = bi.y - bj.y
            let dz = bi.z - bj.z
            let d2 = dx * dx + dy * dy + dz * dz
            let mag = dt / (d2 * math.sqrt(d2))
            let mj = bj.mass * mag
            let mi = bi.mass * mag
            bi.vx -= dx * mj
            bi.vy -= dy * mj
            bi.vz -= dz * mj
            bj.vx += dx * mi
            bj.vy += dy * mi
            bj.vz += dz * mi
            j += 1
        }
        i += 1
    }
    i = 0
    while i < n {
        let mutable b = bs[i]
        b.x += dt * b.vx
        b.y += dt * b.vy
        b.z += dt * b.vz
        i += 1
    }
}

function main() {
    let solar_mass = 39.47841760435743
    let days_per_year = 365.24
    let mutable bs: [Body] = []
    bs.push(Body(x: 0.0, y: 0.0, z: 0.0, vx: 0.0, vy: 0.0, vz: 0.0, mass: solar_mass))
    bs.push(Body(
        x: 4.84143144246472090e+00, y: -1.16032004402742839e+00, z: -1.03622044471123109e-01,
        vx: 1.66007664274403694e-03 * days_per_year, vy: 7.69901118419740425e-03 * days_per_year,
        vz: -6.90460016972063023e-05 * days_per_year, mass: 9.54791938424326609e-04 * solar_mass))
    bs.push(Body(
        x: 8.34336671824457987e+00, y: 4.12479856412430479e+00, z: -4.03523417114321381e-01,
        vx: -2.76742510726862411e-03 * days_per_year, vy: 4.99852801234917238e-03 * days_per_year,
        vz: 2.30417297573763929e-05 * days_per_year, mass: 2.85885980666130812e-04 * solar_mass))
    bs.push(Body(
        x: 1.28943695621391310e+01, y: -1.51111514016986312e+01, z: -2.23307578892655734e-01,
        vx: 2.96460137564761618e-03 * days_per_year, vy: 2.37847173959480950e-03 * days_per_year,
        vz: -2.96589568540237556e-05 * days_per_year, mass: 4.36624404335156298e-05 * solar_mass))
    bs.push(Body(
        x: 1.53796971148509165e+01, y: -2.59193146099879641e+01, z: 1.79258772950371181e-01,
        vx: 2.68067772490389322e-03 * days_per_year, vy: 1.62824170038242295e-03 * days_per_year,
        vz: -9.51592254519715870e-05 * days_per_year, mass: 5.15138902046611451e-05 * solar_mass))
    let mutable px = 0.0
    let mutable py = 0.0
    let mutable pz = 0.0
    let mutable i = 0
    while i < 5 {
        let b = bs[i]
        px += b.vx * b.mass
        py += b.vy * b.mass
        pz += b.vz * b.mass
        i += 1
    }
    let mutable sun = bs[0]
    sun.vx = (0.0 - px) / solar_mass
    sun.vy = (0.0 - py) / solar_mass
    sun.vz = (0.0 - pz) / solar_mass
    let e0 = energy(bs)
    let mutable step = 0
    while step < 5000000 {
        advance(bs, 0.01)
        step += 1
    }
    let e1 = energy(bs)
    let chk = ((e0 * 100000000.0) as integer) + ((e1 * 100000000.0) as integer)
    print(chk)
}
