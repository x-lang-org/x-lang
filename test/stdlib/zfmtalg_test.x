import testing
import zfmtalg

function main() {
    let p0 = zfmtalg.parser_new("[name]xyz")
    let (spec, p1, err) = zfmtalg.parser_specifier(p0)
    testing.equal(spec.kind, "named")
    testing.equal(spec.name, "name")
    testing.equal(err, "")
    let p2 = zfmtalg.parser_new("123abc")
    let (num, p3) = zfmtalg.parser_number(p2)
    when num is {
        Option.some(value: n) => { testing.equal(n, 123) }
        Option.none => { testing.fail("expected number") }
    }
    let (piece, p4) = zfmtalg.parser_until(p3, 98)
    testing.equal(piece, "a")
    let (more, p5) = zfmtalg.parser_maybe(p4, 99)
    testing.is_true(more)
    let state0 = zfmtalg.arg_state_new(2)
    testing.is_true(zfmtalg.arg_state_has_unused_args(state0))
    let (i1, state1) = zfmtalg.arg_state_next_arg(state0, Option.none)
    when i1 is {
        Option.some(value: idx) => { testing.equal(idx, 0) }
        Option.none => { testing.fail("expected arg 0") }
    }
    testing.is_true(zfmtalg.arg_state_has_unused_args(state1))
    let (i2, state2) = zfmtalg.arg_state_next_arg(state1, Option.some(value: 1))
    when i2 is {
        Option.some(value: idx2) => { testing.equal(idx2, 1) }
        Option.none => { testing.fail("expected arg 1") }
    }
    testing.is_false(zfmtalg.arg_state_has_unused_args(state2))
    let big0 = zfmtalg.arg_state_new(65)
    let (idx63, big1) = zfmtalg.arg_state_next_arg(big0, Option.some(value: 63))
    when idx63 is {
        Option.some(value: bi) => { testing.equal(bi, 63) }
        Option.none => { testing.fail("expected arg 63") }
    }
    testing.equal(zfmtalg.popcount(big1.used_args), 1)
    let (idx64, big2) = zfmtalg.arg_state_next_arg(big1, Option.some(value: 64))
    when idx64 is {
        Option.some(value: bi) => { testing.equal(bi, 64) }
        Option.none => { testing.fail("expected arg 64") }
    }
    testing.equal(big2.used_args, big1.used_args)
    print("zfmtalg ok")
}
