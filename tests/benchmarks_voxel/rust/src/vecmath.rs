// vecmath.rs — the same vector/quaternion/matrix math as c/vecmath.h, in the
// same operation order (only + - * / and sqrt), so every double rounds
// identically across the reference implementations.
#![allow(dead_code)]

#[derive(Clone, Copy, Default)]
pub struct Vec3 {
    pub x: f64,
    pub y: f64,
    pub z: f64,
}

#[derive(Clone, Copy, Default)]
pub struct Quat {
    pub x: f64,
    pub y: f64,
    pub z: f64,
    pub w: f64,
}

/// Rotation basis, rows.
#[derive(Clone, Copy, Default)]
pub struct Basis {
    pub x: Vec3,
    pub y: Vec3,
    pub z: Vec3,
}

#[derive(Clone, Copy)]
pub struct Mat4 {
    pub m: [[f64; 4]; 4],
}

#[inline]
pub fn vec3_make(x: f64, y: f64, z: f64) -> Vec3 {
    Vec3 { x, y, z }
}

#[inline]
pub fn vec3_add(a: Vec3, b: Vec3) -> Vec3 {
    vec3_make(a.x + b.x, a.y + b.y, a.z + b.z)
}

#[inline]
pub fn vec3_sub(a: Vec3, b: Vec3) -> Vec3 {
    vec3_make(a.x - b.x, a.y - b.y, a.z - b.z)
}

#[inline]
pub fn vec3_scale(a: Vec3, s: f64) -> Vec3 {
    vec3_make(a.x * s, a.y * s, a.z * s)
}

#[inline]
pub fn vec3_dot(a: Vec3, b: Vec3) -> f64 {
    a.x * b.x + a.y * b.y + a.z * b.z
}

#[inline]
pub fn vec3_cross(a: Vec3, b: Vec3) -> Vec3 {
    vec3_make(
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x,
    )
}

#[inline]
pub fn vec3_len(a: Vec3) -> f64 {
    vec3_dot(a, a).sqrt()
}

#[inline]
pub fn vec3_norm(a: Vec3) -> Vec3 {
    let l = vec3_len(a);
    if l < 1e-9 {
        return vec3_make(0.0, 0.0, 0.0);
    }
    vec3_scale(a, 1.0 / l)
}

#[inline]
pub fn quat_make(x: f64, y: f64, z: f64, w: f64) -> Quat {
    Quat { x, y, z, w }
}

#[inline]
pub fn quat_mul(a: Quat, b: Quat) -> Quat {
    quat_make(
        a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
        a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
    )
}

#[inline]
pub fn quat_norm(q: Quat) -> Quat {
    let l = (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).sqrt();
    if l < 1e-9 {
        return quat_make(0.0, 0.0, 0.0, 1.0);
    }
    let inv = 1.0 / l;
    quat_make(q.x * inv, q.y * inv, q.z * inv, q.w * inv)
}

#[inline]
pub fn basis_from_quat(q: Quat) -> Basis {
    let xx = q.x * q.x;
    let yy = q.y * q.y;
    let zz = q.z * q.z;
    let xy = q.x * q.y;
    let xz = q.x * q.z;
    let yz = q.y * q.z;
    let wx = q.w * q.x;
    let wy = q.w * q.y;
    let wz = q.w * q.z;
    Basis {
        x: vec3_make(
            1.0 - 2.0 * (yy + zz),
            2.0 * (xy - wz),
            2.0 * (xz + wy),
        ),
        y: vec3_make(
            2.0 * (xy + wz),
            1.0 - 2.0 * (xx + zz),
            2.0 * (yz - wx),
        ),
        z: vec3_make(
            2.0 * (xz - wy),
            2.0 * (yz + wx),
            1.0 - 2.0 * (xx + yy),
        ),
    }
}

#[inline]
pub fn basis_mul_vec(b: Basis, v: Vec3) -> Vec3 {
    vec3_make(
        b.x.x * v.x + b.x.y * v.y + b.x.z * v.z,
        b.y.x * v.x + b.y.y * v.y + b.y.z * v.z,
        b.z.x * v.x + b.z.y * v.y + b.z.z * v.z,
    )
}

