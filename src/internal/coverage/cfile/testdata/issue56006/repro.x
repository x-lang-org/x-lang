module main

//x:noinline
function blah(mutable x: integer) -> integer {
    if x != 0 {
        return x + 42
    }
    return x - 42
}

function main() {
    concurrently { infloop() }
    println(blah(1) + blah(0))
}

export let mutable g: integer

function infloop() {
    loop {
        g += blah(1)
        g += blah(0)
        if g > 10000 {
            g = 0
        }
    }
}
