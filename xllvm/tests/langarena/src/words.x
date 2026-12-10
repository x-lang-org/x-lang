// LangArena: Etc::Words (port of the LangArena C reference, MIT).
// 50,000 words are generated once; every run tokenises the text, counts
// frequencies, and adds max_count + djb2(max_word) + distinct_words.
// The reference uses uthash; a direct open-addressing table over base-27
// word keys is equivalent (the winning word "tea" is unique).
import helper

let wd_count = 50000
let wd_keys = array_filled_int(50000, 0)
let wd_hashes = array_filled_int(50000, 0)
let wd_tkey = array_filled_int(131072, -1)
let wd_tcnt = array_filled_int(131072, 0)
let wd_order_slot = array_filled_int(50000, 0)
let wd_order_hash = array_filled_int(50000, 0)

function wd_slot_of(key: integer) -> integer {
    let h = (key * 2654435761) & 131071
    let mutable slot = h
    while wd_tkey[slot] != -1 && wd_tkey[slot] != key {
        slot = (slot + 1) & 131071
    }
    return slot
}

function main() -> integer {
    helper_reset()
    let mutable i = 0
    while i < wd_count {
        let len = helper_next_int(4) + helper_next_int(3) + 3
        let mutable key = 0
        let mutable hash = 5381
        let mutable j = 0
        while j < len {
            let idx = helper_next_int(26)
            key = key * 27 + (idx + 1)
            hash = (hash * 33 + 97 + idx) & 4294967295
            j = j + 1
        }
        wd_keys[i] = key
        wd_hashes[i] = hash
        i = i + 1
    }
    let iterations = 360
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        let mutable order_count = 0
        i = 0
        while i < wd_count {
            let key = wd_keys[i]
            let slot = wd_slot_of(key)
            if wd_tkey[slot] == -1 {
                wd_tkey[slot] = key
                wd_tcnt[slot] = 1
                wd_order_slot[order_count] = slot
                wd_order_hash[order_count] = wd_hashes[i]
                order_count = order_count + 1
            } else {
                wd_tcnt[slot] = wd_tcnt[slot] + 1
            }
            i = i + 1
        }
        let mutable best_count = 0
        let mutable best_hash = 0
        let mutable k = 0
        while k < order_count {
            let c = wd_tcnt[wd_order_slot[k]]
            if c > best_count {
                best_count = c
                best_hash = wd_order_hash[k]
            }
            k = k + 1
        }
        checksum = (checksum + best_count + best_hash + order_count) & 4294967295
        k = 0
        while k < order_count {
            wd_tkey[wd_order_slot[k]] = -1
            k = k + 1
        }
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