#[inline]
pub fn mat4_identity() -> Mat4 {
    Mat4 {
        m: [
            [1.0, 0.0, 0.0, 0.0],
            [0.0, 1.0, 0.0, 0.0],
            [0.0, 0.0, 1.0, 0.0],
            [0.0, 0.0, 0.0, 1.0],
        ],
    }
}

#[inline]
pub fn mat4_perspective(aspect: f64, fov_tan: f64) -> Mat4 {
    let mut m = mat4_identity();
    let f = 1.0 / fov_tan;
    m.m[0][0] = f / aspect;
    m.m[1][1] = f;
    m.m[2][2] = -1.0;
    m.m[2][3] = -1.0;
    m.m[3][2] = -2.0;
    m.m[3][3] = 0.0;
    m
}

#[inline]
pub fn mat4_look_at(eye: Vec3, centre: Vec3, up: Vec3) -> Mat4 {
    let f = vec3_norm(vec3_sub(centre, eye));
    let s = vec3_norm(vec3_cross(f, up));
    let u = vec3_cross(s, f);
    let mut m = mat4_identity();
    m.m[0][0] = s.x;
    m.m[1][0] = s.y;
    m.m[2][0] = s.z;
    m.m[0][1] = u.x;
    m.m[1][1] = u.y;
    m.m[2][1] = u.z;
    m.m[0][2] = -f.x;
    m.m[1][2] = -f.y;
    m.m[2][2] = -f.z;
    m.m[3][0] = -vec3_dot(s, eye);
    m.m[3][1] = -vec3_dot(u, eye);
    m.m[3][2] = vec3_dot(f, eye);
    m
}

#[inline]
pub fn mat4_mul(a: Mat4, b: Mat4) -> Mat4 {
    let mut r = Mat4 {
        m: [[0.0; 4]; 4],
    };
    for i in 0..4 {
        for j in 0..4 {
            r.m[i][j] = a.m[i][0] * b.m[0][j]
                + a.m[i][1] * b.m[1][j]
                + a.m[i][2] * b.m[2][j]
                + a.m[i][3] * b.m[3][j];
        }
    }
    r
}

