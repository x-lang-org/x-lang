import cellx
import testing

function main() {
    let c = cellx.cell_new(1)
    testing.equal(cellx.cell_get(c), 1)
    cellx.cell_set(c, 5)
    testing.equal(cellx.cell_get(c), 5)
    testing.equal(cellx.cell_replace(c, 9), 5)
    testing.equal(cellx.cell_update(c, function(x: integer) -> integer { return x + 1 }), 10)
    let rc = cellx.refcell_new(100)
    let g = cellx.refcell_borrow(rc)
    testing.equal(cellx.ref_deref(g), 100)
    let g2 = cellx.ref_clone(g)
    testing.equal(rc.state[0], 2)
    cellx.ref_drop(g)
    cellx.ref_drop(g2)
    let m = cellx.refcell_borrow_mut(rc)
    cellx.refm_set(m, 200)
    testing.equal(rc.state[0], -1)
    cellx.refm_drop(m)
    testing.equal(cellx.refcell_get_mut(rc), 200)
    let once = cellx.oncecell_new()
    when cellx.oncecell_set(once, 4) is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => { testing.fail("oncecell set failed") }
    }
    testing.equal(cellx.oncecell_get_or_init(once, function() -> integer { return 99 }), 4)
    let lazy = cellx.lazycell_new(function() -> integer { return 33 })
    testing.equal(cellx.lazycell_force(lazy), 33)
    let uc = cellx.unsafecell_new(7)
    testing.equal(cellx.unsafecell_replace(uc, 8), 7)
    testing.equal(cellx.unsafecell_get(uc), 8)
    let pin = cellx.pin_new(11)
    cellx.pin_set(pin, 12)
    testing.equal(cellx.pin_get_ref(pin), 12)
}
