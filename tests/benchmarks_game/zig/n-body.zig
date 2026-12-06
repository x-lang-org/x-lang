//! N-body simulation — Zig reference implementation.
//!
//! Same initial conditions, integration order and 9-digit formatting as
//! n-body.c. Scale is a top-level `const` so the harness can rewrite it
//! textually, exactly as it rewrites the C `-D` macros and the X source.
const STEPS: usize = 1000;

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn floor(x: f64) f64;
extern "c" fn sqrt(x: f64) f64;

const Body = struct {
    x: f64,
    y: f64,
    z: f64,
    vx: f64,
    vy: f64,
    vz: f64,
    mass: f64,
};

fn energy(bodies: []const Body) f64 {
    const n = bodies.len;
    var e: f64 = 0.0;
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const b1 = &bodies[i];
        e = e + 0.5 * b1.mass *
            (b1.vx * b1.vx + b1.vy * b1.vy + b1.vz * b1.vz);
        var j: usize = i + 1;
        while (j < n) : (j += 1) {
            const b2 = &bodies[j];
            const dx = b1.x - b2.x;
            const dy = b1.y - b2.y;
            const dz = b1.z - b2.z;
            const distance = sqrt(dx * dx + dy * dy + dz * dz);
            e = e - (b1.mass * b2.mass) / distance;
        }
    }
    return e;
}

fn advance(bodies: []Body, dt: f64) void {
    const n = bodies.len;
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const b1 = &bodies[i];
        var j: usize = i + 1;
        while (j < n) : (j += 1) {
            const b2 = &bodies[j];
            const dx = b1.x - b2.x;
            const dy = b1.y - b2.y;
            const dz = b1.z - b2.z;
            const dist_sq = dx * dx + dy * dy + dz * dz;
            const distance = sqrt(dist_sq);
            const mag = dt / (dist_sq * distance);

            b1.vx = b1.vx - dx * b2.mass * mag;
            b1.vy = b1.vy - dy * b2.mass * mag;
            b1.vz = b1.vz - dz * b2.mass * mag;

            b2.vx = b2.vx + dx * b1.mass * mag;
            b2.vy = b2.vy + dy * b1.mass * mag;
            b2.vz = b2.vz + dz * b1.mass * mag;
        }
    }

    var k: usize = 0;
    while (k < n) : (k += 1) {
        const b = &bodies[k];
        b.x = b.x + dt * b.vx;
        b.y = b.y + dt * b.vy;
        b.z = b.z + dt * b.vz;
    }
}

/// Mirrors C's format_float_9: add 0.0000000005, truncate with floor, then
/// extract nine fractional digits with repeated multiply/floor. std.fmt is
/// deliberately not used because its rounding differs.
fn format_float_9(comptime cap: usize, x: f64) [cap:0]u8 {
    var out: [cap:0]u8 = undefined;
    out[cap] = 0;
    var pos: usize = 0;
    if (x < 0.0) {
        out[pos] = '-';
        pos += 1;
    }
    var v = if (x < 0.0) -x else x;
    v = v + 0.0000000005;
    const ip: i64 = @intFromFloat(floor(v));
    var tmp: [24]u8 = undefined;
    var n: usize = 0;
    var iv = ip;
    if (iv == 0) {
        tmp[0] = '0';
        n = 1;
    } else {
        while (iv > 0) : (iv = @divTrunc(iv, 10)) {
            tmp[n] = @intCast('0' + @as(u8, @intCast(@mod(iv, 10))));
            n += 1;
        }
    }
    var k: usize = n;
    while (k > 0) : (k -= 1) {
        out[pos] = tmp[k - 1];
        pos += 1;
    }
    out[pos] = '.';
    pos += 1;
    var fp = v - @as(f64, @floatFromInt(ip));
    var i: usize = 0;
    while (i < 9) : (i += 1) {
        fp = fp * 10.0;
        const digit: i64 = @intFromFloat(floor(fp));
        out[pos] = @intCast('0' + @as(u8, @intCast(digit)));
        pos += 1;
        fp = fp - @as(f64, @floatFromInt(digit));
    }
    out[pos] = 0;
    return out;
}

pub fn main() void {
    const pi = 3.141592653589793;
    const solar_mass = 4.0 * pi * pi;
    const days_per_year = 365.24;

    // Same order as the C reference: sun, jupiter, saturn, uranus, neptune.
    var bodies: [5]Body = undefined;
    const sun = &bodies[0];
    const jupiter = &bodies[1];
    const saturn = &bodies[2];
    const uranus = &bodies[3];
    const neptune = &bodies[4];

    jupiter.x = 4.84143144246472090;
    jupiter.y = -1.16032004402742839;
    jupiter.z = -0.103622044471123109;
    jupiter.vx = 0.00166007664274403694 * days_per_year;
    jupiter.vy = 0.00769901118419740425 * days_per_year;
    jupiter.vz = -0.0000690460016972063023 * days_per_year;
    jupiter.mass = 0.000954791938424326609 * solar_mass;

    saturn.x = 8.34336671824457987;
    saturn.y = 4.12479856412430479;
    saturn.z = -0.403523417114321381;
    saturn.vx = -0.00276742510726862411 * days_per_year;
    saturn.vy = 0.00499852801234917238 * days_per_year;
    saturn.vz = 0.0000230417297573763929 * days_per_year;
    saturn.mass = 0.000285885980666130812 * solar_mass;

    uranus.x = 12.8943695621391310;
    uranus.y = -15.1111514016986312;
    uranus.z = -0.223307578892655734;
    uranus.vx = 0.00296460137564761618 * days_per_year;
    uranus.vy = 0.00237847173959480950 * days_per_year;
    uranus.vz = -0.0000296589568540237556 * days_per_year;
    uranus.mass = 0.0000436624404335156298 * solar_mass;

    neptune.x = 15.3796971141409417;
    neptune.y = -25.9193146099879641;
    neptune.z = 0.179258772950371181;
    neptune.vx = 0.00268067772490389322 * days_per_year;
    neptune.vy = 0.00162824170038242295 * days_per_year;
    neptune.vz = -0.0000951592254519715870 * days_per_year;
    neptune.mass = 0.0000515138902046611451 * solar_mass;

    sun.x = 0.0;
    sun.y = 0.0;
    sun.z = 0.0;
    sun.vx = 0.0;
    sun.vy = 0.0;
    sun.vz = 0.0;
    sun.mass = solar_mass;

    var px: f64 = 0.0;
    var py: f64 = 0.0;
    var pz: f64 = 0.0;
    for (&bodies) |b| {
        px = px + b.vx * b.mass;
        py = py + b.vy * b.mass;
        pz = pz + b.vz * b.mass;
    }
    sun.vx = -px / solar_mass;
    sun.vy = -py / solar_mass;
    sun.vz = -pz / solar_mass;

    const buf1 = format_float_9(64, energy(&bodies));
    _ = printf("%s\n", @as([*:0]const u8, @ptrCast(&buf1)));

    var i: usize = 0;
    while (i < STEPS) : (i += 1) {
        advance(&bodies, 0.01);
    }

    const buf2 = format_float_9(64, energy(&bodies));
    _ = printf("%s\n", @as([*:0]const u8, @ptrCast(&buf2)));
}
