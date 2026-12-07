// bvh Kernel — build a BVH over 16384 boxes, then trace 20k rays through it.
//
// Mirrors c/bvh.c: median split on the longest axis, flat node arrays with
// explicit child slots, DFS traversal with the slab test, closest hit wins.
//
// State is structure-of-arrays over flat [float]/[integer] lists: box bounds
// and node bounds are six floats each, centres are three, so the build's
// selection sorts and the traversal's slab tests touch no heap objects.
import xlib.hash
import xlib.bench
import xlib.vecmath
import std.array

const BOXES = 16384
const RAYS = 20000
const LEAF_SIZE = 4

class BvhState {
    public let mutable box: [float]
    public let mutable centre: [float]
    public let mutable order: [integer]
    public let mutable node_start: [integer]
    public let mutable node_count: [integer]
    public let mutable node_bounds: [float]
    public let mutable child_left: [integer]
    public let mutable child_right: [integer]
    public let mutable next_node: [integer]
    public new() {
        this.box = [] as [float]
        this.centre = [] as [float]
        this.order = [] as [integer]
        this.node_start = [] as [integer]
        this.node_count = [] as [integer]
        this.node_bounds = [] as [float]
        this.child_left = [] as [integer]
        this.child_right = [] as [integer]
        this.next_node = [] as [integer]
    }
}

function fill_bounds(state: BvhState, start: integer, count: integer, node: integer) -> unit {
    let order = state.order
    let box = state.box
    let nb = state.node_bounds
    // Every index comes from the node's own slice of the order array, so
    // the probes need no bounds test.
    let f = order[start] * 6
    let mut mn_x = 0.0
    let mut mn_y = 0.0
    let mut mn_z = 0.0
    let mut mx_x = 0.0
    let mut mx_y = 0.0
    let mut mx_z = 0.0
    unsafe {
        mn_x = x_list_get_double_unchecked(box, f)
        mn_y = x_list_get_double_unchecked(box, f + 1)
        mn_z = x_list_get_double_unchecked(box, f + 2)
        mx_x = x_list_get_double_unchecked(box, f + 3)
        mx_y = x_list_get_double_unchecked(box, f + 4)
        mx_z = x_list_get_double_unchecked(box, f + 5)
    }
    let mut i = 1
    while i < count {
        let c = order[start + i] * 6
        let mut c0 = 0.0
        let mut c1 = 0.0
        let mut c2 = 0.0
        let mut c3 = 0.0
        let mut c4 = 0.0
        let mut c5 = 0.0
        unsafe {
            c0 = x_list_get_double_unchecked(box, c)
            c1 = x_list_get_double_unchecked(box, c + 1)
            c2 = x_list_get_double_unchecked(box, c + 2)
            c3 = x_list_get_double_unchecked(box, c + 3)
            c4 = x_list_get_double_unchecked(box, c + 4)
            c5 = x_list_get_double_unchecked(box, c + 5)
        }
        if c0 < mn_x { mn_x = c0 }
        if c1 < mn_y { mn_y = c1 }
        if c2 < mn_z { mn_z = c2 }
        if c3 > mx_x { mx_x = c3 }
        if c4 > mx_y { mx_y = c4 }
        if c5 > mx_z { mx_z = c5 }
        i = i + 1
    }
    let b = node * 6
    unsafe {
        x_list_set_double_unchecked(nb, b, mn_x)
        x_list_set_double_unchecked(nb, b + 1, mn_y)
        x_list_set_double_unchecked(nb, b + 2, mn_z)
        x_list_set_double_unchecked(nb, b + 3, mx_x)
        x_list_set_double_unchecked(nb, b + 4, mx_y)
        x_list_set_double_unchecked(nb, b + 5, mx_z)
    }
}

