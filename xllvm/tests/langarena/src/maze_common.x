// Shared maze generation and pathfinding for the LangArena Maze::* tasks
// (port of maze.c from LangArena's C reference, MIT).
//
// Cell kinds: 0 wall, 1 space, 2 start, 3 finish, 4 border.  Every interior
// cell owns a shuffled order of its four neighbors [up, down, right, left],
// produced once from the LangArena RNG; that order decides how the maze is
// dug and how BFS/A* break ties, so it must be replayed exactly.  The order
// is packed as four 2-bit direction ids (0 up, 1 down, 2 right, 3 left).
import helper

let mutable mz_w = 1400
let mutable mz_h = 1400
let mutable mz_n = 1960000
let mutable mz_kind = array_filled_int(1, 0)
let mutable mz_perm = array_filled_int(1, 0)
let mutable mz_stack = array_filled_int(1, 0)
let mz_int_max = 2147483647

let mutable mz_last_mid_xy = 0

function mz_nb(v: integer, t: integer) -> integer {
    let d = (mz_perm[v] >> (t + t)) & 3
    if d == 0 { return v - mz_w }
    if d == 1 { return v + mz_w }
    if d == 2 { return v + 1 }
    return v - 1
}

function mz_walkable(k: integer) -> boolean {
    return k == 1 || k == 2 || k == 3
}

function mz_setup(w: integer, h: integer) -> unit {
    mz_w = w
    mz_h = h
    mz_n = w * h
    helper_reset()
    mz_kind = array_filled_int(mz_n, 0)
    mz_perm = array_filled_int(mz_n, 0)
    let mutable y = 0
    while y < h {
        let mutable x = 0
        while x < w {
            if x == 0 || y == 0 || x == w - 1 || y == h - 1 {
                mz_kind[y * w + x] = 4
            }
            x = x + 1
        }
        y = y + 1
    }
    mz_kind[w + 1] = 2
    mz_kind[(h - 2) * w + (w - 2)] = 3
    y = 1
    while y < h - 1 {
        let mutable x = 1
        while x < w - 1 {
            let v = y * w + x
            let mutable code = 228
            let mutable t = 0
            while t < 4 {
                let i = helper_next_int(4)
                let j = helper_next_int(4)
                if i != j {
                    let di = (code >> (i + i)) & 3
                    let dj = (code >> (j + j)) & 3
                    code = code - (di << (i + i)) - (dj << (j + j)) +
                           (dj << (i + i)) + (di << (j + j))
                }
                t = t + 1
            }
            mz_perm[v] = code
            x = x + 1
        }
        y = y + 1
    }
    mz_stack = array_filled_int(mz_n * 4, 0)
    return
}

function mz_reset() -> unit {
    let n = mz_n
    let mutable v = 0
    while v < n {
        if mz_kind[v] == 1 { mz_kind[v] = 0 }
        v = v + 1
    }
    mz_kind[mz_w + 1] = 2
    mz_kind[(mz_h - 2) * mz_w + (mz_w - 2)] = 3
    return
}

// Depth-first carving: pop a cell, keep it only when exactly one neighbour
// is already open, then open it and push its wall neighbours.
function mz_dig(cell0: integer) -> unit {
    mz_stack[0] = cell0
    let mutable top = 1
    while top > 0 {
        top = top - 1
        let cell = mz_stack[top]
        let mutable walkable = 0
        let mutable t = 0
        while t < 4 {
            if mz_walkable(mz_kind[mz_nb(cell, t)]) {
                walkable = walkable + 1
            }
            t = t + 1
        }
        if walkable == 1 {
            mz_kind[cell] = 1
            t = 0
            while t < 4 {
                let nbr = mz_nb(cell, t)
                if mz_kind[nbr] == 0 {
                    mz_stack[top] = nbr
                    top = top + 1
                }
                t = t + 1
            }
        }
    }
    return
}

