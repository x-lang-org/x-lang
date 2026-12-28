// CLBG benchmark: n-body (X language)

record Planet {
    x: float,
    y: float,
    z: float,
    vx: float,
    vy: float,
    vz: float,
    mass: float,
}

function advance(mutable bodies: [Planet], dt: float, steps: integer) {
    let nbodies = bodies.length()
    let mutable step = 0
    while step < steps {
        let mutable i = 0
        while i < nbodies {
            let mutable a = bodies[i]
            let ax = a.x
            let ay = a.y
            let az = a.z
            let amass = a.mass
            let mutable avx = a.vx
            let mutable avy = a.vy
            let mutable avz = a.vz
            let mutable j = i + 1
            while j < nbodies {
                let mutable b = bodies[j]
                let bx = b.x
                let by = b.y
                let bz = b.z
                let bmass = b.mass
                let dx = ax - bx
                let dy = ay - by
                let dz = az - bz
                let distance = sqrt(dx * dx + dy * dy + dz * dz)
                let mag = dt / (distance * distance * distance)
                avx -= dx * bmass * mag
                avy -= dy * bmass * mag
                avz -= dz * bmass * mag
                b.vx += dx * amass * mag
                b.vy += dy * amass * mag
                b.vz += dz * amass * mag
                j += 1
            }
            a.vx = avx
            a.vy = avy
            a.vz = avz
            i += 1
        }
        i = 0
        while i < nbodies {
            let mutable b = bodies[i]
            let bx = b.x
            let by = b.y
            let bz = b.z
            let bvx = b.vx
            let bvy = b.vy
            let bvz = b.vz
            b.x = bx + dt * bvx
            b.y = by + dt * bvy
            b.z = bz + dt * bvz
            i += 1
        }
        step += 1
    }
}

function energy(bodies: [Planet]) -> float {
    let nbodies = bodies.length()
    let mutable e = 0.0
    let mutable i = 0
    while i < nbodies {
        let a = bodies[i]
        e += 0.5 * a.mass * (a.vx * a.vx + a.vy * a.vy + a.vz * a.vz)
        let mutable j = i + 1
        while j < nbodies {
            let b = bodies[j]
            let dx = a.x - b.x
            let dy = a.y - b.y
            let dz = a.z - b.z
            let distance = sqrt(dx * dx + dy * dy + dz * dz)
            e -= (a.mass * b.mass) / distance
            j += 1
        }
        i += 1
    }
    return e
}

function offset_momentum(mutable bodies: [Planet]) {
    let nbodies = bodies.length()
    let mutable px = 0.0
    let mutable py = 0.0
    let mutable pz = 0.0
    let mutable i = 0
    while i < nbodies {
        let b = bodies[i]
        px += b.vx * b.mass
        py += b.vy * b.mass
        pz += b.vz * b.mass
        i += 1
    }
    bodies[0].vx = -px / SOLAR_MASS
    bodies[0].vy = -py / SOLAR_MASS
    bodies[0].vz = -pz / SOLAR_MASS
}

constant PI: float = 3.141592653589793
constant SOLAR_MASS: float = 4.0 * PI * PI
constant DAYS_PER_YEAR: float = 365.24

function main() {
    let n = argument_integer(1, 1000000)
    let mutable bodies = [
        Planet(
            x: 0.0, y: 0.0, z: 0.0,
            vx: 0.0, vy: 0.0, vz: 0.0,
            mass: SOLAR_MASS,
        ),
        Planet(
            x: 4.84143144246472090e+00,
            y: -1.16032004402742839e+00,
            z: -1.03622044471123109e-01,
            vx: 1.66007664274403694e-03 * DAYS_PER_YEAR,
            vy: 7.69901118419740425e-03 * DAYS_PER_YEAR,
            vz: -6.90460016972063023e-05 * DAYS_PER_YEAR,
            mass: 9.54791938424326609e-04 * SOLAR_MASS,
        ),
        Planet(
            x: 8.34336671824457987e+00,
            y: 4.12479856412430479e+00,
            z: -4.03523417114321381e-01,
            vx: -2.76742510726862411e-03 * DAYS_PER_YEAR,
            vy: 4.99852801234917238e-03 * DAYS_PER_YEAR,
            vz: 2.30417297573763929e-05 * DAYS_PER_YEAR,
            mass: 2.85885980666130812e-04 * SOLAR_MASS,
        ),
        Planet(
            x: 1.28943695621391310e+01,
            y: -1.51111514016986312e+01,
            z: -2.23307578892655734e-01,
            vx: 2.96460137564761618e-03 * DAYS_PER_YEAR,
            vy: 2.37847173959480950e-03 * DAYS_PER_YEAR,
            vz: -2.96589568540237556e-05 * DAYS_PER_YEAR,
            mass: 4.36624404335156298e-05 * SOLAR_MASS,
        ),
        Planet(
            x: 1.53796971148509165e+01,
            y: -2.59193146099879641e+01,
            z: 1.79258772950371181e-01,
            vx: 2.68067772490389322e-03 * DAYS_PER_YEAR,
            vy: 1.62824170038242295e-03 * DAYS_PER_YEAR,
            vz: -9.51592254519715870e-05 * DAYS_PER_YEAR,
            mass: 5.15138902046611451e-05 * SOLAR_MASS,
        ),
    ]
    offset_momentum(bodies)
    print(format_fixed(energy(bodies), 9))
    advance(bodies, 0.01, n)
    print(format_fixed(energy(bodies), 9))
}
