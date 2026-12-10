// Fannkuch-redux benchmark (Computer Language Benchmarks Game).
// Port of tests/benchmarks_game/fannkuch-redux.toml to the subset the
// OCaml native (C) backend supports. n = 7, as in the repository suite.

function create_array(size: integer, default_val: integer) {
    let mutable arr = []
    let mutable i = 0
    while i < size {
        arr.push(default_val)
        i = i + 1
    }
    arr
}

function fannkuch(n: integer) -> integer {
    let perm = create_array(n, 0)
    let perm1 = create_array(n, 0)
    let count = create_array(n, 0)

    let mutable i = 0
    while i < n {
        perm1[i] = i
        i = i + 1
    }

    let mutable r = n
    let mutable maxFlipsCount = 0
    let mutable checksum = 0
    let mutable permCount = 0
    let mutable running = true

    while running {
        while r != 1 {
            count[r - 1] = r
            r = r - 1
        }

        let mutable k = 0
        while k < n {
            perm[k] = perm1[k]
            k = k + 1
        }

        let mutable flipsCount = 0
        let mutable k0 = perm[0]
        if k0 != 0 {
            let mutable loop_flip = true
            while loop_flip {
                let mutable lo = 1
                let mutable hi = k0 - 1
                while lo < hi {
                    let t = perm[lo]
                    perm[lo] = perm[hi]
                    perm[hi] = t
                    lo = lo + 1
                    hi = hi - 1
                }

                let t = perm[0]
                perm[0] = perm[k0]
                perm[k0] = t

                flipsCount = flipsCount + 1
                k0 = perm[0]
                if k0 == 0 {
                    loop_flip = false
                }
            }
            if flipsCount > maxFlipsCount {
                maxFlipsCount = flipsCount
            }
        }

        if permCount % 2 == 0 {
            checksum = checksum + flipsCount
        } else {
            checksum = checksum - flipsCount
        }

        let mutable next_perm = true
        while next_perm {
            if r == n {
                println(checksum)
                running = false
                next_perm = false
            } else {
                let first = perm1[0]
                let mutable j = 0
                while j < r {
                    perm1[j] = perm1[j + 1]
                    j = j + 1
                }
                perm1[r] = first

                count[r] = count[r] - 1
                if count[r] > 0 {
                    next_perm = false
                } else {
                    r = r + 1
                }
            }
        }
        permCount = permCount + 1
    }
    maxFlipsCount
}

function main() -> integer {
    let max_flips = fannkuch(7)
    println("Pfannkuchen(7) = " + max_flips)
    0
}