function mz_ensure_open(cell: integer) -> unit {
    mz_kind[cell] = 1
    let mutable walkable = 0
    let mutable t = 0
    while t < 4 {
        if mz_walkable(mz_kind[mz_nb(cell, t)]) {
            walkable = walkable + 1
        }
        t = t + 1
    }
    if walkable > 1 { return }
    t = 0
    while t < 4 {
        let nbr = mz_nb(cell, t)
        if mz_kind[nbr] == 0 { mz_ensure_open(nbr) }
        t = t + 1
    }
    return
}

function mz_generate() -> unit {
    let start = mz_w + 1
    let mutable t = 0
    while t < 4 {
        let nbr = mz_nb(start, t)
        if mz_kind[nbr] == 0 { mz_dig(nbr) }
        t = t + 1
    }
    let finish = (mz_h - 2) * mz_w + (mz_w - 2)
    t = 0
    while t < 4 {
        let nbr = mz_nb(finish, t)
        if mz_kind[nbr] == 0 { mz_ensure_open(nbr) }
        t = t + 1
    }
    return
}

function mz_checksum() -> integer {
    let mut hasher = 2166136261
    let w = mz_w
    let h = mz_h
    let mutable y = 0
    while y < h {
        let mutable x = 0
        while x < w {
            if mz_kind[y * w + x] == 1 {
                hasher = ((hasher ^ (x * y)) * 16777619) & 4294967295
            }
            x = x + 1
        }
        y = y + 1
    }
    return hasher
}

// ---- BFS -----------------------------------------------------------------
// Buffers are global and reused; `mz_vtag` stamps visited cells with the
// current run id so no clearing pass is needed.
let mutable mz_vtag = array_filled_int(1, 0)
let mutable mz_par = array_filled_int(1, 0)
let mutable mz_queue = array_filled_int(1, 0)
let mutable mz_rid = 0

function mz_alloc_bfs() -> unit {
    mz_vtag = array_filled_int(mz_n, 0)
    mz_par = array_filled_int(mz_n, -1)
    mz_queue = array_filled_int(mz_n, 0)
    return
}

function mz_bfs(start: integer, finish: integer) -> integer {
    mz_rid = mz_rid + 1
    let rid = mz_rid
    let w = mz_w
    if start == finish {
        mz_last_mid_xy = (start % w) * (start / w)
        return 1
    }
    mz_vtag[start] = rid
    mz_par[start] = -1
    mz_queue[0] = start
    let mutable front = 0
    let mutable rear = 1
    while front < rear {
        let cur = mz_queue[front]
        front = front + 1
        let mutable t = 0
        while t < 4 {
            let nbr = mz_nb(cur, t)
            if nbr == finish {
                let mutable chain = 0
                let mutable c = cur
                while c != -1 {
                    chain = chain + 1
                    c = mz_par[c]
                }
                let length = chain + 1
                let p = length / 2
                if p == chain {
                    mz_last_mid_xy = (finish % w) * (finish / w)
                } else {
                    let mutable steps = chain - 1 - p
                    let mutable c2 = cur
                    while steps > 0 {
                        c2 = mz_par[c2]
                        steps = steps - 1
                    }
                    mz_last_mid_xy = (c2 % w) * (c2 / w)
                }
                return length
            }
            if mz_walkable(mz_kind[nbr]) && mz_vtag[nbr] != rid {
                mz_vtag[nbr] = rid
                mz_par[nbr] = cur
                mz_queue[rear] = nbr
                rear = rear + 1
            }
            t = t + 1
        }
    }
    mz_last_mid_xy = 0
    return 0
}

// ---- A* ------------------------------------------------------------------
function mz_abs(v: integer) -> integer {
    if v < 0 { return -v }
    return v
}

function mz_manhattan(a: integer, b: integer) -> integer {
    return mz_abs(a % mz_w - b % mz_w) + mz_abs(a / mz_w - b / mz_w)
}

let mutable mz_pq_v = array_filled_int(1048576, 0)
let mutable mz_pq_p = array_filled_int(1048576, 0)
let mutable mz_pq_size = 0

