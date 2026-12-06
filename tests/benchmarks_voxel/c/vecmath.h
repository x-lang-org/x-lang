/* vecmath.h — shared vector/quaternion/matrix math for the transform-heavy
 * voxel kernels.
 *
 * Operations use only + - * / and sqrt so every language rounds identically;
 * the same order of operations is used in c/, zig/ and x/xlib/vecmath.x.
 */
#ifndef VOXEL_VECMATH_H
#define VOXEL_VECMATH_H

#include <math.h>

typedef struct { double x, y, z; } Vec3;
typedef struct { double x, y, z, w; } Quat;
typedef struct { Vec3 x, y, z; } Basis;        /* rows */
typedef struct { double m[4][4]; } Mat4;

static inline Vec3 vec3_make(double x, double y, double z) {
    Vec3 v = { x, y, z };
    return v;
}

static inline Vec3 vec3_add(Vec3 a, Vec3 b) { return vec3_make(a.x + b.x, a.y + b.y, a.z + b.z); }
static inline Vec3 vec3_sub(Vec3 a, Vec3 b) { return vec3_make(a.x - b.x, a.y - b.y, a.z - b.z); }
static inline Vec3 vec3_scale(Vec3 a, double s) { return vec3_make(a.x * s, a.y * s, a.z * s); }
static inline double vec3_dot(Vec3 a, Vec3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline Vec3 vec3_cross(Vec3 a, Vec3 b) {
    return vec3_make(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}
static inline double vec3_len(Vec3 a) { return sqrt(vec3_dot(a, a)); }
static inline Vec3 vec3_norm(Vec3 a) {
    double l = vec3_len(a);
    if (l < 1e-9) return vec3_make(0.0, 0.0, 0.0);
    return vec3_scale(a, 1.0 / l);
}

static inline Quat quat_make(double x, double y, double z, double w) {
    Quat q = { x, y, z, w };
    return q;
}

static inline Quat quat_mul(Quat a, Quat b) {
    return quat_make(a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
                     a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
                     a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
                     a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z);
}

static inline Quat quat_norm(Quat q) {
    double l = sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
    if (l < 1e-9) return quat_make(0.0, 0.0, 0.0, 1.0);
    double inv = 1.0 / l;
    return quat_make(q.x * inv, q.y * inv, q.z * inv, q.w * inv);
}

static inline Vec3 quat_rotate(Quat q, Vec3 v) {
    /* q * (v,0) * q^-1 expanded without division. */
    double ix = q.w * v.x + q.y * v.z - q.z * v.y;
    double iy = q.w * v.y + q.z * v.x - q.x * v.z;
    double iz = q.w * v.z + q.x * v.y - q.y * v.x;
    double iw = -q.x * v.x - q.y * v.y - q.z * v.z;
    return vec3_make(ix * q.w + iw * -q.x + iy * -q.z - iz * -q.y,
                     iy * q.w + iw * -q.y + iz * -q.x - ix * -q.z,
                     iz * q.w + iw * -q.z + ix * -q.y - iy * -q.x);
}

static inline Basis basis_identity(void) {
    Basis b = { { 1.0, 0.0, 0.0 }, { 0.0, 1.0, 0.0 }, { 0.0, 0.0, 1.0 } };
    return b;
}

static inline Basis basis_from_quat(Quat q) {
    /* Row-major rotation basis from a unit quaternion (exact + - * only). */
    double xx = q.x * q.x, yy = q.y * q.y, zz = q.z * q.z;
    double xy = q.x * q.y, xz = q.x * q.z, yz = q.y * q.z;
    double wx = q.w * q.x, wy = q.w * q.y, wz = q.w * q.z;
    Basis b;
    b.x = vec3_make(1.0 - 2.0 * (yy + zz), 2.0 * (xy - wz), 2.0 * (xz + wy));
    b.y = vec3_make(2.0 * (xy + wz), 1.0 - 2.0 * (xx + zz), 2.0 * (yz - wx));
    b.z = vec3_make(2.0 * (xz - wy), 2.0 * (yz + wx), 1.0 - 2.0 * (xx + yy));
    return b;
}

static inline Vec3 basis_mul_vec(Basis b, Vec3 v) {
    return vec3_make(b.x.x * v.x + b.x.y * v.y + b.x.z * v.z,
                     b.y.x * v.x + b.y.y * v.y + b.y.z * v.z,
                     b.z.x * v.x + b.z.y * v.y + b.z.z * v.z);
}

static inline Basis basis_mul(Basis a, Basis b) {
    Basis r;
    r.x = basis_mul_vec(a, vec3_make(b.x.x, b.y.x, b.z.x));
    r.y = basis_mul_vec(a, vec3_make(b.x.y, b.y.y, b.z.y));
    r.z = basis_mul_vec(a, vec3_make(b.x.z, b.y.z, b.z.z));
    return r;
}

static inline Mat4 mat4_identity(void) {
    Mat4 m = { { { 1.0, 0.0, 0.0, 0.0 }, { 0.0, 1.0, 0.0, 0.0 },
                { 0.0, 0.0, 1.0, 0.0 }, { 0.0, 0.0, 0.0, 1.0 } } };
    return m;
}

static inline Mat4 mat4_perspective(double aspect, double fov_tan) {
    Mat4 m = mat4_identity();
    double f = 1.0 / fov_tan;
    m.m[0][0] = f / aspect;
    m.m[1][1] = f;
    m.m[2][2] = -1.0;
    m.m[2][3] = -1.0;
    m.m[3][2] = -2.0;
    m.m[3][3] = 0.0;
    return m;
}

static inline Mat4 mat4_look_at(Vec3 eye, Vec3 centre, Vec3 up) {
    Vec3 f = vec3_norm(vec3_sub(centre, eye));
    Vec3 s = vec3_norm(vec3_cross(f, up));
    Vec3 u = vec3_cross(s, f);
    Mat4 m = mat4_identity();
    m.m[0][0] = s.x; m.m[1][0] = s.y; m.m[2][0] = s.z;
    m.m[0][1] = u.x; m.m[1][1] = u.y; m.m[2][1] = u.z;
    m.m[0][2] = -f.x; m.m[1][2] = -f.y; m.m[2][2] = -f.z;
    m.m[3][0] = -vec3_dot(s, eye);
    m.m[3][1] = -vec3_dot(u, eye);
    m.m[3][2] = vec3_dot(f, eye);
    return m;
}

static inline Mat4 mat4_mul(Mat4 a, Mat4 b) {
    Mat4 r;
    for (int i = 0; i < 4; i++) {
        for (int j = 0; j < 4; j++) {
            r.m[i][j] = a.m[i][0] * b.m[0][j] + a.m[i][1] * b.m[1][j] +
                        a.m[i][2] * b.m[2][j] + a.m[i][3] * b.m[3][j];
        }
    }
    return r;
}

/* Cofactor inverse with the same operation order as the reference engine. */
static inline int mat4_inverse(Mat4 m, Mat4 *out) {
    const double *a = &m.m[0][0];
    double inv[16];
    inv[0] = a[5] * a[10] * a[15] - a[5] * a[11] * a[14] - a[9] * a[6] * a[15] +
             a[9] * a[7] * a[14] + a[13] * a[6] * a[11] - a[13] * a[7] * a[10];
    inv[4] = -a[4] * a[10] * a[15] + a[4] * a[11] * a[14] + a[8] * a[6] * a[15] -
             a[8] * a[7] * a[14] - a[12] * a[6] * a[11] + a[12] * a[7] * a[10];
    inv[8] = a[4] * a[9] * a[15] - a[4] * a[11] * a[13] - a[8] * a[5] * a[15] +
             a[8] * a[7] * a[13] + a[12] * a[5] * a[11] - a[12] * a[7] * a[9];
    inv[12] = -a[4] * a[9] * a[14] + a[4] * a[10] * a[13] + a[8] * a[5] * a[14] -
              a[8] * a[6] * a[13] - a[12] * a[5] * a[10] + a[12] * a[6] * a[9];
    inv[1] = -a[1] * a[10] * a[15] + a[1] * a[11] * a[14] + a[9] * a[2] * a[15] -
             a[9] * a[3] * a[14] - a[13] * a[2] * a[11] + a[13] * a[3] * a[10];
    inv[5] = a[0] * a[10] * a[15] - a[0] * a[11] * a[14] - a[8] * a[2] * a[15] +
             a[8] * a[3] * a[14] + a[12] * a[2] * a[11] - a[12] * a[3] * a[10];
    inv[9] = -a[0] * a[9] * a[15] + a[0] * a[11] * a[13] + a[8] * a[1] * a[15] -
             a[8] * a[3] * a[13] - a[12] * a[1] * a[11] + a[12] * a[3] * a[9];
    inv[13] = a[0] * a[9] * a[14] - a[0] * a[10] * a[13] - a[8] * a[1] * a[14] +
              a[8] * a[2] * a[13] + a[12] * a[1] * a[10] - a[12] * a[2] * a[9];
    inv[2] = a[1] * a[6] * a[15] - a[1] * a[7] * a[14] - a[5] * a[2] * a[15] +
             a[5] * a[3] * a[14] + a[13] * a[2] * a[7] - a[13] * a[3] * a[6];
    inv[6] = -a[0] * a[6] * a[15] + a[0] * a[7] * a[14] + a[4] * a[2] * a[15] -
             a[4] * a[3] * a[14] - a[12] * a[2] * a[7] + a[12] * a[3] * a[6];
    inv[10] = a[0] * a[5] * a[15] - a[0] * a[7] * a[13] - a[4] * a[1] * a[15] +
              a[4] * a[3] * a[13] + a[12] * a[1] * a[7] - a[12] * a[3] * a[5];
    inv[14] = -a[0] * a[5] * a[14] + a[0] * a[6] * a[13] + a[4] * a[1] * a[14] -
              a[4] * a[2] * a[13] - a[12] * a[1] * a[6] + a[12] * a[2] * a[5];
    inv[3] = -a[1] * a[6] * a[11] + a[1] * a[7] * a[10] + a[5] * a[2] * a[11] -
             a[5] * a[3] * a[10] - a[9] * a[2] * a[7] + a[9] * a[3] * a[6];
    inv[7] = a[0] * a[6] * a[11] - a[0] * a[7] * a[10] - a[4] * a[2] * a[11] +
             a[4] * a[3] * a[10] + a[8] * a[2] * a[7] - a[8] * a[3] * a[6];
    inv[11] = -a[0] * a[5] * a[11] + a[0] * a[7] * a[9] + a[4] * a[1] * a[11] -
              a[4] * a[3] * a[9] - a[8] * a[1] * a[7] + a[8] * a[3] * a[5];
    inv[15] = a[0] * a[5] * a[10] - a[0] * a[6] * a[9] - a[4] * a[1] * a[10] +
              a[4] * a[2] * a[9] + a[8] * a[1] * a[6] - a[8] * a[2] * a[5];
    double det = a[0] * inv[0] + a[1] * inv[4] + a[2] * inv[8] + a[3] * inv[12];
    if (det > -1e-12 && det < 1e-12) return 0;
    double inv_det = 1.0 / det;
    double *o = &out->m[0][0];
    for (int i = 0; i < 16; i++) o[i] = inv[i] * inv_det;
    return 1;
}

#endif /* VOXEL_VECMATH_H */
