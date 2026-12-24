import ptrx
import testing

function main() {
    let mutable items: [integer] = [10, 20, 30]
    let p = ptrx.new(items, 0)
    testing.is_false(ptrx.is_null(p))
    testing.equal(ptrx.read(p), 10)
    let p2 = ptrx.add(p, 2)
    testing.equal(ptrx.read(p2), 30)
    ptrx.write(p, 11)
    testing.equal(items[0], 11)
    testing.equal(ptrx.read(p2), 30)
    testing.equal(ptrx.offset_from(p, p2), 2)
    let q = ptrx.offset_from(p, p2)
    let dst = ptrx.new(items, 1)
    ptrx.copy(dst, p, 2)
    testing.equal(items[1], 11)
    testing.equal(items[2], 20)
    testing.equal(ptrx.replace(p, 5), 11)
    testing.equal(items[0], 5)
    let n = ptrx.nonnull_new(items, 1)
    when n is {
        Option.some(value: nn) => {
            testing.equal(ptrx.nonnull_read(nn), 11)
            testing.equal(ptrx.nonnull_add(nn, 1).pos, 2)
            ptrx.nonnull_write(nn, 99)
            testing.equal(items[1], 99)
        }
        Option.none => { testing.fail("nonnull_new failed") }
    }
    let nullp = ptrx.null()
    testing.is_true(ptrx.is_null(nullp))
    let r = ptrx.as_ref(nullp)
    when r is {
        Option.some(value: _) => { testing.fail("null as_ref should be none") }
        Option.none => {}
    }
    testing.is_true(ptrx.eq(p, ptrx.as_ptr(p)))
    testing.is_false(ptrx.guaranteed_ne(p, p))
}
