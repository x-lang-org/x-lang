module main

let mutable sink: integer

//x:noinline
function test() {
    concurrently { function() {
        }() }
    loop {
    }
}

function main() {
    test()
}
