//! Binary-trees benchmark — Zig reference implementation.
//!
//! Same recursive tree build/check as binary-trees.c, with the same
//! allocation strategy: one fresh node per tree node, never freed (the
//! process exits). The C reference uses malloc per node, so this version
//! allocates through `std.heap.c_allocator` (the libc malloc, linked with
//! `-lc`) — no arena — keeping the per-node allocation cost — the point of the
//! benchmark — comparable to C.
const MAX_DEPTH: usize = 10;

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const std = @import("std");

const TreeNode = struct {
    left: ?*TreeNode,
    right: ?*TreeNode,
};

fn alloc_node() *TreeNode {
    return std.heap.c_allocator.create(TreeNode) catch unreachable;
}

fn bottom_up_tree(depth: usize) *TreeNode {
    const n = alloc_node();
    if (depth > 0) {
        n.left = bottom_up_tree(depth - 1);
        n.right = bottom_up_tree(depth - 1);
    } else {
        n.left = null;
        n.right = null;
    }
    return n;
}

fn item_check(n: *const TreeNode) i64 {
    if (n.left == null) return 1;
    return 1 + item_check(n.left.?) + item_check(n.right.?);
}

fn power_of_two(p: usize) i64 {
    var res: i64 = 1;
    var i: usize = 0;
    while (i < p) : (i += 1) res *= 2;
    return res;
}

pub fn main() void {
    const min_depth: usize = 4;
    const max_depth = MAX_DEPTH;
    const stretch_depth = max_depth + 1;

    const stretch = bottom_up_tree(stretch_depth);
    _ = printf("stretch tree of depth %d check: %lld\n", @as(c_int, @intCast(stretch_depth)), @as(c_longlong, item_check(stretch)));

    const long_lived = bottom_up_tree(max_depth);

    var depth: usize = min_depth;
    while (depth <= max_depth) : (depth += 2) {
        const iterations = power_of_two(max_depth - depth + min_depth);
        var check: i64 = 0;
        var i: i64 = 0;
        while (i < iterations) : (i += 1) {
            const t = bottom_up_tree(depth);
            check += item_check(t);
        }
        _ = printf("%lld trees of depth %d check: %lld\n", @as(c_longlong, iterations), @as(c_int, @intCast(depth)), @as(c_longlong, check));
    }

    _ = printf("long lived tree of depth %d check: %lld\n", @as(c_int, @intCast(max_depth)), @as(c_longlong, item_check(long_lived)));
}
