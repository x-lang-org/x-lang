// nbody -- The Computer Language Benchmarks Game

record Body {
    x: float
    y: float
    z: float
    vx: float
    vy: float
    vz: float
    m: float
}

constant PI: float = 3.141592653589793
constant SOLAR_MASS: float = 4.0 * PI * PI
constant DAYS_PER_YEAR: float = 365.24
constant DT: float = 0.01

function make_bodies() -> [Body] {
    let sun: Body = Body { x: 0.0, y: 0.0, z: 0.0, vx: 0.0, vy: 0.0, vz: 0.0, m: SOLAR_MASS }
    let jupiter: Body = Body {
        x: 4.84143144246472090, y: -1.16032004402742839, z: -1.03622044471123109e-01,
        vx: 1.66007664274403694e-03 * DAYS_PER_YEAR,
        vy: 7.69901118419740425e-03 * DAYS_PER_YEAR,
        vz: -6.90460016972063023e-05 * DAYS_PER_YEAR,
        m: 9.54791938424326609e-04 * SOLAR_MASS }
    let saturn: Body = Body {
        x: 8.34336671824457987, y: 4.12479856412430479, z: -4.03523417114321381e-01,
        vx: -2.76742510726862411e-03 * DAYS_PER_YEAR,
        vy: 4.99852801234917238e-03 * DAYS_PER_YEAR,
        vz: 2.30417297573763929e-05 * DAYS_PER_YEAR,
        m: 2.85885980666130812e-04 * SOLAR_MASS }
    let uranus: Body = Body {
        x: 1.28943695621391310e+01, y: -1.51111514016986312e+01, z: -2.23307578892655734e-01,
        vx: 2.96460137564761618e-03 * DAYS_PER_YEAR,
        vy: 2.37847173959480950e-03 * DAYS_PER_YEAR,
        vz: -2.96589568540237556e-05 * DAYS_PER_YEAR,
        m: 4.36624404335156298e-05 * SOLAR_MASS }
    let neptune: Body = Body {
        x: 1.53796971148509165e+01, y: -2.59193146099879641e+01, z: 1.79258772950371181e-01,
        vx: 2.68067772490389322e-03 * DAYS_PER_YEAR,
        vy: 1.62824170038242295e-03 * DAYS_PER_YEAR,
        vz: -9.51592254519715870e-05 * DAYS_PER_YEAR,
        m: 5.15138902046611451e-05 * SOLAR_MASS }
    [sun, jupiter, saturn, uranus, neptune]
}

function offset_momentum(bodies: [Body]) -> unit {
    let mutable px: float = 0.0
    let mutable py: float = 0.0
    let mutable pz: float = 0.0
    let mutable i: integer = 0
    while i < 5 {
        px -= bodies[i].vx * bodies[i].m
        py -= bodies[i].vy * bodies[i].m
        pz -= bodies[i].vz * bodies[i].m
        i += 1
    }
    let sun: Body = bodies[0]
    sun.vx = px / sun.m
    sun.vy = py / sun.m
    sun.vz = pz / sun.m
}

function energy(bodies: [Body]) -> float {
    let mutable e: float = 0.0
    let mutable i: integer = 0
    while i < 5 {
        let b1: Body = bodies[i]
        let mutable j: integer = i + 1
        while j < 5 {
            let b2: Body = bodies[j]
            let dx: float = b1.x - b2.x
            let dy: float = b1.y - b2.y
            let dz: float = b1.z - b2.z
            e -= (b1.m * b2.m) / sqrt(dx * dx + dy * dy + dz * dz)
            j += 1
        }
        i += 1
    }
    let mutable k: integer = 0
    while k < 5 {
        let b: Body = bodies[k]
        e += b.m * (b.vx * b.vx + b.vy * b.vy + b.vz * b.vz) / 2.0
        k += 1
    }
    e
}

function advance(bodies: [Body], n: integer) -> unit {
    let mutable step: integer = 0
    while step < n {
        let mutable i: integer = 0
        while i < 5 {
            let b1: Body = bodies[i]
            let mutable j: integer = i + 1
            while j < 5 {
                let b2: Body = bodies[j]
                let dx: float = b1.x - b2.x
                let dy: float = b1.y - b2.y
                let dz: float = b1.z - b2.z
                let mag: float = DT * pow(dx * dx + dy * dy + dz * dz, -1.5)
                let b1m: float = b1.m * mag
                let b2m: float = b2.m * mag
                b1.vx -= dx * b2m
                b1.vy -= dy * b2m
                b1.vz -= dz * b2m
                b2.vx += dx * b1m
                b2.vy += dy * b1m
                b2.vz += dz * b1m
                j += 1
            }
            i += 1
        }
        let mutable k: integer = 0
        while k < 5 {
            let b: Body = bodies[k]
            b.x += DT * b.vx
            b.y += DT * b.vy
            b.z += DT * b.vz
            k += 1
        }
        step += 1
    }
}

let steps: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 50000000 }
let bodies: [Body] = make_bodies()
offset_momentum(bodies)
println_float_prec(energy(bodies), 9)
advance(bodies, steps)
println_float_prec(energy(bodies), 9)