function build(state: BvhState, start: integer, count: integer) -> integer {
    let order = state.order
    let centre = state.centre
    let node = state.next_node[0]
    state.next_node[0] = node + 1
    unsafe {
        x_list_set_int_unchecked(state.node_start, node, start)
        x_list_set_int_unchecked(state.node_count, node, count)
    }
    fill_bounds(state, start, count, node)
    if count <= LEAF_SIZE {
        return node
    }
    let nb = state.node_bounds
    let b = node * 6
    let ex = nb[b + 3] - nb[b]
    let ey = nb[b + 4] - nb[b + 1]
    let ez = nb[b + 5] - nb[b + 2]
    let mut axis = 0
    if ey > ex and ey >= ez {
        axis = 1
    } else {
        if ez > ex and ez > ey {
            axis = 2
        }
    }
    let mid = count / 2
    let mut i = 0
    while i < mid {
        let mut best = start + i
        let mut best_c = 0.0
        unsafe {
            best_c = x_list_get_double_unchecked(centre, x_list_get_int_unchecked(order, best) * 3 + axis)
        }
        let mut j = start + i + 1
        // Two candidates per step: their order/centre loads are independent,
        // and the strict comparison still keeps the earliest minimum.
        let jend = start + count
        while j + 1 < jend {
            let mut o0 = 0
            let mut o1 = 0
            unsafe {
                o0 = x_list_get_int_unchecked(order, j)
                o1 = x_list_get_int_unchecked(order, j + 1)
            }
            let mut c0 = 0.0
            let mut c1 = 0.0
            unsafe {
                c0 = x_list_get_double_unchecked(centre, o0 * 3 + axis)
                c1 = x_list_get_double_unchecked(centre, o1 * 3 + axis)
            }
            if c0 < best_c {
                best = j
                best_c = c0
            }
            if c1 < best_c {
                best = j + 1
                best_c = c1
            }
            j = j + 2
        }
        while j < jend {
            let mut cj = 0.0
            unsafe {
                cj = x_list_get_double_unchecked(centre, x_list_get_int_unchecked(order, j) * 3 + axis)
            }
            if cj < best_c {
                best = j
                best_c = cj
            }
            j = j + 1
        }
        unsafe {
            let t = x_list_get_int_unchecked(order, start + i)
            x_list_set_int_unchecked(order, start + i, x_list_get_int_unchecked(order, best))
            x_list_set_int_unchecked(order, best, t)
        }
        i = i + 1
    }
    state.child_left[node] = build(state, start, mid)
    state.child_right[node] = build(state, start + mid, count - mid)
    node
}

function slab_hit(mn_x: float, mn_y: float, mn_z: float, mx_x: float, mx_y: float, mx_z: float, ox: float, oy: float, oz: float, dx: float, dy: float, dz: float) -> float {
    let mut tmin = 0.0 - 1e30
    let mut tmax = 1e30
    let mut k = 0
    while k < 3 {
        let d = if k == 0 { dx } else { if k == 1 { dy } else { dz } }
        let o = if k == 0 { ox } else { if k == 1 { oy } else { oz } }
        let mn = if k == 0 { mn_x } else { if k == 1 { mn_y } else { mn_z } }
        let mx = if k == 0 { mx_x } else { if k == 1 { mx_y } else { mx_z } }
        if d > 0.0 - 1e-12 and d < 1e-12 {
            if o < mn or o > mx {
                return 0.0 - 1.0
            }
        } else {
            let t1 = (mn - o) / d
            let t2 = (mx - o) / d
            let mut lo_t = t1
            let mut hi_t = t2
            if t1 > t2 {
                lo_t = t2
                hi_t = t1
            }
            if lo_t > tmin {
                tmin = lo_t
            }
            if hi_t < tmax {
                tmax = hi_t
            }
            if tmin > tmax {
                return 0.0 - 1.0
            }
        }
        k = k + 1
    }
    if tmax < 0.0 {
        return 0.0 - 1.0
    }
    if tmin < 0.0 { 0.0 } else { tmin }
}

