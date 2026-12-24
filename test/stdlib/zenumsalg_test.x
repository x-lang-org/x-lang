import testing
import zenumsalg

function main() {
    let arr = zenumsalg.enum_array_init([10, 20, 30])
    let got = zenumsalg.enum_array_get_ptr(arr, 1)
    when got is {
        Option.some(value: v) => { testing.equal(v, 20) }
        Option.none => { testing.fail("missing enum array value") }
    }
    let it = zenumsalg.enum_array_iterator(arr)
    let (first, it2) = zenumsalg.enum_iterator_next(it)
    when first is {
        Option.some(value: v) => { testing.equal(v, 10) }
        Option.none => { testing.fail("empty iterator") }
    }
    let map = zenumsalg.enum_map_init_full_with([1, 2, 3], [ZigEnumField(key: 2, value: 99)], 0)
    let got2 = zenumsalg.enum_map_get(map, 2)
    when got2 is {
        Option.some(value: v) => { testing.equal(v, 99) }
        Option.none => { testing.fail("missing map value") }
    }
    let ms = zenumsalg.bounded_multiset_init_with_count([1, 2], 5)
    testing.equal(zenumsalg.bounded_multiset_get(ms, 2), 5)
    let neg_it = ZigEnumIterator(items: [10, 20], index: -1)
    let (negv, neg2) = zenumsalg.enum_iterator_next(neg_it)
    testing.is_none(negv)
    testing.equal(neg2.index, -1)
    print("zenumsalg ok")
}
