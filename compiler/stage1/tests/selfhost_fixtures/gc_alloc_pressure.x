// Selfhost acceptance fixture: steady-state allocation pressure used by the
// GC acceptance suite.  Each iteration allocates a short string, a record,
// and a map entry; the loop runs long enough that any collector must reclaim
// memory.  Output is deterministic and independent of the GC implementation.

record Pair {
    left: integer,
    right: string,
}

function main() {
    let rounds = argument_integer(1, 20000)
    let mutable acc = 0
    let mutable i = 0
    while i < rounds {
        let text = "item-" + string(i)
        let pair = Pair(left: i, right: text)
        let key = i % 97
        acc += pair.left + pair.right.length() + key
        if i % 1000 == 0 then {
            let mutable m: {integer: integer} = {}
            m[key] = i
            if key in m then {
                acc += m[key]
            }
        }
        i += 1
    }
    print("gc-pressure=" + string(acc))
}
