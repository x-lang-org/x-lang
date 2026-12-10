// Project Euler 6: Sum square difference for 1..100.
function main() -> integer {
    let mutable sum_sq = 0
    let mutable sum = 0
    let mutable i = 1
    while i <= 100 {
        sum = sum + i
        sum_sq = sum_sq + i * i
        i = i + 1
    }
    let answer = sum * sum - sum_sq
    println(to_string(answer))
    return 0
}
