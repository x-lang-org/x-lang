// sort Kernel — deterministic introsort over 2^19 unsigned 64-bit integer keys.
//
// Same algorithm and comparison order as c/sort.c so the checksums agree:
// insertion sort below 16 elements, median-of-three pivot, heapsort fallback
// past 2*log2(n) depth. `KEYS` and the sampling stride are shared constants.
import xlib.hash
import xlib.bench

const KEYS = 1 << 19
const SAMPLE_STRIDE = 977
const DRAIN = 16

// List passed as mutable container (lists are reference values in X).
class SortState {
    public let mutable keys: [integer]
    public let mutable initial: [integer]

    public new() {
        this.keys = [] as [integer]
        this.initial = [] as [integer]
    }
}

// Heap sift-down over the region a[base .. base+n). `root` is relative to
// `base`; every access adds it, so the heap relation stays consistent when
// introsort recurses into a sub-range that does not start at 0.
function sift_down(a: [integer], base: integer, root0: integer, n: integer) -> unit {
    let mutable root = root0
    let mutable running = true
    while running {
        let child = root * 2 + 1
        if child >= n {
            running = false
        } else {
            let mutable c = child
            if child + 1 < n {
                if a[base + child] < a[base + child + 1] {
                    c = child + 1
                }
            }
            if a[base + root] >= a[base + c] {
                running = false
            } else {
                let t = a[base + root]
                a[base + root] = a[base + c]
                a[base + c] = t
                root = c
            }
        }
    }
}

function heapsort_range(a: [integer], n0: integer, base: integer) -> unit {
    let mutable i = n0 / 2 - 1
    while i >= 0 {
        sift_down(a, base, i, n0)
        i = i - 1
    }
    let mutable end = n0 - 1
    while end > 0 {
        let t = a[base]
        a[base] = a[base + end]
        a[base + end] = t
        sift_down(a, base, 0, end)
        end = end - 1
    }
}

// Recursive introsort is expressed iteratively with an explicit range stack to
// match the C reference (which recurses only into the smaller side).
function introsort(a: [integer], n0: integer, depth0: integer, base: integer) -> unit {
    let mutable n = n0
    let mutable depth = depth0
    let mutable lo = base
    let mutable running = true
    while running {
        if n <= DRAIN {
            // insertion sort
            let mutable i = 1
            while i < n {
                let key = a[lo + i]
                let mutable j = i - 1
                while j >= 0 and a[lo + j] > key {
                    a[lo + j + 1] = a[lo + j]
                    j = j - 1
                }
                a[lo + j + 1] = key
                i = i + 1
            }
            running = false
        } else {
            if depth == 0 {
                heapsort_range(a, n, lo)
                running = false
            } else {
                depth = depth - 1
                let mid = n / 2
                if a[lo + mid] < a[lo] {
                    let t = a[lo + mid]
                    a[lo + mid] = a[lo]
                    a[lo] = t
                }
                if a[lo + n - 1] < a[lo] {
                    let t = a[lo + n - 1]
                    a[lo + n - 1] = a[lo]
                    a[lo] = t
                }
                if a[lo + n - 1] < a[lo + mid] {
                    let t = a[lo + n - 1]
                    a[lo + n - 1] = a[lo + mid]
                    a[lo + mid] = t
                }
                let pivot = a[lo + mid]
                a[lo + mid] = a[lo + n - 1]
                let mutable i = 0
                let mutable j = n - 2
                while i <= j {
                    while a[lo + i] < pivot {
                        i = i + 1
                    }
                    while j >= 0 and a[lo + j] > pivot {
                        j = j - 1
                    }
                    if i <= j {
                        let t = a[lo + i]
                        a[lo + i] = a[lo + j]
                        a[lo + j] = t
                        i = i + 1
                        j = j - 1
                    }
                }
                a[lo + n - 1] = a[lo + i]
                a[lo + i] = pivot
                let left_n = i
                let right_n = n - i - 1
                if left_n < right_n {
                    introsort(a, left_n, depth, lo)
                    lo = lo + i + 1
                    n = right_n
                } else {
                    introsort(a, right_n, depth, lo + i + 1)
                    n = i
                }
            }
        }
    }
}

function depth_limit(n0: integer) -> integer {
    let mutable n = n0
    let mutable d = 0
    while n > 1 {
        n = n >> 1
        d = d + 1
    }
    d * 2
}

function run(state: SortState) -> integer {
    let keys = state.keys
    let initial = state.initial
    let mutable i = 0
    while i < KEYS {
        keys[i] = initial[i]
        i = i + 1
    }
    introsort(keys, KEYS, depth_limit(KEYS), 0)
    let mutable h = 0
    i = 0
    while i < KEYS {
        h = hash_add(h, keys[i])
        i = i + SAMPLE_STRIDE
    }
    hash_add(h, keys[KEYS - 1])
}

function fill_list(n: integer, seed: integer) -> [integer] {
    let xs = [] as [integer]
    let rng = Rng(seed)
    let mutable i = 0
    while i < n {
        // 高位清零：X 的 integer 是有符号 64 位，C 参考按无符号比较；
        // 保持键值域非负，四语言的排序次序才一致。
        xs.push(rng.next() >> 1)
        i = i + 1
    }
    xs
}

function main() -> integer {
    let state = SortState()
    state.initial = fill_list(KEYS, 0x5027)
    state.keys = fill_list(KEYS, 0)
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
    report("sort", min_time(times), median_time(times), check)
    0
}
