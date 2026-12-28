// Selfhost acceptance fixture: long-lived objects must stay reachable while
// short-lived garbage is reclaimed around them.  A live list of rooted
// records/strings is kept and verified at the end; the collector must not
// corrupt or free any survivor regardless of which GC implementation runs.

choice Slot {
    empty,
    filled(label: string, weight: integer),
}

function main() {
    let count = argument_integer(1, 5000)
    let mutable live: [Slot] = []
    let mutable i = 0
    while i < count {
        if i % 3 == 0 then {
            live.push(Slot.empty)
        } else {
            live.push(Slot.filled(label: "slot-" + string(i), weight: i * 7))
        }
        // Allocate garbage between survivors.
        let temp = "garbage-" + string(i) + "-" + string(i * 3)
        if temp.length() < 0 then { print("impossible") }
        i += 1
    }
    let mutable weighted = 0
    let mutable filled_count = 0
    let mutable label_chars = 0
    for slot in live {
        when slot is {
            Slot.empty => { }
            Slot.filled(label: label, weight: w) => {
                filled_count += 1
                weighted += w
                label_chars += label.length()
            }
        }
    }
    print("filled=" + string(filled_count) + " weighted=" + string(weighted) + " label_chars=" + string(label_chars))
    // Trigger an explicit collection and verify survivors again.
    _runtime_gc_collect()
    let mutable rechecked = 0
    for slot in live {
        when slot is {
            Slot.empty => { }
            Slot.filled(label: label, weight: w) => {
                rechecked += label.length() + w
            }
        }
    }
    print("after_gc=" + string(rechecked))
}
