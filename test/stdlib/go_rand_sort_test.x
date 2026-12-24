import gosort
import goslices
import goiter
import gounique
import goweak
import gostructs
import testing

function main() {
    let mutable ints = [3, 1, 4, 1, 5, 9, 2]
    gosort.ints(ints)
    testing.is_true(gosort.ints_are_sorted(ints))
    testing.is_true(goslices.equal(ints, [1, 1, 2, 3, 4, 5, 9]))
    testing.equal(gosort.search_ints(ints, 4), 4)
    testing.equal(gosort.search_ints(ints, 6), 6)
    let mutable si = gosort.int_slice_new([5, 2, 8])
    gosort.int_slice_sort(si)
    testing.is_true(goslices.equal(si.items, [2, 5, 8]))
    testing.equal(gosort.int_slice_search(si, 5), 1)
    let mutable strings = ["pear", "apple", "fig"]
    gosort.strings(strings)
    testing.is_true(gosort.strings_are_sorted(strings))
    testing.is_true(goslices.equal(strings, ["apple", "fig", "pear"]))
    let mutable floats = [2.5, 0.5, 1.5]
    gosort.float64s(floats)
    testing.is_true(gosort.float64s_are_sorted(floats))
    gosort.slice(ints, function (i: integer, j: integer) -> boolean { return ints[i] > ints[j] })
    testing.is_true(goslices.equal(ints, [9, 5, 4, 3, 2, 1, 1]))
    gosort.slice_stable(ints, function (i: integer, j: integer) -> boolean { return ints[i] < ints[j] })
    testing.is_true(gosort.slice_is_sorted(ints, function (i: integer, j: integer) -> boolean { return ints[i] < ints[j] }))
    let mutable pairs = [[2, 1], [1, 2], [2, 0]]
    gosort.stable(gosort.interface_from_int_slice(gosort.int_slice_new([3, 1, 2])))
    let gs = gosort.int_slice_new([4, 2, 6])
    let iface = gosort.interface_from_int_slice(gs)
    let mutable rev = gosort.reverse(iface)
    gosort.sort(rev)
    testing.is_true(goslices.equal(gs.items, [6, 4, 2]))

    let mutable xs = [1, 2, 2, 3, 2, 4]
    let compacted = goslices.compact(xs)
    testing.is_true(goslices.equal(compacted, [1, 2, 3, 2, 4]))
    let mutable cloned = goslices.clone([1, 2])
    cloned.push(3)
    testing.is_true(goslices.equal(cloned, [1, 2, 3]))
    testing.equal(goslices.compare([1, 2], [1, 3]), -1)
    testing.equal(goslices.compare([1, 2], [1, 2]), 0)
    testing.is_true(goslices.equal(goslices.concat([[1], [2, 3], []]), [1, 2, 3]))
    testing.is_true(goslices.contains([1, 2, 3], 2))
    testing.is_true(not goslices.contains([1, 2, 3], 9))
    testing.equal(goslices.index([5, 6, 7], 6), 1)
    testing.equal(goslices.index([5, 6, 7], 8), -1)
    testing.is_true(goslices.equal([1, 2], [1, 2]))
    let mutable ins = [1, 4]
    let inserted = goslices.insert(ins, 1, [2, 3])
    testing.is_true(goslices.equal(inserted, [1, 2, 3, 4]))
    let mutable mutabledel = [1, 2, 3, 4]
    let deleted = goslices.delete(mutabledel, 1, 3)
    testing.is_true(goslices.equal(deleted, [1, 4]))
    testing.equal(goslices.max([3, 9, 2]), 9)
    testing.equal(goslices.min([3, 9, 2]), 2)
    testing.is_true(goslices.equal(goslices.repeat([1, 2], 3), [1, 2, 1, 2, 1, 2]))
    let mutable mutablerep = [1, 2, 3, 4]
    testing.is_true(goslices.equal(goslices.replace(mutablerep, 1, 3, [7, 8, 9]), [1, 7, 8, 9, 4]))
    let mutable mutablerev = [1, 2, 3]
    goslices.reverse(mutablerev)
    testing.is_true(goslices.equal(mutablerev, [3, 2, 1]))
    let mutable unsorted = [3, 1, 2]
    goslices.sort(unsorted)
    testing.is_true(goslices.equal(unsorted, [1, 2, 3]))
    testing.is_true(goslices.is_sorted(unsorted))
    let sortedseq = goslices.sorted(goiter.seq([4, 1, 3, 2]))
    testing.is_true(goslices.equal(sortedseq, [1, 2, 3, 4]))
    let mutable mutablesortf = [1, 2, 3]
    goslices.sort_func(mutablesortf, function (a: integer, b: integer) -> integer { return goslices.compare([b], [a]) })
    testing.is_true(goslices.equal(mutablesortf, [3, 2, 1]))
    testing.is_true(goslices.equal(goslices.grow([1], 2), [1]))
    let (at, found) = goslices.binary_search([1, 3, 5, 7], 5)
    testing.is_true(found)
    testing.equal(at, 2)
    let (at2, found2) = goslices.binary_search([1, 3, 5, 7], 4)
    testing.is_true(not found2)
    testing.equal(at2, 2)
    let (at3, found3) = goslices.binary_search_func([1, 3, 5], 4, function (a: integer, b: integer) -> integer { return goslices.compare([a], [b]) })
    testing.is_true(not found3)
    testing.equal(at3, 2)
    let mutable mutabledf = [1, 2, 3, 4, 5]
    testing.is_true(goslices.equal(goslices.delete_func(mutabledf, function (x: integer) -> boolean { return x % 2 == 0 }), [1, 3, 5]))
    testing.is_true(goslices.contains_func([1, 2, 3], function (x: integer) -> boolean { return x > 2 }))
    testing.equal(goslices.index_func([1, 2, 3], function (x: integer) -> boolean { return x == 3 }), 2)
    testing.equal(goslices.max_func([1, 7, 3], function (a: integer, b: integer) -> integer { return goslices.compare([a], [b]) }), 7)
    testing.equal(goslices.min_func([1, 7, 3], function (a: integer, b: integer) -> integer { return goslices.compare([a], [b]) }), 1)
    let mutablesf = [1, 2, 3]
    let sorted_vals = goslices.append_seq([], goslices.values([8, 9]))
    testing.is_true(goslices.equal(sorted_vals, [8, 9]))
    let mutableseq = goslices.values([1, 2, 3])
    testing.is_true(goslices.equal(goslices.collect(mutableseq), [1, 2, 3]))
    let chunked = goslices.collect(goslices.chunk([1, 2, 3, 4, 5], 2))
    testing.equal(chunked.length(), 3)
    testing.is_true(goslices.equal(chunked[0], [1, 2]))
    testing.is_true(goslices.equal(chunked[1], [3, 4]))
    testing.is_true(goslices.equal(chunked[2], [5]))
    let all_items = goslices.all([10, 20])
    let (p1, p2) = all_items.pairs[0]
    testing.equal(p1, 0)
    testing.equal(p2, 10)
    let back = goslices.backward([1, 2, 3])
    let (b1, b2) = back.pairs[0]
    testing.equal(b1, 2)
    testing.equal(b2, 3)

    let seq = goiter.seq([1, 2, 3])
    testing.is_true(goslices.equal(goiter.items(seq), [1, 2, 3]))
    testing.is_true(goslices.equal(goiter.items(goiter.empty()), []))
    let seq2 = goiter.seq2([(0, "a"), (1, "b")])
    let seq2_pairs = goiter.pairs(seq2)
    testing.equal(seq2_pairs.length(), 2)
    let (pk0, pv0) = seq2_pairs[0]
    let (pk1, pv1) = seq2_pairs[1]
    testing.equal(pk0, 0)
    testing.equal(pv0, "a")
    testing.equal(pk1, 1)
    testing.equal(pv1, "b")
    testing.equal(goiter.pairs(goiter.empty2()).length(), 0)
    let (next, stop) = goiter.pull(seq)
    let mutable mutablesum = 0
    loop {
        when next() is {
            Option.some(value: v) => { mutablesum += v }
            Option.none => { break }
        }
    }
    testing.equal(mutablesum, 6)
    stop()
    when next() is {
        Option.some(value: v) => { testing.fail("pulled after stop") }
        Option.none => {}
    }
    let (next2, stop2) = goiter.pull2(seq2)
    when next2() is {
        Option.some(value: pair) => {
            let (k, v) = pair
            testing.equal(k, 0)
            testing.equal(v, "a")
        }
        Option.none => { testing.fail("pull2 none") }
    }
    stop2()

    let h1 = gounique.make("hello")
    let h2 = gounique.make("hello")
    let h3 = gounique.make("world")
    testing.is_true(h1 == h2)
    testing.is_true(h1 != h3)
    testing.equal(gounique.handle_value(h1), "hello")
    let i1 = gounique.make(42)
    let i2 = gounique.make(42)
    testing.is_true(i1 == i2)
    testing.equal(gounique.handle_value(i2), 42)
    let wp = goweak.make("alive")
    when goweak.pointer_value(wp) is {
        Option.some(value: v) => { testing.equal(v, "alive") }
        Option.none => { testing.fail("weak value none") }
    }
    let mutable wp2 = goweak.make("gone")
    goweak.pointer_clear(wp2)
    when goweak.pointer_value(wp2) is {
        Option.some(value: v) => { testing.fail("weak cleared still live") }
        Option.none => {}
    }
    let hl = gostructs.host_layout()
    testing.equal(hl.reserved, 0)
    let compare_ints = function (a: integer, b: integer) -> integer { return a - b }
    testing.is_true(goslices.equal(goslices.clip([1, 2, 3]), [1, 2, 3]))
    let mutable cf = [1, 1, 2, 2, 3]
    testing.is_true(goslices.equal(goslices.compact_func(cf, function (a: integer, b: integer) -> boolean { return a == b }), [1, 2, 3]))
    testing.equal(goslices.compare_func([1, 2], [1, 2], compare_ints), 0)
    testing.equal(goslices.compare_func([1, 3], [1, 2], compare_ints), 1)
    testing.is_true(goslices.equal_func([1, 2], [1, 2], function (a: integer, b: integer) -> boolean { return a == b }))
    testing.is_true(goslices.is_sorted_func([1, 2, 2, 3], compare_ints))
    testing.is_false(goslices.is_sorted_func([1, 3, 2], compare_ints))
    let mutable sf = [3, 1, 2]
    goslices.sort_stable_func(sf, compare_ints)
    testing.is_true(goslices.equal(sf, [1, 2, 3]))
    testing.is_true(goslices.equal(goslices.sorted_func(goiter.seq([3, 1, 2]), compare_ints), [1, 2, 3]))
    testing.is_true(goslices.equal(goslices.sorted_stable_func(goiter.seq([3, 1, 2]), compare_ints), [1, 2, 3]))
    print("go_rand_sort_test ok\n")
}
