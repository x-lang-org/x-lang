import atomic_ext
import errors
import testing

function main() {
    let mutable reference = atomic_ext.pointer_with(5)
    when atomic_ext.load(reference) is {
        Option.some(value: value) => { testing.equal(value, 5) }
        Option.none => { testing.fail("expected initial pointer value") }
    }
    testing.is_true(atomic_ext.compare_and_swap(reference, Option.some(value: 5), Option.some(value: 7)))
    testing.is_false(atomic_ext.compare_and_swap(reference, Option.some(value: 5), Option.some(value: 9)))
    when atomic_ext.swap(reference, Option.none) is {
        Option.some(value: previous) => { testing.equal(previous, 7) }
        Option.none => { testing.fail("expected previous value") }
    }
    testing.is_true(errors.option_is_none(atomic_ext.load(reference)))
    atomic_ext.store(reference, Option.some(value: 11))
    testing.is_true(atomic_ext.compare_and_swap(reference, Option.some(value: 11), Option.none))

    let mutable cell = atomic_ext.value_with("hello")
    when atomic_ext.value_load(cell) is {
        Option.some(value: value) => { testing.equal(value, "hello") }
        Option.none => { testing.fail("expected value") }
    }
    testing.is_true(atomic_ext.value_compare_and_swap(cell, Option.some(value: "hello"), Option.some(value: "world")))
    when atomic_ext.value_swap(cell, Option.none) is {
        Option.some(value: previous) => { testing.equal(previous, "world") }
        Option.none => { testing.fail("expected previous value") }
    }
    atomic_ext.value_store(cell, Option.some(value: "again"))
    when atomic_ext.value_load(cell) is {
        Option.some(value: value) => { testing.equal(value, "again") }
        Option.none => { testing.fail("expected stored value") }
    }
    print("atomic_ext ok")
}
