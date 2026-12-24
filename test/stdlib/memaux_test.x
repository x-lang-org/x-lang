import memaux
import testing

function main() {
    when memaux.alignment_new(8) is {
        Option.some(value: a) => {
            testing.equal(memaux.alignment_as_usize(a), 8)
            testing.equal(memaux.alignment_log2(a), 3)
            testing.equal(memaux.alignment_mask(a), 7)
        }
        Option.none => { testing.fail("alignment_new(8) returned none") }
    }
    when memaux.alignment_new(6) is {
        Option.some(value: ignored) => { testing.fail("alignment_new(6) accepted non power of two") }
        Option.none => { }
    }
    let mut_slot = memaux.maybeuninit_uninit()
    memaux.maybeuninit_write(mut_slot, 42)
    testing.equal(memaux.maybeuninit_assume_init(mut_slot), 42)
    testing.equal(memaux.maybeuninit_assume_init_read(mut_slot), 42)
    let manual = memaux.manuallydrop_new(99)
    testing.equal(memaux.manuallydrop_into_inner(manual), 99)
    let dangling = memaux.maybedangling_new(7)
    testing.equal(memaux.maybedangling_as_ref(dangling), 7)
    let mutable left = [1, 2]
    let mutable right = [3, 4]
    memaux.swap(left, right)
    testing.equal(left[0], 3)
    testing.equal(right[0], 1)
    let mutable slots: [Option<integer>] = [Option.some(value: 5)]
    when memaux.take(slots) is {
        Option.some(value: v) => { testing.equal(v, 5) }
        Option.none => { testing.fail("take returned none") }
    }
    when slots[0] is {
        Option.some(value: ignored) => { testing.fail("slot still occupied after take") }
        Option.none => { }
    }
    let mutable values = [10, 20]
    testing.equal(memaux.replace(values, 11), 10)
    testing.equal(values[0], 11)
    testing.equal(memaux.needs_drop(), false)
    memaux.forget(1)
    memaux.drop(1)
}
