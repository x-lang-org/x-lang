import testing
import bytes
import zmem2

function main() {
    let it = zmem2.split_iterator("a,b,c", ",")
    let (p1, it2) = zmem2.split_iterator_next(it)
    when p1 is {
        Option.some(value: s) => { testing.equal(s, "a") }
        Option.none => { testing.fail("split failed") }
    }
    let mm = zmem2.min_max([3, 1, 7, 2])
    testing.equal(mm.min, 1)
    testing.equal(mm.max, 7)
    let b = bytes.from_string("abc")
    testing.equal(zmem2.span(b).length(), 3)
    let eit = zmem2.split_iterator("ab", "")
    let (e1, eit2) = zmem2.split_iterator_next(eit)
    when e1 is {
        Option.some(value: es1) => { testing.equal(es1, "a") }
        Option.none => { testing.fail("empty delimiter split 1 failed") }
    }
    testing.equal(eit2.position, 1)
    testing.equal(eit2.index, 1)
    let (e2, eit3) = zmem2.split_iterator_next(eit2)
    when e2 is {
        Option.some(value: es2) => { testing.equal(es2, "b") }
        Option.none => { testing.fail("empty delimiter split 2 failed") }
    }
    testing.equal(eit3.position, 2)
    testing.equal(eit3.index, 2)
    let (e3, eit4) = zmem2.split_iterator_next(eit3)
    when e3 is {
        Option.some(value: es3) => { testing.equal(es3, "") }
        Option.none => { testing.fail("empty delimiter split trailing failed") }
    }
    testing.equal(eit4.position, 3)
    testing.equal(eit4.index, 3)
    let (e4, eit5) = zmem2.split_iterator_next(eit4)
    testing.is_none(e4)
    testing.equal(eit5.position, 3)
    testing.equal(eit5.index, 3)
    print("zmem2 ok")
}