function run(state: BvhState) -> integer {
    let order = state.order
    let mut i = 0
    while i < BOXES {
        order[i] = i
        i = i + 1
    }
    state.next_node[0] = 0
    let root = build(state, 0, BOXES)
    let nodes = state.next_node[0]
    let node_bounds = state.node_bounds
    let node_start = state.node_start
    let node_count = state.node_count
    let child_left = state.child_left
    let child_right = state.child_right
    let box = state.box
    let mut h = 0
    let mut hits = 0
    let mut misses = 0
    let mut r = 0
    while r < RAYS {
        let hh = mix64(r ^ 0xb4a7)
        let ox = (hh & 255) as float - 128.0
        let oy = ((hh >> 8) & 255) as float - 128.0
        let oz = ((hh >> 16) & 255) as float - 128.0
        // vec3_norm of the direction
        let ddx = ((hh >> 24) & 255) as float - 128.0
        let ddy = ((hh >> 32) & 255) as float - 128.0
        let ddz = ((hh >> 40) & 255) as float - 128.0
        let l = sqrt(ddx * ddx + ddy * ddy + ddz * ddz)
        let mut dx = ddx
        let mut dy = ddy
        let mut dz = ddz
        if l < 1e-9 {
            dx = 0.0
            dy = 0.0
            dz = 0.0
        } else {
            let inv = 1.0 / l
            dx = ddx * inv
            dy = ddy * inv
            dz = ddz * inv
        }
        let mut best = 1e30
        let mut best_idx = 0 - 1
        // Fixed traversal stack: value storage, no per-ray allocation.
        let mut stack: [integer; 256]
        let mut sp = 0
        stack[sp] = root
        sp = sp + 1
        while sp > 0 {
            sp = sp - 1
            let node = stack[sp]
            let nb0 = node * 6
            let mut a0 = 0.0
            let mut a1 = 0.0
            let mut a2 = 0.0
            let mut a3 = 0.0
            let mut a4 = 0.0
            let mut a5 = 0.0
            unsafe {
                a0 = x_list_get_double_unchecked(node_bounds, nb0)
                a1 = x_list_get_double_unchecked(node_bounds, nb0 + 1)
                a2 = x_list_get_double_unchecked(node_bounds, nb0 + 2)
                a3 = x_list_get_double_unchecked(node_bounds, nb0 + 3)
                a4 = x_list_get_double_unchecked(node_bounds, nb0 + 4)
                a5 = x_list_get_double_unchecked(node_bounds, nb0 + 5)
            }
            let entry = slab_hit(a0, a1, a2, a3, a4, a5, ox, oy, oz, dx, dy, dz)
            if entry >= 0.0 and entry < best {
                let mut cnt = 0
                unsafe { cnt = x_list_get_int_unchecked(node_count, node) }
                if cnt <= LEAF_SIZE {
                    let mut k = 0
                    while k < cnt {
                        let mut idx = 0
                        unsafe {
                            idx = x_list_get_int_unchecked(order, x_list_get_int_unchecked(node_start, node) + k)
                        }
                        let b6 = idx * 6
                        let mut b0 = 0.0
                        let mut b1 = 0.0
                        let mut b2 = 0.0
                        let mut b3 = 0.0
                        let mut b4 = 0.0
                        let mut b5 = 0.0
                        unsafe {
                            b0 = x_list_get_double_unchecked(box, b6)
                            b1 = x_list_get_double_unchecked(box, b6 + 1)
                            b2 = x_list_get_double_unchecked(box, b6 + 2)
                            b3 = x_list_get_double_unchecked(box, b6 + 3)
                            b4 = x_list_get_double_unchecked(box, b6 + 4)
                            b5 = x_list_get_double_unchecked(box, b6 + 5)
                        }
                        let th = slab_hit(b0, b1, b2, b3, b4, b5, ox, oy, oz, dx, dy, dz)
                        if th >= 0.0 and th < best {
                            best = th
                            best_idx = idx
                        }
                        k = k + 1
                    }
                } else {
                    let mut cl = 0
                    let mut cr = 0
                    unsafe {
                        cr = x_list_get_int_unchecked(child_right, node)
                        cl = x_list_get_int_unchecked(child_left, node)
                    }
                    stack[sp] = cr
                    sp = sp + 1
                    stack[sp] = cl
                    sp = sp + 1
                }
            }
        }
        if best_idx >= 0 {
            hits = hits + 1
            h = hash_add(h, (best_idx << 32) | r)
            h = hash_add(h, float_bits64(best))
        } else {
            misses = misses + 1
        }
        r = r + 1
    }
    h = hash_add(h, (hits << 32) | misses)
    i = 0
    while i < nodes {
        h = hash_add(h, float_bits64(node_bounds[i * 6]))
        h = hash_add(h, float_bits64(node_bounds[i * 6 + 4]))
        i = i + 1
    }
    h
}

function main() -> integer {
    let state = BvhState()
    let mut i = 0
    while i < BOXES {
        let hv = mix64(i ^ 0xb0f7)
        let cx = (hv & 1023) as float * 0.125
        let cy = ((hv >> 10) & 1023) as float * 0.125
        let cz = ((hv >> 20) & 1023) as float * 0.125
        let e = 0.125 + ((hv >> 30) & 15) as float * 0.0625
        state.centre.push(cx)
        state.centre.push(cy)
        state.centre.push(cz)
        state.box.push(cx - e)
        state.box.push(cy - e)
        state.box.push(cz - e)
        state.box.push(cx + e)
        state.box.push(cy + e)
        state.box.push(cz + e)
        state.order.push(0)
        i = i + 1
    }
    // Node arrays: at most 2*BOXES nodes; pre-size the lists.
    i = 0
    while i < BOXES * 2 {
        state.node_start.push(0)
        state.node_count.push(0)
        state.child_left.push(0)
        state.child_right.push(0)
        let mut k = 0
        while k < 6 {
            state.node_bounds.push(0.0)
            k = k + 1
        }
        i = i + 1
    }
    state.next_node.push(0)
    let n = reps()
    let mut check = run(state)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(state)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("bvh", min_time(times), median_time(times), check)
    0
}