function mz_pq_push(vertex: integer, priority: integer) -> unit {
    let mutable i = mz_pq_size
    mz_pq_size = mz_pq_size + 1
    while i > 0 {
        let parent = (i - 1) / 2
        if mz_pq_p[parent] <= priority { break }
        mz_pq_v[i] = mz_pq_v[parent]
        mz_pq_p[i] = mz_pq_p[parent]
        i = parent
    }
    mz_pq_v[i] = vertex
    mz_pq_p[i] = priority
    return
}

function mz_pq_pop() -> integer {
    let minv = mz_pq_v[0]
    mz_pq_size = mz_pq_size - 1
    if mz_pq_size > 0 {
        let lastv = mz_pq_v[mz_pq_size]
        let lastp = mz_pq_p[mz_pq_size]
        let mutable i = 0
        while true {
            let left = 2 * i + 1
            let right = 2 * i + 2
            let mutable smallest = i
            if left < mz_pq_size && mz_pq_p[left] < mz_pq_p[smallest] {
                smallest = left
            }
            if right < mz_pq_size && mz_pq_p[right] < mz_pq_p[smallest] {
                smallest = right
            }
            if smallest == i { break }
            mz_pq_v[i] = mz_pq_v[smallest]
            mz_pq_p[i] = mz_pq_p[smallest]
            i = smallest
        }
        mz_pq_v[i] = lastv
        mz_pq_p[i] = lastp
    }
    return minv
}

let mutable mz_came = array_filled_int(1, 0)
let mutable mz_g = array_filled_int(1, 0)
let mutable mz_bf = array_filled_int(1, 0)
let mutable mz_gtag = array_filled_int(1, 0)

function mz_alloc_astar() -> unit {
    mz_came = array_filled_int(mz_n, -1)
    mz_g = array_filled_int(mz_n, 0)
    mz_bf = array_filled_int(mz_n, 0)
    mz_gtag = array_filled_int(mz_n, 0)
    return
}

function mz_astar(start: integer, finish: integer) -> integer {
    mz_rid = mz_rid + 1
    let rid = mz_rid
    let w = mz_w
    if start == finish {
        mz_last_mid_xy = (start % w) * (start / w)
        return 1
    }
    mz_g[start] = 0
    mz_gtag[start] = rid
    let f0 = mz_manhattan(start, finish)
    mz_bf[start] = f0
    mz_pq_size = 0
    mz_pq_push(start, f0)
    while mz_pq_size > 0 {
        let cur = mz_pq_pop()
        if cur == finish {
            let mutable chain = 0
            let mutable c = cur
            while c != -1 {
                chain = chain + 1
                c = mz_came[c]
            }
            let length = chain
            let p = length / 2
            let mutable steps = length - 1 - p
            let mutable c2 = cur
            while steps > 0 {
                c2 = mz_came[c2]
                steps = steps - 1
            }
            mz_last_mid_xy = (c2 % w) * (c2 / w)
            return length
        }
        let cg = mz_g[cur]
        let mutable t = 0
        while t < 4 {
            let nbr = mz_nb(cur, t)
            if mz_walkable(mz_kind[nbr]) {
                let tg = cg + 1
                let mutable old_g = mz_int_max
                if mz_gtag[nbr] == rid { old_g = mz_g[nbr] }
                if tg < old_g {
                    let touched = mz_gtag[nbr] == rid
                    mz_gtag[nbr] = rid
                    mz_g[nbr] = tg
                    mz_came[nbr] = cur
                    let fn = tg + mz_manhattan(nbr, finish)
                    let mutable improve = true
                    if touched && fn >= mz_bf[nbr] { improve = false }
                    if improve {
                        mz_bf[nbr] = fn
                        mz_pq_push(nbr, fn)
                    }
                }
            }
            t = t + 1
        }
    }
    mz_last_mid_xy = 0
    return 0
}
