// chunkmap.zig — Zig reference for the voxel chunkmap kernel.
//
// Mirrors c/chunkmap.c: open-addressing table with linear probing over 1M
// slots, 200k inserts and 2M lookups at a 50% hit rate.
const std = @import("std");

const SLOTS: usize = 1 << 20;
const INSERTS: usize = 200000;
const LOOKUPS: usize = 2000000;
const EMPTY: u64 = 0;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var key: [*]u64 = undefined;
var val: [*]u32 = undefined;
var insert_keys: [*]u64 = undefined;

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

inline fn slotOf(k: u64) u32 {
    return @truncate(k & (SLOTS - 1));
}

fn run() u64 {
    var i: usize = 0;
    while (i < SLOTS) : (i += 1) key[i] = EMPTY;
    var h: u64 = 0;
    i = 0;
    while (i < INSERTS) : (i += 1) {
        const k = insert_keys[i];
        var slot = slotOf(k);
        while (key[slot] != EMPTY and key[slot] != k) {
            slot = (slot + 1) & @as(u32, SLOTS - 1);
        }
        key[slot] = k;
        val[slot] = @intCast(i);
    }
    var hits: u32 = 0;
    var misses: u32 = 0;
    i = 0;
    while (i < LOOKUPS) : (i += 1) {
        const probe = if ((i & 1) == 0)
            insert_keys[(i >> 1) % INSERTS]
        else
            mix64(@as(u64, i) ^ 0x10101) | (@as(u64, 1) << 63);
        var slot = slotOf(probe);
        var probes: u32 = 0;
        while (key[slot] != EMPTY and probes < SLOTS) {
            if (key[slot] == probe) break;
            slot = (slot + 1) & @as(u32, SLOTS - 1);
            probes += 1;
        }
        if (probes < SLOTS and key[slot] == probe) {
            hits += 1;
            if ((hits & 4095) == 0) h = hashAdd(h, val[slot]);
        } else {
            misses += 1;
        }
    }
    h = hashAdd(h, (@as(u64, hits) << 32) | misses);
    var k: u32 = 0;
    while (k < 5) : (k += 1) {
        h = hashAdd(h, key[(k * @as(u32, SLOTS / 5)) % SLOTS]);
    }
    return h;
}

pub fn main() void {
    key = @as([*]u64, @ptrCast(@alignCast(x_alloc_bytes(SLOTS * @sizeOf(u64)))));
    val = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(SLOTS * @sizeOf(u32)))));
    insert_keys = @as([*]u64, @ptrCast(@alignCast(x_alloc_bytes(INSERTS * @sizeOf(u64)))));
    var i: usize = 0;
    while (i < INSERTS) : (i += 1) {
        insert_keys[i] = mix64(@as(u64, i) ^ 0xa11ce) | (@as(u64, 1) << 63);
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
    _ = printf("chunkmap %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}
