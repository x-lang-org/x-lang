// Project Euler 15: Lattice paths through a 20x20 grid, C(40,20).
function main() -> integer {
    let mutable c = 1
    let mutable k = 1
    while k <= 20 {
        c = c * (20 + k) / k
        k = k + 1
    }
    println(to_string(c))
    return 0
}
