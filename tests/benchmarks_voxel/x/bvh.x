// bvh Kernel — build a BVH over 16384 boxes, then trace 20k rays through it.
//
// Mirrors c/bvh.c: median split on the longest axis, flat node arrays with
// explicit child slots, DFS traversal with the slab test, closest hit wins.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BOXES = 16384
const RAYS = 20000
const LEAF_SIZE = 4

class Aabb {
    public let mutable min_x: float
    public let mutable min_y: float
    public let mutable min_z: float
    public let mutable max_x: float
    public let mutable max_y: float
    public let mutable max_z: float
    public new() {
        this.min_x = 0.0
        this.min_y = 0.0
        this.min_z = 0.0
        this.max_x = 0.0
        this.max_y = 0.0
        this.max_z = 0.0
    }
}

class BvhState {
    public let mutable box: [Aabb]
    public let mutable centre: [Vec3]
    public let mutable order: [integer]
    public let mutable node_start: [integer]
    public let mutable node_count: [integer]
    public let mutable node_bounds: [Aabb]
    public let mutable child_left: [integer]
    public let mutable child_right: [integer]
    public let mutable next_node: [integer]
    public new() {
        this.box = [] as [Aabb]
        this.centre = [] as [Vec3]
        this.order = [] as [integer]
        this.node_start = [] as [integer]
        this.node_count = [] as [integer]
        this.node_bounds = [] as [Aabb]
        this.child_left = [] as [integer]
        this.child_right = [] as [integer]
        this.next_node = [] as [integer]
    }
}

function bounds_of(state: BvhState, start: integer, count: integer) -> Aabb {
    let order = state.order
    let box = state.box
    let a = Aabb()
    let first = box[order[start]]
    a.min_x = first.min_x
    a.min_y = first.min_y
    a.min_z = first.min_z
    a.max_x = first.max_x
    a.max_y = first.max_y
    a.max_z = first.max_z
    let mut i = 1
    while i < count {
        let c = box[order[start + i]]
        if c.min_x < a.min_x { a.min_x = c.min_x }
        if c.min_y < a.min_y { a.min_y = c.min_y }
        if c.min_z < a.min_z { a.min_z = c.min_z }
        if c.max_x > a.max_x { a.max_x = c.max_x }
        if c.max_y > a.max_y { a.max_y = c.max_y }
        if c.max_z > a.max_z { a.max_z = c.max_z }
        i = i + 1
    }
    a
}

function build(state: BvhState, start: integer, count: integer) -> integer {
    let order = state.order
    let node = state.next_node[0]
    state.next_node[0] = node + 1
    state.node_start[node] = start
    state.node_count[node] = count
    state.node_bounds[node] = bounds_of(state, start, count)
    if count <= LEAF_SIZE {
        return node
    }
    let a = state.node_bounds[node]
    let ex = a.max_x - a.min_x
    let ey = a.max_y - a.min_y
    let ez = a.max_z - a.min_z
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
        let mut j = start + i + 1
        while j < start + count {
            let cj = if axis == 0 { state.centre[order[j]].x } else { if axis == 1 { state.centre[order[j]].y } else { state.centre[order[j]].z } }
            let cb = if axis == 0 { state.centre[order[best]].x } else { if axis == 1 { state.centre[order[best]].y } else { state.centre[order[best]].z } }
            if cj < cb {
                best = j
            }
            j = j + 1
        }
        let t = order[start + i]
        order[start + i] = order[best]
        order[best] = t
        i = i + 1
    }
    state.child_left[node] = build(state, start, mid)
    state.child_right[node] = build(state, start + mid, count - mid)
    node
}

function aabb_hit(origin: Vec3, dir: Vec3, a: Aabb) -> float {
    let mut tmin = 0.0 - 1e30
    let mut tmax = 1e30
    let mut k = 0
    while k < 3 {
        let d = if k == 0 { dir.x } else { if k == 1 { dir.y } else { dir.z } }
        let o = if k == 0 { origin.x } else { if k == 1 { origin.y } else { origin.z } }
        let mn = if k == 0 { a.min_x } else { if k == 1 { a.min_y } else { a.min_z } }
        let mx = if k == 0 { a.max_x } else { if k == 1 { a.max_y } else { a.max_z } }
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
    let mut h = 0
    let mut hits = 0
    let mut misses = 0
    let mut r = 0
    while r < RAYS {
        let hh = mix64(r ^ 0xb4a7)
        let origin = Vec3((hh & 255) as float - 128.0,
                          ((hh >> 8) & 255) as float - 128.0,
                          ((hh >> 16) & 255) as float - 128.0)
        let dir = vec3_norm(Vec3(((hh >> 24) & 255) as float - 128.0,
                                 ((hh >> 32) & 255) as float - 128.0,
                                 ((hh >> 40) & 255) as float - 128.0))
        let mut best = 1e30
        let mut best_idx = 0 - 1
        let stack = [] as [integer]
        let mut count = 0
        while count < 256 {
            stack.push(0)
            count = count + 1
        }
        let mut sp = 0
        stack[sp] = root
        sp = sp + 1
        while sp > 0 {
            sp = sp - 1
            let node = stack[sp]
            let entry = aabb_hit(origin, dir, state.node_bounds[node])
            if entry >= 0.0 and entry < best {
                if state.node_count[node] <= LEAF_SIZE {
                    let mut k = 0
                    while k < state.node_count[node] {
                        let idx = order[state.node_start[node] + k]
                        let th = aabb_hit(origin, dir, state.box[idx])
                        if th >= 0.0 and th < best {
                            best = th
                            best_idx = idx
                        }
                        k = k + 1
                    }
                } else {
                    stack[sp] = state.child_right[node]
                    sp = sp + 1
                    stack[sp] = state.child_left[node]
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
        h = hash_add(h, float_bits64(state.node_bounds[i].min_x))
        h = hash_add(h, float_bits64(state.node_bounds[i].max_y))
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
        state.centre.push(Vec3(cx, cy, cz))
        let b = Aabb()
        b.min_x = cx - e
        b.max_x = cx + e
        b.min_y = cy - e
        b.max_y = cy + e
        b.min_z = cz - e
        b.max_z = cz + e
        state.box.push(b)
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
        state.node_bounds.push(Aabb())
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
