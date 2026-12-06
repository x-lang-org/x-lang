// bvh.zig — Zig reference for the voxel bvh kernel.
// Mirrors c/bvh.c: median-split BVH over 16384 boxes (4-per-leaf), then 20k
// rays traced with the slab test over node AABBs.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BOXES: usize = 16384;
const RAYS: usize = 20000;
const LEAF_SIZE: usize = 4;

const Aabb = struct { min_x: f64, min_y: f64, min_z: f64, max_x: f64, max_y: f64, max_z: f64 };

var box: [*]Aabb = undefined;
var centre: [*]vm.Vec3 = undefined;
var node_start: [*]i32 = undefined;
var node_count: [*]i32 = undefined;
var node_bounds: [*]Aabb = undefined;
var order: [*]i32 = undefined;
var child_left: [*]i32 = undefined;
var child_right: [*]i32 = undefined;

fn mix64(z0: u64) u64 {
    var z = z0;
    z ^= z >> 30;
    z *%= 0xbf58476d1ce4e5b9;
    z ^= z >> 27;
    z *%= 0x94d049bb133111eb;
    z ^= z >> 31;
    return z;
}

fn hashAdd(h: u64, v: u64) u64 {
    return mix64(h ^ v);
}

fn f64bits(d: f64) u64 {
    return @as(u64, @bitCast(d));
}

fn boundsOf(start: usize, count: usize) Aabb {
    var a = box[@intCast(order[start])];
    var i: usize = 1;
    while (i < count) : (i += 1) {
        const c = box[@intCast(order[start + i])];
        if (c.min_x < a.min_x) a.min_x = c.min_x;
        if (c.min_y < a.min_y) a.min_y = c.min_y;
        if (c.min_z < a.min_z) a.min_z = c.min_z;
        if (c.max_x > a.max_x) a.max_x = c.max_x;
        if (c.max_y > a.max_y) a.max_y = c.max_y;
        if (c.max_z > a.max_z) a.max_z = c.max_z;
    }
    return a;
}

fn build(start: usize, count: usize, next_node: *usize) i32 {
    const node = next_node.*;
    next_node.* += 1;
    node_start[node] = @intCast(start);
    node_count[node] = @intCast(count);
    node_bounds[node] = boundsOf(start, count);
    if (count <= LEAF_SIZE) return @intCast(node);
    const a = node_bounds[node];
    const ex = a.max_x - a.min_x;
    const ey = a.max_y - a.min_y;
    const ez = a.max_z - a.min_z;
    var axis: usize = 0;
    if (ey > ex and ey >= ez) axis = 1 else if (ez > ex and ez > ey) axis = 2;
    const mid = count / 2;
    var i: usize = 0;
    while (i < mid) : (i += 1) {
        var best = start + i;
        var j: usize = start + i + 1;
        while (j < start + count) : (j += 1) {
            const cj = if (axis == 0) centre[@intCast(order[j])].x else if (axis == 1) centre[@intCast(order[j])].y else centre[@intCast(order[j])].z;
            const cb = if (axis == 0) centre[@intCast(order[best])].x else if (axis == 1) centre[@intCast(order[best])].y else centre[@intCast(order[best])].z;
            if (cj < cb) best = j;
        }
        const t = order[start + i];
        order[start + i] = order[best];
        order[best] = t;
    }
    child_left[node] = build(start, mid, next_node);
    child_right[node] = build(start + mid, count - mid, next_node);
    return @intCast(node);
}

fn aabbHit(origin: vm.Vec3, dir: vm.Vec3, a: *const Aabb) f64 {
    var tmin: f64 = -1e30;
    var tmax: f64 = 1e30;
    const o = [3]f64{ origin.x, origin.y, origin.z };
    const d = [3]f64{ dir.x, dir.y, dir.z };
    const mn = [3]f64{ a.min_x, a.min_y, a.min_z };
    const mx = [3]f64{ a.max_x, a.max_y, a.max_z };
    var k: usize = 0;
    while (k < 3) : (k += 1) {
        if (d[k] > -1e-12 and d[k] < 1e-12) {
            if (o[k] < mn[k] or o[k] > mx[k]) return -1.0;
        } else {
            var t1 = (mn[k] - o[k]) / d[k];
            var t2 = (mx[k] - o[k]) / d[k];
            if (t1 > t2) {
                const tmp = t1;
                t1 = t2;
                t2 = tmp;
            }
            if (t1 > tmin) tmin = t1;
            if (t2 < tmax) tmax = t2;
            if (tmin > tmax) return -1.0;
        }
    }
    if (tmax < 0.0) return -1.0;
    return if (tmin < 0.0) 0.0 else tmin;
}

