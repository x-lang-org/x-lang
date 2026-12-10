// Shared graph generation and searches for the LangArena Graph::* tasks
// (port of graph_path.c from LangArena's C reference, MIT).  The graph is a
// chain 0-1-...-(n-1) plus jumps drawn from the LangArena RNG, exactly as
// the reference builds it.  Adjacency is stored CSR-style: the RNG is
// replayed a second time and each edge appended to both endpoints, which
// reproduces the reference per-vertex insertion order (it matters for DFS
// and A*).
import helper

let mutable gp_n = 0
let mutable gp_jumps = 0
let mutable gp_jump_len = 0
let mutable gp_off = array_filled_int(1, 0)
let mutable gp_adj = array_filled_int(1, 0)
let mutable gp_deg = array_filled_int(1, 0)

let gp_int_max = 2147483647

function gp_build(n: integer, jumps: integer, jump_len: integer) -> unit {
    gp_n = n
    gp_jumps = jumps
    gp_jump_len = jump_len
    let half = jump_len / 2
    helper_reset()
    gp_deg = array_filled_int(n, 0)
    let mutable i = 1
    while i < n {
        gp_deg[i] = gp_deg[i] + 1
        gp_deg[i - 1] = gp_deg[i - 1] + 1
        i = i + 1
    }
    let mutable v = 0
    while v < n {
        let nj = helper_next_int(jumps)
        let mutable j = 0
        while j < nj {
            let u = v + helper_next_int(jump_len) - half
            if u >= 0 && u < n && u != v {
                gp_deg[v] = gp_deg[v] + 1
                gp_deg[u] = gp_deg[u] + 1
            }
            j = j + 1
        }
        v = v + 1
    }
    gp_off = array_filled_int(n + 1, 0)
    let mutable sum = 0
    i = 0
    while i < n {
        gp_off[i] = sum
        sum = sum + gp_deg[i]
        i = i + 1
    }
    gp_off[n] = sum
    gp_adj = array_filled_int(sum, 0)
    let cursor = array_filled_int(n, 0)
    i = 0
    while i < n {
        cursor[i] = gp_off[i]
        i = i + 1
    }
    helper_reset()
    i = 1
    while i < n {
        gp_adj[cursor[i]] = i - 1
        cursor[i] = cursor[i] + 1
        gp_adj[cursor[i - 1]] = i
        cursor[i - 1] = cursor[i - 1] + 1
        i = i + 1
    }
    v = 0
    while v < n {
        let nj = helper_next_int(jumps)
        let mutable j = 0
        while j < nj {
            let u = v + helper_next_int(jump_len) - half
            if u >= 0 && u < n && u != v {
                gp_adj[cursor[v]] = u
                cursor[v] = cursor[v] + 1
                gp_adj[cursor[u]] = v
                cursor[u] = cursor[u] + 1
            }
            j = j + 1
        }
        v = v + 1
    }
    return
}

// BFS; returns the distance to `target` or -1.  Same visit order as the
// reference (queue, adjacency in insertion order).
function gp_bfs(start: integer, target: integer) -> integer {
    if start == target { return 0 }
    let n = gp_n
    let visited = array_filled_int(n, 0)
    let qv = array_filled_int(n, 0)
    let qd = array_filled_int(n, 0)
    visited[start] = 1
    qv[0] = start
    let mutable front = 0
    let mutable rear = 1
    while front < rear {
        let v = qv[front]
        let d = qd[front]
        front = front + 1
        let e = gp_off[v + 1]
        let mutable i = gp_off[v]
        while i < e {
            let nb = gp_adj[i]
            if nb == target { return d + 1 }
            if visited[nb] == 0 {
                visited[nb] = 1
                qv[rear] = nb
                qd[rear] = d + 1
                rear = rear + 1
            }
            i = i + 1
        }
    }
    return -1
}

// DFS with an explicit stack; the reference marks vertices visited when
// popped, not when pushed, and keeps the best distance seen.
function gp_dfs(start: integer, target: integer) -> integer {
    if start == target { return 0 }
    let n = gp_n
    let visited = array_filled_int(n, 0)
    let sv = array_filled_int(n + n, 0)
    let sd = array_filled_int(n + n, 0)
    sv[0] = start
    sd[0] = 0
    let mutable top = 1
    let mutable best = gp_int_max
    while top > 0 {
        top = top - 1
        let v = sv[top]
        let d = sd[top]
        if visited[v] == 0 && d < best {
            visited[v] = 1
            let e = gp_off[v + 1]
            let mutable i = gp_off[v]
            while i < e {
                let nb = gp_adj[i]
                if nb == target {
                    if d + 1 < best { best = d + 1 }
                } else if visited[nb] == 0 {
                    sv[top] = nb
                    sd[top] = d + 1
                    top = top + 1
                }
                i = i + 1
            }
        }
    }
    if best == gp_int_max { return -1 }
    return best
}

// A* with the reference's binary heap.  The tie-breaking (<= while sifting
// up, strict < while sifting down) must match to reproduce the reference's
// non-optimal result on this graph.
let mutable gp_pq_v = array_filled_int(1048576, 0)
let mutable gp_pq_p = array_filled_int(1048576, 0)
let mutable gp_pq_size = 0

function gp_pq_push(v: integer, pri: integer) -> unit {
    let mutable i = gp_pq_size
    gp_pq_size = gp_pq_size + 1
    while i > 0 {
        let parent = (i - 1) / 2
        if gp_pq_p[parent] <= pri { break }
        gp_pq_v[i] = gp_pq_v[parent]
        gp_pq_p[i] = gp_pq_p[parent]
        i = parent
    }
    gp_pq_v[i] = v
    gp_pq_p[i] = pri
    return
}

function gp_pq_pop() -> integer {
    let minv = gp_pq_v[0]
    gp_pq_size = gp_pq_size - 1
    if gp_pq_size > 0 {
        let lastv = gp_pq_v[gp_pq_size]
        let lastp = gp_pq_p[gp_pq_size]
        let mutable i = 0
        while true {
            let left = 2 * i + 1
            let right = 2 * i + 2
            let mutable smallest = i
            if left < gp_pq_size && gp_pq_p[left] < gp_pq_p[smallest] {
                smallest = left
            }
            if right < gp_pq_size && gp_pq_p[right] < gp_pq_p[smallest] {
                smallest = right
            }
            if smallest == i { break }
            gp_pq_v[i] = gp_pq_v[smallest]
            gp_pq_p[i] = gp_pq_p[smallest]
            i = smallest
        }
        gp_pq_v[i] = lastv
        gp_pq_p[i] = lastp
    }
    return minv
}

function gp_astar(start: integer, target: integer) -> integer {
    if start == target { return 0 }
    let n = gp_n
    let g = array_filled_int(n, gp_int_max)
    let bf = array_filled_int(n, gp_int_max)
    g[start] = 0
    let f0 = target - start
    bf[start] = f0
    gp_pq_size = 0
    gp_pq_push(start, f0)
    while gp_pq_size > 0 {
        let cur = gp_pq_pop()
        if cur == target { return g[cur] }
        let gc = g[cur]
        let e = gp_off[cur + 1]
        let mutable i = gp_off[cur]
        while i < e {
            let nb = gp_adj[i]
            let tg = gc + 1
            if tg < g[nb] {
                g[nb] = tg
                let fn = tg + (target - nb)
                if fn < bf[nb] {
                    bf[nb] = fn
                    gp_pq_push(nb, fn)
                }
            }
            i = i + 1
        }
    }
    return -1
}
