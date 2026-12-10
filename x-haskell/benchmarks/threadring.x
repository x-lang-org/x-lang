// thread-ring -- The Computer Language Benchmarks Game
// 503 linked threads pass one token N times; print the last receiver.
// The canonical program uses pre-emptive threads; our X subset has none,
// so the ring is simulated sequentially (the site lists single-scheduler
// implementations as valid alternative implementations).

constant RING: integer = 503

function next_thread(cur: integer) -> integer {
    if cur == RING { 1 } else { cur + 1 }
}

let n: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 1000 }

let mutable current: integer = 1
let mutable pass: integer = 0
while pass < n {
    current = next_thread(current)
    pass += 1
}
println(current)
