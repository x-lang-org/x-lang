// X standard library compatibility layer: Go iter (module goiter)
//
// Go's iter.Seq / iter.Seq2 are yield-callback function types.  X represents
// them as concrete sequence records (GoIterSeq over values, GoIterSeq2 over
// key/value pairs) that support Collect/AppendSeq/Sorted in slices as well as
// Pull/Pull2, which return (next, stop) closure pairs matching Go's iterator
// pull semantics (next returns none once exhausted or stopped).
//
// No changes to the X runtime are required: the pull closures hold a mutable
// cursor captured by the closure.

module goiter

import errors

record GoIterSeq<T> {
    items: [T],
}

record GoIterSeq2<K, V> {
    pairs: [(K, V)],
}

function goiter_seq<T>(items: [T]) -> GoIterSeq<T> {
    return GoIterSeq(items: items)
}

function goiter_seq2<K, V>(pairs: [(K, V)]) -> GoIterSeq2<K, V> {
    return GoIterSeq2(pairs: pairs)
}

function goiter_items<T>(seq: GoIterSeq<T>) -> [T] {
    return seq.items
}

function goiter_pairs<K, V>(seq: GoIterSeq2<K, V>) -> [(K, V)] {
    return seq.pairs
}

function goiter_empty<T>() -> GoIterSeq<T> {
    return GoIterSeq(items: [])
}

function goiter_empty2<K, V>() -> GoIterSeq2<K, V> {
    return GoIterSeq2(pairs: [])
}

// Pull converts a sequence into next/stop closures.  Each call to next
// produces Option.some(value) for the next element and Option.none after the
// sequence is exhausted or stop has been called.
function goiter_pull<T>(seq: GoIterSeq<T>) -> (function() -> Option<T>, function() -> unit) {
    let items = seq.items
    let mutable index = 0
    let mutable stopped = false
    let next = function () -> Option<T> {
        if stopped or index >= items.length() then {
            return Option.none
        }
        let value = items[index]
        index += 1
        return Option.some(value: value)
    }
    let stop = function () -> unit {
        stopped = true
    }
    return (next, stop)
}

function goiter_pull2<K, V>(seq: GoIterSeq2<K, V>) -> (function() -> Option<(K, V)>, function() -> unit) {
    let pairs = seq.pairs
    let mutable index = 0
    let mutable stopped = false
    let next = function () -> Option<(K, V)> {
        if stopped or index >= pairs.length() then {
            return Option.none
        }
        let pair = pairs[index]
        index += 1
        return Option.some(value: pair)
    }
    let stop = function () -> unit {
        stopped = true
    }
    return (next, stop)
}
