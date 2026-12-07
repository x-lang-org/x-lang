// xlib/vecmath.x — shared vector/quaternion/matrix math for the transform
// kernels.
//
// Operations use only + - * / and sqrt and follow the same order as
// c/vecmath.h, so every language rounds identically. Vec3/Quat/Basis/Mat4 are
// classes with float fields; matrices are 16-element float lists in
// row-major order.

export class Vec3 {
    public let mutable x: float
    public let mutable y: float
    public let mutable z: float
    public new(x: float, y: float, z: float) {
        this.x = x
        this.y = y
        this.z = z
    }
}

export function vec3_add(a: Vec3, b: Vec3) -> Vec3 {
    Vec3(a.x + b.x, a.y + b.y, a.z + b.z)
}

export function vec3_sub(a: Vec3, b: Vec3) -> Vec3 {
    Vec3(a.x - b.x, a.y - b.y, a.z - b.z)
}

export function vec3_scale(a: Vec3, s: float) -> Vec3 {
    Vec3(a.x * s, a.y * s, a.z * s)
}

export function vec3_dot(a: Vec3, b: Vec3) -> float {
    a.x * b.x + a.y * b.y + a.z * b.z
}

export function vec3_cross(a: Vec3, b: Vec3) -> Vec3 {
    Vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

export function vec3_len(a: Vec3) -> float {
    sqrt(vec3_dot(a, a))
}

export function vec3_norm(a: Vec3) -> Vec3 {
    let l = vec3_len(a)
    if l < 1e-9 {
        return Vec3(0.0, 0.0, 0.0)
    }
    vec3_scale(a, 1.0 / l)
}

export class Quat {
    public let mutable x: float
    public let mutable y: float
    public let mutable z: float
    public let mutable w: float
    public new(x: float, y: float, z: float, w: float) {
        this.x = x
        this.y = y
        this.z = z
        this.w = w
    }
}

export function quat_mul(a: Quat, b: Quat) -> Quat {
    Quat(a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
         a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
         a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
         a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
}

export function quat_norm(q: Quat) -> Quat {
    let l = sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
    if l < 1e-9 {
        return Quat(0.0, 0.0, 0.0, 1.0)
    }
    let inv = 1.0 / l
    Quat(q.x * inv, q.y * inv, q.z * inv, q.w * inv)
}

export class Basis {
    public let mutable xx: float
    public let mutable xy: float
    public let mutable xz: float
    public let mutable yx: float
    public let mutable yy: float
    public let mutable yz: float
    public let mutable zx: float
    public let mutable zy: float
    public let mutable zz: float
    public new() {
        this.xx = 1.0
        this.xy = 0.0
        this.xz = 0.0
        this.yx = 0.0
        this.yy = 1.0
        this.yz = 0.0
        this.zx = 0.0
        this.zy = 0.0
        this.zz = 1.0
    }
}

export function basis_from_quat(q: Quat) -> Basis {
    let xx = q.x * q.x
    let yy = q.y * q.y
    let zz = q.z * q.z
    let xy = q.x * q.y
    let xz = q.x * q.z
    let yz = q.y * q.z
    let wx = q.w * q.x
    let wy = q.w * q.y
    let wz = q.w * q.z
    let b = Basis()
    b.xx = 1.0 - 2.0 * (yy + zz)
    b.xy = 2.0 * (xy - wz)
    b.xz = 2.0 * (xz + wy)
    b.yx = 2.0 * (xy + wz)
    b.yy = 1.0 - 2.0 * (xx + zz)
    b.yz = 2.0 * (yz - wx)
    b.zx = 2.0 * (xz - wy)
    b.zy = 2.0 * (yz + wx)
    b.zz = 1.0 - 2.0 * (xx + yy)
    b
}

export function basis_mul_vec(b: Basis, v: Vec3) -> Vec3 {
    Vec3(b.xx * v.x + b.xy * v.y + b.xz * v.z,
         b.yx * v.x + b.yy * v.y + b.yz * v.z,
         b.zx * v.x + b.zy * v.y + b.zz * v.z)
}

// Mat4 is a 16-element row-major fixed array (m[4*i + j]) with value
// semantics, so matrix math stays on the stack.
export function mat4_identity() -> [float; 16] {
    let mut m: [float; 16] = [1.0, 0.0, 0.0, 0.0,
                              0.0, 1.0, 0.0, 0.0,
                              0.0, 0.0, 1.0, 0.0,
                              0.0, 0.0, 0.0, 1.0]
    return m
}

export function mat4_perspective(aspect: float, fov_tan: float) -> [float; 16] {
    let mut m = mat4_identity()
    let f = 1.0 / fov_tan
    m[0] = f / aspect
    m[5] = f
    m[10] = -1.0
    m[11] = -1.0
    m[14] = -2.0
    m[15] = 0.0
    return m
}

export function mat4_look_at(eye: Vec3, centre: Vec3, up: Vec3) -> [float; 16] {
    let f = vec3_norm(vec3_sub(centre, eye))
    let s = vec3_norm(vec3_cross(f, up))
    let u = vec3_cross(s, f)
    let mut m = mat4_identity()
    m[0] = s.x
    m[4] = s.y
    m[8] = s.z
    m[1] = u.x
    m[5] = u.y
    m[9] = u.z
    m[2] = 0.0 - f.x
    m[6] = 0.0 - f.y
    m[10] = 0.0 - f.z
    m[12] = 0.0 - vec3_dot(s, eye)
    m[13] = 0.0 - vec3_dot(u, eye)
    m[14] = vec3_dot(f, eye)
    return m
}

export function mat4_mul(a: [float; 16], b: [float; 16]) -> [float; 16] {
    let mut r: [float; 16] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                              0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    let mut row = 0
    while row < 4 {
        let mut col = 0
        while col < 4 {
            let v = a[row * 4] * b[col] + a[row * 4 + 1] * b[4 + col] + a[row * 4 + 2] * b[8 + col] + a[row * 4 + 3] * b[12 + col]
            r[row * 4 + col] = v
            col = col + 1
        }
        row = row + 1
    }
    return r
}

/// Load 16 floats from a flat float list into a fixed matrix.
export function mat4_load(src: [float], base: integer) -> [float; 16] {
    let mut m: [float; 16] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                              0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    let mut k = 0
    while k < 16 {
        m[k] = src[base + k]
        k = k + 1
    }
    return m
}

/// Store a fixed matrix into a flat float list.
export function mat4_store(dst: [float], base: integer, m: [float; 16]) -> unit {
    let mut k = 0
    while k < 16 {
        dst[base + k] = m[k]
        k = k + 1
    }
}

export function mat4_cofactor_inverse(m: [float; 16]) -> [float; 16] {
    let mut inv: [float; 16] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                                0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    inv[0] = m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10]
    inv[4] = 0.0 - m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10]
    inv[8] = m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9]
    inv[12] = 0.0 - m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9]
    inv[1] = 0.0 - m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10]
    inv[5] = m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10]
    inv[9] = 0.0 - m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9]
    inv[13] = m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9]
    inv[2] = m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6]
    inv[6] = 0.0 - m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6]
    inv[10] = m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5]
    inv[14] = 0.0 - m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5]
    inv[3] = 0.0 - m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6]
    inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6]
    inv[11] = 0.0 - m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5]
    inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5]
    let det = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12]
    let mut i0: [float; 16] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                               0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    if det > -1e-12 and det < 1e-12 {
        return i0
    }
    let inv_det = 1.0 / det
    let mut k = 0
    while k < 16 {
        i0[k] = inv[k] * inv_det
        k = k + 1
    }
    return i0
}
