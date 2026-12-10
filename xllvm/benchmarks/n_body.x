// Benchmarks Game: n-body (adapted initial conditions, see README.md).
// Five bodies: Sun plus four giant planets on circular orbits.
// Planet velocities and the Sun's counter-momentum are computed here
// from mu = 4*pi*pi so the program is self-consistent.
class Body {
    let mutable x: float
    let mutable y: float
    let mutable z: float
    let mutable vx: float
    let mutable vy: float
    let mutable vz: float
    let mutable mass: float
}

function circle_velocity(mass: float, radius: float) -> float {
    return sqrt(39.47841760435743 / radius)
}

function init_bodies() -> [Body] {
    let mu = 39.47841760435743
    let bodies: [Body] = array_filled_ptr(5, null)
    bodies[0] = Body(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, mu)
    bodies[1] = Body(5.2, 0.0, 0.0, 0.0, circle_velocity(mu, 5.2), 0.0, mu * 9.547919384243266e-4)
    bodies[2] = Body(0.0, 9.5, 0.0, -circle_velocity(mu, 9.5), 0.0, 0.0, mu * 2.85885948e-4)
    bodies[3] = Body(-19.2, 0.0, 0.0, 0.0, -circle_velocity(mu, 19.2), 0.0, mu * 4.366244e-5)
    bodies[4] = Body(0.0, -30.1, 0.0, circle_velocity(mu, 30.1), 0.0, 0.0, mu * 5.151389e-5)
    // give the Sun the opposite momentum so the system stays centred
    let total_mass = bodies[0].mass
    let mutable px = 0.0
    let mutable py = 0.0
    let mutable pz = 0.0
    let mutable i = 1
    while i < 5 {
        px += bodies[i].mass * bodies[i].vx
        py += bodies[i].mass * bodies[i].vy
        pz += bodies[i].mass * bodies[i].vz
        i += 1
    }
    bodies[0].vx = -px / total_mass
    bodies[0].vy = -py / total_mass
    bodies[0].vz = -pz / total_mass
    return bodies
}

function advance(bodies: [Body], dt: float) {
    let mutable i = 0
    while i < 5 {
        let mutable j = i + 1
        while j < 5 {
            let bi = bodies[i]
            let bj = bodies[j]
            let dx = bi.x - bj.x
            let dy = bi.y - bj.y
            let dz = bi.z - bj.z
            let dist_sqr = dx * dx + dy * dy + dz * dz
            let dist = sqrt(dist_sqr)
            let mag = dt / (dist_sqr * dist)
            bi.vx -= dx * bj.mass * mag
            bi.vy -= dy * bj.mass * mag
            bi.vz -= dz * bj.mass * mag
            bj.vx += dx * bi.mass * mag
            bj.vy += dy * bi.mass * mag
            bj.vz += dz * bi.mass * mag
            j += 1
        }
        i += 1
    }
    i = 0
    while i < 5 {
        bodies[i].x += bodies[i].vx * dt
        bodies[i].y += bodies[i].vy * dt
        bodies[i].z += bodies[i].vz * dt
        i += 1
    }
}

function energy(bodies: [Body]) -> float {
    let mutable e = 0.0
    let mutable i = 0
    while i < 5 {
        let bi = bodies[i]
        e += 0.5 * bi.mass * (bi.vx * bi.vx + bi.vy * bi.vy + bi.vz * bi.vz)
        let mutable j = i + 1
        while j < 5 {
            let bj = bodies[j]
            let dx = bi.x - bj.x
            let dy = bi.y - bj.y
            let dz = bi.z - bj.z
            e -= bi.mass * bj.mass / sqrt(dx * dx + dy * dy + dz * dz)
            j += 1
        }
        i += 1
    }
    return e
}

let mutable n = 50
if argument_count() > 1 {
    n = atoi(argument(1))
}
let bodies = init_bodies()
printf("%.9f\n", energy(bodies))
let mutable step = 0
while step < n {
    advance(bodies, 0.01)
    step += 1
}
printf("%.9f\n", energy(bodies))
