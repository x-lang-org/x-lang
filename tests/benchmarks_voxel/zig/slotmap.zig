// slotmap.zig — Zig reference for the voxel slotmap kernel.
//
// Mirrors c/slotmap.c: even generation = free, odd = live; remove bumps the
// generation and pushes the free index; lookups reject stale keys. The
// operation stream and baseline restoration match the C reference.
const std = @import("std");

const SLOTS: usize = 65536;
const OPS: usize = 1 << 22;
const LIVE_KEYS: usize = 64;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var generation: [*]u32 = undefined;
var value: [*]u64 = undefined;
var free_list: [*]u32 = undefined;
var base_generation: [*]u32 = undefined;
var base_value: [*]u64 = undefined;
var free_top: u32 = 0;
var used: u32 = 0;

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

fn keyOf(slot: u32, gen: u32) u64 {
    return (@as(u64, slot) << 32) | gen;
}

fn get(key: u64) u64 {
    const slot: u32 = @truncate(key >> 32);
    const gen: u32 = @truncate(key);
    if (slot >= SLOTS) return 0;
    if (generation[slot] != gen) return 0;
    return value[slot];
}

fn insert(v: u64) u64 {
    var slot: u32 = 0;
    if (free_top > 0) {
        free_top -= 1;
        slot = free_list[free_top];
    } else if (used < SLOTS) {
        slot = used;
        used += 1;
    } else {
        return 0;
    }
    generation[slot] = 1;
    value[slot] = v;
    return keyOf(slot, 1);
}

fn removeKey(key: u64) void {
    const slot: u32 = @truncate(key >> 32);
    const gen: u32 = @truncate(key);
    if (slot >= SLOTS) return;
    if (generation[slot] != gen) return;
    generation[slot] = gen + 1;
    value[slot] = 0;
    if (free_top < SLOTS) {
        free_list[free_top] = slot;
        free_top += 1;
    }
}

fn run() u64 {
    @memcpy(generation[0..SLOTS], base_generation[0..SLOTS]);
    @memcpy(value[0..SLOTS], base_value[0..SLOTS]);
    used = 0;
    free_top = 0;
    var i: usize = 0;
    while (i < SLOTS) : (i += 1) {
        if ((generation[i] & 1) == 0) {
            free_list[free_top] = @intCast(i);
            free_top += 1;
        }
    }

    var live: [LIVE_KEYS]u64 = undefined;
    for (&live) |*slot| slot.* = 0;
    var s: u64 = 0xabcdef;
    var h: u64 = 0;
    i = 0;
    while (i < OPS) : (i += 1) {
        s +%= 0x9e3779b97f4a7c15;
        const r = mix64(s);
        const op: u32 = @truncate(r & 3);
        if (op < 2) {
            const key = insert(r);
            live[@as(usize, @intCast((r >> 8) & 63))] = key;
            h = hashAdd(h, key);
        } else if (op == 2) {
            const pick: usize = @intCast((r >> 8) & 63);
            removeKey(live[pick]);
            live[pick] = 0;
            h = hashAdd(h, 1);
        } else {
            const pick: usize = @intCast((r >> 8) & 63);
            h = hashAdd(h, get(live[pick]));
        }
    }
    var live_count: u64 = 0;
    i = 0;
    while (i < SLOTS) : (i += 1) {
        if ((generation[i] & 1) == 1) live_count += 1;
    }
    h = hashAdd(h, live_count);
    return hashAdd(h, keyOf(used, free_top));
}

pub fn main() void {
    generation = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(SLOTS * @sizeOf(u32)))));
    value = @as([*]u64, @ptrCast(@alignCast(x_alloc_bytes(SLOTS * @sizeOf(u64)))));
    free_list = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(SLOTS * @sizeOf(u32)))));
    base_generation = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(SLOTS * @sizeOf(u32)))));
    base_value = @as([*]u64, @ptrCast(@alignCast(x_alloc_bytes(SLOTS * @sizeOf(u64)))));

    var i: usize = 0;
    while (i < SLOTS) : (i += 1) {
        if ((i & 1) == 1) {
            generation[i] = 1;
            value[i] = mix64(i) ^ 0x9e37;
        } else {
            generation[i] = 0;
            value[i] = 0;
        }
    }
    @memcpy(base_generation[0..SLOTS], generation[0..SLOTS]);
    @memcpy(base_value[0..SLOTS], value[0..SLOTS]);
    used = 0;
    free_top = 0;
    i = 0;
    while (i < SLOTS) : (i += 1) {
        if ((generation[i] & 1) == 0) {
            free_list[free_top] = @intCast(i);
            free_top += 1;
        }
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
    _ = printf("slotmap %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}
