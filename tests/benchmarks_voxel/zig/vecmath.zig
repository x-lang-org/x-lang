// vecmath.zig — shared vector/quaternion/matrix math, identical operation
// order to c/vecmath.h so every f64 rounds the same way.
pub const Vec3 = struct { x: f64, y: f64, z: f64 };
pub const Quat = struct { x: f64, y: f64, z: f64, w: f64 };
pub const Basis = struct { x: Vec3, y: Vec3, z: Vec3 };
pub const Mat4 = struct { m: [4][4]f64 };

pub fn v3(x: f64, y: f64, z: f64) Vec3 {
    return .{ .x = x, .y = y, .z = z };
}

pub fn q4(x: f64, y: f64, z: f64, w: f64) Quat {
    return .{ .x = x, .y = y, .z = z, .w = w };
}

pub fn vadd(a: Vec3, b: Vec3) Vec3 {
    return v3(a.x + b.x, a.y + b.y, a.z + b.z);
}

pub fn vsub(a: Vec3, b: Vec3) Vec3 {
    return v3(a.x - b.x, a.y - b.y, a.z - b.z);
}

pub fn vscale(a: Vec3, s: f64) Vec3 {
    return v3(a.x * s, a.y * s, a.z * s);
}

pub fn vdot(a: Vec3, b: Vec3) f64 {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

pub fn vcross(a: Vec3, b: Vec3) Vec3 {
    return v3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

pub fn vlen(a: Vec3) f64 {
    return @sqrt(vdot(a, a));
}

pub fn vnorm(a: Vec3) Vec3 {
    const l = vlen(a);
    if (l < 1e-9) return v3(0.0, 0.0, 0.0);
    return vscale(a, 1.0 / l);
}

pub fn qmul(a: Quat, b: Quat) Quat {
    return q4(
        a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
        a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
    );
}

pub fn qnorm(q: Quat) Quat {
    const l = @sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
    if (l < 1e-9) return q4(0.0, 0.0, 0.0, 1.0);
    const inv = 1.0 / l;
    return q4(q.x * inv, q.y * inv, q.z * inv, q.w * inv);
}

pub fn basisFromQuat(q: Quat) Basis {
    const xx = q.x * q.x;
    const yy = q.y * q.y;
    const zz = q.z * q.z;
    const xy = q.x * q.y;
    const xz = q.x * q.z;
    const yz = q.y * q.z;
    const wx = q.w * q.x;
    const wy = q.w * q.y;
    const wz = q.w * q.z;
    return .{
        .x = v3(1.0 - 2.0 * (yy + zz), 2.0 * (xy - wz), 2.0 * (xz + wy)),
        .y = v3(2.0 * (xy + wz), 1.0 - 2.0 * (xx + zz), 2.0 * (yz - wx)),
        .z = v3(2.0 * (xz - wy), 2.0 * (yz + wx), 1.0 - 2.0 * (xx + yy)),
    };
}

pub fn basisMulVec(b: Basis, v: Vec3) Vec3 {
    return v3(
        b.x.x * v.x + b.x.y * v.y + b.x.z * v.z,
        b.y.x * v.x + b.y.y * v.y + b.y.z * v.z,
        b.z.x * v.x + b.z.y * v.y + b.z.z * v.z,
    );
}

pub fn matIdentity() Mat4 {
    var m = Mat4{ .m = undefined };
    var i: usize = 0;
    while (i < 4) : (i += 1) {
        var j: usize = 0;
        while (j < 4) : (j += 1) m.m[i][j] = if (i == j) 1.0 else 0.0;
    }
    return m;
}

pub fn matPerspective(aspect: f64, fov_tan: f64) Mat4 {
    var m = matIdentity();
    const f = 1.0 / fov_tan;
    m.m[0][0] = f / aspect;
    m.m[1][1] = f;
    m.m[2][2] = -1.0;
    m.m[2][3] = -1.0;
    m.m[3][2] = -2.0;
    m.m[3][3] = 0.0;
    return m;
}

pub fn matLookAt(eye: Vec3, centre: Vec3, up: Vec3) Mat4 {
    const f = vnorm(vsub(centre, eye));
    const s = vnorm(vcross(f, up));
    const u = vcross(s, f);
    var m = matIdentity();
    m.m[0][0] = s.x;
    m.m[1][0] = s.y;
    m.m[2][0] = s.z;
    m.m[0][1] = u.x;
    m.m[1][1] = u.y;
    m.m[2][1] = u.z;
    m.m[0][2] = -f.x;
    m.m[1][2] = -f.y;
    m.m[2][2] = -f.z;
    m.m[3][0] = -vdot(s, eye);
    m.m[3][1] = -vdot(u, eye);
    m.m[3][2] = vdot(f, eye);
    return m;
}

pub fn matMul(a: Mat4, b: Mat4) Mat4 {
    var r = Mat4{ .m = undefined };
    var i: usize = 0;
    while (i < 4) : (i += 1) {
        var j: usize = 0;
        while (j < 4) : (j += 1) {
            r.m[i][j] = a.m[i][0] * b.m[0][j] + a.m[i][1] * b.m[1][j] +
                a.m[i][2] * b.m[2][j] + a.m[i][3] * b.m[3][j];
        }
    }
    return r;
}

/// Cofactor inverse with the same operation order as c/vecmath.h.
pub fn matInverse(m: *const Mat4) ?Mat4 {
    const a = @as([*]const [4]f64, @ptrCast(m));
    var inv: [16]f64 = undefined;
    inv[0] = a[1][1] * a[2][2] * a[3][3] - a[1][1] * a[2][3] * a[3][2] -
        a[2][1] * a[1][2] * a[3][3] + a[2][1] * a[1][3] * a[3][2] +
        a[3][1] * a[1][2] * a[2][3] - a[3][1] * a[1][3] * a[2][2];
    inv[4] = -a[1][0] * a[2][2] * a[3][3] + a[1][0] * a[2][3] * a[3][2] +
        a[2][0] * a[1][2] * a[3][3] - a[2][0] * a[1][3] * a[3][2] -
        a[3][0] * a[1][2] * a[2][3] + a[3][0] * a[1][3] * a[2][2];
    inv[8] = a[1][0] * a[2][1] * a[3][3] - a[1][0] * a[2][3] * a[3][1] -
        a[2][0] * a[1][1] * a[3][3] + a[2][0] * a[1][3] * a[3][1] +
        a[3][0] * a[1][1] * a[2][3] - a[3][0] * a[1][3] * a[2][1];
    inv[12] = -a[1][0] * a[2][1] * a[3][2] + a[1][0] * a[2][2] * a[3][1] +
        a[2][0] * a[1][1] * a[3][2] - a[2][0] * a[1][2] * a[3][1] -
        a[3][0] * a[1][1] * a[2][2] + a[3][0] * a[1][2] * a[2][1];
    inv[1] = -a[0][1] * a[2][2] * a[3][3] + a[0][1] * a[2][3] * a[3][2] +
        a[2][1] * a[0][2] * a[3][3] - a[2][1] * a[0][3] * a[3][2] -
        a[3][1] * a[0][2] * a[2][3] + a[3][1] * a[0][3] * a[2][2];
    inv[5] = a[0][0] * a[2][2] * a[3][3] - a[0][0] * a[2][3] * a[3][2] -
        a[2][0] * a[0][2] * a[3][3] + a[2][0] * a[0][3] * a[3][2] +
        a[3][0] * a[0][2] * a[2][3] - a[3][0] * a[0][3] * a[2][2];
    inv[9] = -a[0][0] * a[2][1] * a[3][3] + a[0][0] * a[2][3] * a[3][1] +
        a[2][0] * a[0][1] * a[3][3] - a[2][0] * a[0][3] * a[3][1] -
        a[3][0] * a[0][1] * a[2][3] + a[3][0] * a[0][3] * a[2][1];
    inv[13] = a[0][0] * a[2][1] * a[3][2] - a[0][0] * a[2][2] * a[3][1] -
        a[2][0] * a[0][1] * a[3][2] + a[2][0] * a[0][2] * a[3][1] +
        a[3][0] * a[0][1] * a[2][2] - a[3][0] * a[0][2] * a[2][1];
    inv[2] = a[0][1] * a[1][2] * a[3][3] - a[0][1] * a[1][3] * a[3][2] -
        a[1][1] * a[0][2] * a[3][3] + a[1][1] * a[0][3] * a[3][2] +
        a[3][1] * a[0][2] * a[1][3] - a[3][1] * a[0][3] * a[1][2];
    inv[6] = -a[0][0] * a[1][2] * a[3][3] + a[0][0] * a[1][3] * a[3][2] +
        a[1][0] * a[0][2] * a[3][3] - a[1][0] * a[0][3] * a[3][2] -
        a[3][0] * a[0][2] * a[1][3] + a[3][0] * a[0][3] * a[1][2];
    inv[10] = a[0][0] * a[1][1] * a[3][3] - a[0][0] * a[1][3] * a[3][1] -
        a[1][0] * a[0][1] * a[3][3] + a[1][0] * a[0][3] * a[3][1] +
        a[3][0] * a[0][1] * a[1][3] - a[3][0] * a[0][3] * a[1][1];
    inv[14] = -a[0][0] * a[1][1] * a[3][2] + a[0][0] * a[1][2] * a[3][1] +
        a[1][0] * a[0][1] * a[3][2] - a[1][0] * a[0][2] * a[3][1] -
        a[3][0] * a[0][1] * a[1][2] + a[3][0] * a[0][2] * a[1][1];
    inv[3] = -a[0][1] * a[1][2] * a[2][3] + a[0][1] * a[1][3] * a[2][2] +
        a[1][1] * a[0][2] * a[2][3] - a[1][1] * a[0][3] * a[2][2] -
        a[2][1] * a[0][2] * a[1][3] + a[2][1] * a[0][3] * a[1][2];
    inv[7] = a[0][0] * a[1][2] * a[2][3] - a[0][0] * a[1][3] * a[2][2] -
        a[1][0] * a[0][2] * a[2][3] + a[1][0] * a[0][3] * a[2][2] +
        a[2][0] * a[0][2] * a[1][3] - a[2][0] * a[0][3] * a[1][2];
    inv[11] = -a[0][0] * a[1][1] * a[2][3] + a[0][0] * a[1][3] * a[2][1] +
        a[1][0] * a[0][1] * a[2][3] - a[1][0] * a[0][3] * a[2][1] -
        a[2][0] * a[0][1] * a[1][3] + a[2][0] * a[0][3] * a[1][1];
    inv[15] = a[0][0] * a[1][1] * a[2][2] - a[0][0] * a[1][2] * a[2][1] -
        a[1][0] * a[0][1] * a[2][2] + a[1][0] * a[0][2] * a[2][1] +
        a[2][0] * a[0][1] * a[1][2] - a[2][0] * a[0][2] * a[1][1];
    const det = a[0][0] * inv[0] + a[0][1] * inv[4] + a[0][2] * inv[8] + a[0][3] * inv[12];
    if (det > -1e-12 and det < 1e-12) return null;
    const inv_det = 1.0 / det;
    var out = Mat4{ .m = undefined };
    var i: usize = 0;
    while (i < 16) : (i += 1) out.m[i / 4][i % 4] = inv[i] * inv_det;
    return out;
}
