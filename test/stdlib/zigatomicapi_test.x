import testing
import zigatomicapi
import sync
function main() {
    let atom = sync.atomic_integer(10)
    let subbed = zigatomicapi.fetch_sub(atom, 3)
    when subbed is {
        Result.ok(value: old) => { testing.equal(old, 10) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let loaded = sync.atomic_integer_load(atom)
    when loaded is {
        Result.ok(value: v) => { testing.equal(v, 7) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let maxed = zigatomicapi.fetch_max(atom, 9)
    when maxed is {
        Result.ok(value: old) => { testing.equal(old, 7) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let mined = zigatomicapi.fetch_min(atom, 4)
    when mined is {
        Result.ok(value: old) => { testing.equal(old, 9) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    print("zigatomicapi probe ok")
}
