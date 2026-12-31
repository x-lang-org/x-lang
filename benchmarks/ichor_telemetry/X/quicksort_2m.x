function qsort_rec(mutable a: [integer], lo: integer, hi: integer) {
    if lo >= hi then { return }
    let pivot = a[lo + ((hi - lo) >> 1)]
    let mutable i = lo
    let mutable j = hi
    while i <= j {
        while a[i] < pivot { i += 1 }
        while a[j] > pivot { j -= 1 }
        if i <= j then {
            let t = a[i]
            a[i] = a[j]
            a[j] = t
            i += 1
            j -= 1
        }
    }
    if lo < j then { qsort_rec(a, lo, j) }
    if i < hi then { qsort_rec(a, i, hi) }
}

function main() {
    let n = 2000000
    let mutable a: [integer] = []
    let mutable st = 42
    let mutable i = 0
    while i < n {
        st = (st * 1103515245 + 12345) & 2147483647
        a.push(st)
        i += 1
    }
    qsort_rec(a, 0, n - 1)
    let mutable chk = 0
    i = 0
    while i < a.length() {
        if i > 0 and a[i - 1] > a[i] then { print("unsorted"); return }
        chk = (chk * 31 + a[i]) & 2147483647
        i += 1
    }
    print(chk)
}