fn run() u64 {
    var i: usize = 0;
    while (i < BOXES) : (i += 1) order[i] = @intCast(i);
    var next: usize = 0;
    _ = build(0, BOXES, &next);
    const nodes = next;
    var h: u64 = 0;
    var hits: u64 = 0;
    var misses: u64 = 0;
    var r: usize = 0;
    while (r < RAYS) : (r += 1) {
        const hh = mix64(@as(u64, r) ^ 0xb4a7);
        const origin = vm.v3(
            @as(f64, @floatFromInt(hh & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 8) & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 16) & 255)) - 128.0,
        );
        const dir = vm.vnorm(vm.v3(
            @as(f64, @floatFromInt((hh >> 24) & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 32) & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 40) & 255)) - 128.0,
        ));
        var best: f64 = 1e30;
        var best_idx: i64 = -1;
        var stack: [128]i32 = undefined;
        var sp: usize = 0;
        stack[sp] = 0;
        sp += 1;
        while (sp > 0) {
            sp -= 1;
            const node: usize = @intCast(stack[sp]);
            const entry = aabbHit(origin, dir, &node_bounds[node]);
            if (entry < 0.0 or entry >= best) continue;
            if (node_count[node] <= LEAF_SIZE) {
                var k: usize = 0;
                while (k < @as(usize, @intCast(node_count[node]))) : (k += 1) {
                    const slot: usize = @as(usize, @intCast(node_start[node])) + k;
                    const idx: usize = @as(usize, @intCast(order[slot]));
                    const th = aabbHit(origin, dir, &box[idx]);
                    if (th >= 0.0 and th < best) {
                        best = th;
                        best_idx = @intCast(idx);
                    }
                }
            } else {
                stack[sp] = child_right[node];
                sp += 1;
                stack[sp] = child_left[node];
                sp += 1;
            }
        }
        if (best_idx >= 0) {
            hits += 1;
            h = hashAdd(h, (@as(u64, @intCast(best_idx)) << 32) | r);
            h = hashAdd(h, f64bits(best));
        } else {
            misses += 1;
        }
    }
    h = hashAdd(h, (hits << 32) | misses);
    i = 0;
    while (i < nodes) : (i += 1) {
        h = hashAdd(h, f64bits(node_bounds[i].min_x));
        h = hashAdd(h, f64bits(node_bounds[i].max_y));
    }
    return h;
}

pub fn main() void {
    box = @as([*]Aabb, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(Aabb)))));
    centre = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(vm.Vec3)))));
    node_start = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * 2 * @sizeOf(i32)))));
    node_count = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * 2 * @sizeOf(i32)))));
    node_bounds = @as([*]Aabb, @ptrCast(@alignCast(x_alloc_bytes(BOXES * 2 * @sizeOf(Aabb)))));
    order = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(i32)))));
    child_left = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * 2 * @sizeOf(i32)))));
    child_right = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * 2 * @sizeOf(i32)))));
    var i: usize = 0;
    while (i < BOXES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0xb0f7);
        const cx = @as(f64, @floatFromInt(h & 1023)) * 0.125;
        const cy = @as(f64, @floatFromInt((h >> 10) & 1023)) * 0.125;
        const cz = @as(f64, @floatFromInt((h >> 20) & 1023)) * 0.125;
        const e = 0.125 + @as(f64, @floatFromInt((h >> 30) & 15)) * 0.0625;
        centre[i] = vm.v3(cx, cy, cz);
        box[i] = .{ .min_x = cx - e, .max_x = cx + e, .min_y = cy - e, .max_y = cy + e, .min_z = cz - e, .max_z = cz + e };
    }

    const reps: u32 = 5;
    var checksum = run();
    var best: i64 = std.math.maxInt(i64);
    var total: i64 = 0;
    var r: u32 = 0;
    while (r < reps) : (r += 1) {
        const t0 = x_now_ns();
        checksum = run();
        const t1 = x_now_ns();
        const dt = t1 - t0;
        if (dt < best) best = dt;
        total += dt;
    }
    _ = printf("bvh %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}