/// Cofactor inverse with the same operation order as the reference engine.
#[inline]
pub fn mat4_inverse(m: &Mat4) -> Option<Mat4> {
    let a = &m.m;
    let mut inv = [0.0f64; 16];
    inv[0] = a[1][1] * a[2][2] * a[3][3] - a[1][1] * a[2][3] * a[3][2]
        - a[2][1] * a[1][2] * a[3][3]
        + a[2][1] * a[1][3] * a[3][2]
        + a[3][1] * a[1][2] * a[2][3]
        - a[3][1] * a[1][3] * a[2][2];
    inv[4] = -a[1][0] * a[2][2] * a[3][3] + a[1][0] * a[2][3] * a[3][2]
        + a[2][0] * a[1][2] * a[3][3]
        - a[2][0] * a[1][3] * a[3][2]
        - a[3][0] * a[1][2] * a[2][3]
        + a[3][0] * a[1][3] * a[2][2];
    inv[8] = a[1][0] * a[2][1] * a[3][3] - a[1][0] * a[2][3] * a[3][1]
        - a[2][0] * a[1][1] * a[3][3]
        + a[2][0] * a[1][3] * a[3][1]
        + a[3][0] * a[1][1] * a[2][3]
        - a[3][0] * a[1][3] * a[2][1];
    inv[12] = -a[1][0] * a[2][1] * a[3][2] + a[1][0] * a[2][2] * a[3][1]
        + a[2][0] * a[1][1] * a[3][2]
        - a[2][0] * a[1][2] * a[3][1]
        - a[3][0] * a[1][1] * a[2][2]
        + a[3][0] * a[1][2] * a[2][1];
    inv[1] = -a[0][1] * a[2][2] * a[3][3] + a[0][1] * a[2][3] * a[3][2]
        + a[2][1] * a[0][2] * a[3][3]
        - a[2][1] * a[0][3] * a[3][2]
        - a[3][1] * a[0][2] * a[2][3]
        + a[3][1] * a[0][3] * a[2][2];
    inv[5] = a[0][0] * a[2][2] * a[3][3] - a[0][0] * a[2][3] * a[3][2]
        - a[2][0] * a[0][2] * a[3][3]
        + a[2][0] * a[0][3] * a[3][2]
        + a[3][0] * a[0][2] * a[2][3]
        - a[3][0] * a[0][3] * a[2][2];
    inv[9] = -a[0][0] * a[2][1] * a[3][3] + a[0][0] * a[2][3] * a[3][1]
        + a[2][0] * a[0][1] * a[3][3]
        - a[2][0] * a[0][3] * a[3][1]
        - a[3][0] * a[0][1] * a[2][3]
        + a[3][0] * a[0][3] * a[2][1];
    inv[13] = a[0][0] * a[2][1] * a[3][2] - a[0][0] * a[2][2] * a[3][1]
        - a[2][0] * a[0][1] * a[3][2]
        + a[2][0] * a[0][2] * a[3][1]
        + a[3][0] * a[0][1] * a[2][2]
        - a[3][0] * a[0][2] * a[2][1];
    inv[2] = a[0][1] * a[1][2] * a[3][3] - a[0][1] * a[1][3] * a[3][2]
        - a[1][1] * a[0][2] * a[3][3]
        + a[1][1] * a[0][3] * a[3][2]
        + a[3][1] * a[0][2] * a[1][3]
        - a[3][1] * a[0][3] * a[1][2];
    inv[6] = -a[0][0] * a[1][2] * a[3][3] + a[0][0] * a[1][3] * a[3][2]
        + a[1][0] * a[0][2] * a[3][3]
        - a[1][0] * a[0][3] * a[3][2]
        - a[3][0] * a[0][2] * a[1][3]
        + a[3][0] * a[0][3] * a[1][2];
    inv[10] = a[0][0] * a[1][1] * a[3][3] - a[0][0] * a[1][3] * a[3][1]
        - a[1][0] * a[0][1] * a[3][3]
        + a[1][0] * a[0][3] * a[3][1]
        + a[3][0] * a[0][1] * a[1][3]
        - a[3][0] * a[0][3] * a[1][1];
    inv[14] = -a[0][0] * a[1][1] * a[3][2] + a[0][0] * a[1][2] * a[3][1]
        + a[1][0] * a[0][1] * a[3][2]
        - a[1][0] * a[0][2] * a[3][1]
        - a[3][0] * a[0][1] * a[1][2]
        + a[3][0] * a[0][2] * a[1][1];
    inv[3] = -a[0][1] * a[1][2] * a[2][3] + a[0][1] * a[1][3] * a[2][2]
        + a[1][1] * a[0][2] * a[2][3]
        - a[1][1] * a[0][3] * a[2][2]
        - a[2][1] * a[0][2] * a[1][3]
        + a[2][1] * a[0][3] * a[1][2];
    inv[7] = a[0][0] * a[1][2] * a[2][3] - a[0][0] * a[1][3] * a[2][2]
        - a[1][0] * a[0][2] * a[2][3]
        + a[1][0] * a[0][3] * a[2][2]
        + a[2][0] * a[0][2] * a[1][3]
        - a[2][0] * a[0][3] * a[1][2];
    inv[11] = -a[0][0] * a[1][1] * a[2][3] + a[0][0] * a[1][3] * a[2][1]
        + a[1][0] * a[0][1] * a[2][3]
        - a[1][0] * a[0][3] * a[2][1]
        - a[2][0] * a[0][1] * a[1][3]
        + a[2][0] * a[0][3] * a[1][1];
    inv[15] = a[0][0] * a[1][1] * a[2][2] - a[0][0] * a[1][2] * a[2][1]
        - a[1][0] * a[0][1] * a[2][2]
        + a[1][0] * a[0][2] * a[2][1]
        + a[2][0] * a[0][1] * a[1][2]
        - a[2][0] * a[0][2] * a[1][1];
    let det = a[0][0] * inv[0] + a[0][1] * inv[4] + a[0][2] * inv[8] + a[0][3] * inv[12];
    if det > -1e-12 && det < 1e-12 {
        return None;
    }
    let inv_det = 1.0 / det;
    let mut out = Mat4 {
        m: [[0.0; 4]; 4],
    };
    for i in 0..16 {
        out.m[i / 4][i % 4] = inv[i] * inv_det;
    }
    Some(out)
}
