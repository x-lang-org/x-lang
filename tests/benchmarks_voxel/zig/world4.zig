// world4.zig — Zig reference for the voxel world4 kernel.
// Mirrors c/world4.c: world's 64 fixed steps with the colour solve split
// across the runtime task pool; the checksum equals world bit-for-bit.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn x_task_pool_create(threads: i64) ?*anyopaque;
extern "c" fn x_task_pool_parallel_for(pool: ?*anyopaque, count: i64, grain: i64, f: *const fn (i64, i64, ?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;
extern "c" fn x_task_pool_destroy(pool: ?*anyopaque) void;

const PILES: usize = 144;
const PILE_BODIES: usize = 6;
const BODIES: usize = PILES * PILE_BODIES;
const MAX_CONTACTS: usize = BODIES * 8;
const STEPS: usize = 64;
const SHOVE_STEP: usize = 45;

var awake: [*]i32 = undefined;
var inv_mass: [*]f64 = undefined;
var vel: [*]vm.Vec3 = undefined;
var pos: [*]vm.Vec3 = undefined;
var contact_a: [*]i32 = undefined;
var contact_b: [*]i32 = undefined;
var contact_normal: [*]vm.Vec3 = undefined;
var parent: [*]i32 = undefined;
var colour: [*]i32 = undefined;
var body_colour: [*]i32 = undefined;
var pool: ?*anyopaque = null;
var ncontacts: i32 = 0;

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

fn wFind(x0: i32) i32 {
    var x = x0;
    while (parent[@intCast(x)] != x) {
        parent[@intCast(x)] = parent[@intCast(parent[@intCast(x)])];
        x = parent[@intCast(x)];
    }
    return x;
}

var current_colour: i32 = 0;

fn solveColourChunk(begin: i64, end: i64, data: ?*anyopaque) callconv(.c) void {
    _ = data;
    solveOneColour(current_colour, @intCast(begin), @intCast(end));
}

/// One colour's slice of the contact list. Colours touch disjoint body sets,
/// so chunks never write the same body.
fn solveOneColour(col: i32, begin: usize, end: usize) void {
    var c = begin;
    while (c < end) : (c += 1) {
        if (colour[c] != col) continue;
        const a: usize = @intCast(contact_a[c]);
        const b: usize = @intCast(contact_b[c]);
        if (awake[a] == 0 and awake[b] == 0) continue;
        const rel = vm.vsub(vel[b], vel[a]);
        const vn = vm.vdot(rel, contact_normal[c]);
        if (vn < 0.0) {
            const j = -vn / (inv_mass[a] + inv_mass[b]);
            const imp = vm.vscale(contact_normal[c], j);
            vel[a] = vm.vsub(vel[a], vm.vscale(imp, inv_mass[a]));
            vel[b] = vm.vadd(vel[b], vm.vscale(imp, inv_mass[b]));
        }
    }
}

fn integrateChunk(begin: i64, end: i64, data: ?*anyopaque) callconv(.c) void {
    _ = data;
    var i: usize = @intCast(begin);
    const e: usize = @intCast(end);
    while (i < e) : (i += 1) {
        if (awake[i] == 0) continue;
        vel[i] = vm.vadd(vel[i], vm.v3(0.0, -0.05, 0.0));
        pos[i] = vm.vadd(pos[i], vel[i]);
    }
}

fn sleepChunk(begin: i64, end: i64, data: ?*anyopaque) callconv(.c) void {
    _ = data;
    var i: usize = @intCast(begin);
    const e: usize = @intCast(end);
    while (i < e) : (i += 1) {
        const speed2 = vm.vdot(vel[i], vel[i]);
        if (speed2 < 0.0001) vel[i] = vm.v3(0.0, 0.0, 0.0);
    }
}

fn restore() void {
    var p: usize = 0;
    while (p < PILES) : (p += 1) {
        const gx = p % 12;
        const gy = p / 12;
        var k: usize = 0;
        while (k < PILE_BODIES) : (k += 1) {
            const b = p * PILE_BODIES + k;
            awake[b] = 1;
            pos[b] = vm.v3(@as(f64, @floatFromInt(gx)) * 3.0, @as(f64, @floatFromInt(k)) * 1.05, @as(f64, @floatFromInt(gy)) * 3.0);
            vel[b] = vm.v3(0.0, 0.0, 0.0);
        }
    }
}

fn run() u64 {
    restore();
    var h: u64 = 0;
    var step: usize = 0;
    while (step < STEPS) : (step += 1) {
        if (step == SHOVE_STEP) {
            var p: usize = 0;
            while (p < PILES) : (p += 8) {
                var k: usize = 0;
                while (k < PILE_BODIES) : (k += 1) {
                    const b = p * PILE_BODIES + k;
                    awake[b] = 1;
                    vel[b] = vm.vadd(vel[b], vm.v3(0.5, 0.0, 0.2));
                }
            }
        }
        var contacts: usize = 0;
        var p: usize = 0;
        while (p < PILES) : (p += 1) {
            var k: usize = 0;
            while (k < PILE_BODIES - 1) : (k += 1) {
                const a = p * PILE_BODIES + k;
                const b = a + 1;
                if (contacts < MAX_CONTACTS) {
                    contact_a[contacts] = @intCast(a);
                    contact_b[contacts] = @intCast(b);
                    contact_normal[contacts] = vm.v3(0.0, 1.0, 0.0);
                    contacts += 1;
                }
            }
        }
        ncontacts = @intCast(contacts);
        var i: usize = 0;
        while (i < BODIES) : (i += 1) parent[i] = @intCast(i);
        var c: usize = 0;
        while (c < contacts) : (c += 1) {
            const ra = wFind(contact_a[c]);
            const rb = wFind(contact_b[c]);
            if (ra != rb) {
                if (ra < rb) parent[@intCast(rb)] = ra else parent[@intCast(ra)] = rb;
            }
        }
        i = 0;
        while (i < BODIES) : (i += 1) body_colour[i] = -1;
        c = 0;
        while (c < contacts) : (c += 1) {
            const a: usize = @intCast(contact_a[c]);
            const b: usize = @intCast(contact_b[c]);
            var used: i32 = 0;
            if (body_colour[a] >= 0) used |= @as(i32, 1) << @as(u5, @intCast(body_colour[a]));
            if (body_colour[b] >= 0) used |= @as(i32, 1) << @as(u5, @intCast(body_colour[b]));
            var col: i32 = 0;
            while ((used & (@as(i32, 1) << @as(u5, @intCast(col)))) != 0) col += 1;
            body_colour[a] = col;
            body_colour[b] = col;
            colour[c] = col;
        }
        // Colour solve. The parallel chunks walk disjoint contact ranges and
        // each chunk filters its own colour; that is the same work order the
        // C reference performs (the solve is order-independent within a
        // colour because coloured contacts touch disjoint bodies).
        var col: i32 = 0;
        while (col < 8) : (col += 1) {
            current_colour = col;
            x_task_pool_parallel_for(pool, @intCast(contacts), 64, solveColourChunk, null);
        }
        x_task_pool_parallel_for(pool, BODIES, 512, integrateChunk, null);
        x_task_pool_parallel_for(pool, BODIES, 512, sleepChunk, null);
        var awake_count: u64 = 0;
        i = 0;
        while (i < BODIES) : (i += 1) {
            if (awake[i] == 1) awake_count += 1;
        }
        h = hashAdd(h, (awake_count << 32) | contacts);
        const idx = (step * 512) % BODIES;
        h = hashAdd(h, f64bits(pos[idx].y));
        h = hashAdd(h, f64bits(vel[idx].x));
    }
    return h;
}

pub fn main() void {
    awake = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(i32)))));
    inv_mass = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(f64)))));
    vel = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    pos = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    contact_a = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(MAX_CONTACTS * @sizeOf(i32)))));
    contact_b = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(MAX_CONTACTS * @sizeOf(i32)))));
    contact_normal = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(MAX_CONTACTS * @sizeOf(vm.Vec3)))));
    parent = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(i32)))));
    colour = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(MAX_CONTACTS * @sizeOf(i32)))));
    body_colour = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(i32)))));
    pool = x_task_pool_create(4);
    var i: usize = 0;
    while (i < BODIES) : (i += 1) inv_mass[i] = 1.0;
    restore();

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
    x_task_pool_destroy(pool);
    _ = printf("world4 %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}
