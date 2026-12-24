import goquick
import gorand2
import goreflect
import goregexp
import goscanner
import goslogtest
import gotypes
import gotmpl
import goversion
import math
import slog
import testing

function main() {
    // goregexp: positive-n Split preserves delimiters in the unsplit tail.
    let comma = goregexp.compile(",")
    let two = goregexp.split_string(comma, "a,b,c", 2)
    testing.equal(two.length(), 2)
    testing.equal(two[0], "a")
    testing.equal(two[1], "b,c")
    let three = goregexp.split_string(comma, "a,b,c", 3)
    testing.equal(three.length(), 3)
    testing.equal(three[0], "a")
    testing.equal(three[1], "b")
    testing.equal(three[2], "c")
    let one = goregexp.split_string(comma, "a,b,c", 1)
    testing.equal(one.length(), 1)
    testing.equal(one[0], "a,b,c")
    testing.equal(goregexp.split_string(comma, "a,b,c", 0).length(), 0)
    let multi = goregexp.compile(", ")
    let multi2 = goregexp.split_string(multi, "a, b, c", 2)
    testing.equal(multi2.length(), 2)
    testing.equal(multi2[0], "a")
    testing.equal(multi2[1], "b, c")

    // goversion: release sorts after alpha/beta/rc pre-releases.
    testing.equal(goversion.compare("go1.22", "go1.22rc2"), 1)
    testing.equal(goversion.compare("go1.22rc2", "go1.22"), -1)
    testing.equal(goversion.compare("go1.22alpha1", "go1.22beta1"), -1)
    testing.equal(goversion.compare("go1.22beta1", "go1.22rc1"), -1)
    testing.equal(goversion.compare("go1.22rc1", "go1.22"), -1)

    // gotypes: array type strings include the actual length.
    let int_t = gotypes.basic(GOTYPES_INT)
    testing.equal(gotypes.type_string(gotypes.new_array(5, int_t)), "[5]int")
    testing.equal(gotypes.type_string(gotypes.new_array(0, int_t)), "[0]int")

    // gotypes: alignment uses type alignment and clamps to max_align.
    let sz8 = gotypes.sizes_for("amd64")
    let sz4 = gotypes.sizes_for("386")
    testing.equal(gotypes.sizes_alignof(sz8, gotypes.new_array(2, gotypes.basic(GOTYPES_INT32))), 4)
    testing.equal(gotypes.sizes_alignof(sz8, gotypes.new_array(4, gotypes.basic(GOTYPES_INT16))), 2)
    testing.equal(gotypes.sizes_alignof(sz8, gotypes.new_array(8, gotypes.basic(GOTYPES_BOOL))), 1)
    testing.equal(gotypes.sizes_alignof(sz8, gotypes.basic(GOTYPES_COMPLEX128)), 8)
    testing.equal(gotypes.sizes_alignof(sz4, gotypes.basic(GOTYPES_INT64)), 4)
    testing.equal(gotypes.sizes_alignof(sz4, gotypes.new_array(4, gotypes.basic(GOTYPES_INT32))), 4)

    // goreflect: float32 overflow covers all magnitudes beyond MaxFloat32.
    testing.is_false(goreflect.overflow_float32(0.0))
    testing.is_false(goreflect.overflow_float32(3.0e38))
    testing.is_true(goreflect.overflow_float32(3.5e38))
    testing.is_true(goreflect.overflow_float32(-3.5e38))
    testing.is_true(goreflect.overflow_float32(math.INFINITY))
    testing.is_true(goreflect.overflow_float32(math.NEG_INFINITY))
    testing.is_false(goreflect.overflow_float32(math.NAN))

    // goquick: values of different runtime types are never equal by rendering.
    testing.is_false(goquick.equal(5, "5"))
    testing.is_false(goquick.equal("5", 5))
    testing.is_false(goquick.equal(0, false))
    testing.is_true(goquick.equal(5, 5))
    testing.is_true(goquick.equal("5", "5"))
    testing.is_true(goquick.equal(true, true))

    // goslogtest: unknown handler kinds are rejected even with no output lines.
    let no_records: [SlogRecord] = []
    let bad_empty = goslogtest.validate_output("bogus", "", no_records, false)
    when bad_empty is {
        Result.ok(value: ok) => { testing.fail("unknown handler accepted for empty output") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    let good_empty = goslogtest.validate_output("text", "", no_records, false)
    when good_empty is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("known handler rejected for empty output") }
    }

    // gotmpl: unquoted arguments longer than one character stay unchanged.
    testing.equal(gotmpl.unquote("abc"), "abc")
    testing.equal(gotmpl.unquote("a"), "a")
    testing.equal(gotmpl.unquote("\"hi\""), "hi")
    testing.equal(gotmpl.unquote("`raw`"), "raw")
    testing.equal(gotmpl.unquote("\"a\\nb\""), "a\nb")

    // goscanner: '<-' scans as ARROW with the following token intact.
    let mutable sc = goscanner.new("a <- b")
    testing.equal(goscanner.scan(sc), 4)
    testing.equal(goscanner.scan(sc), 36)
    testing.equal(goscanner.scan(sc), 4)
    testing.equal(goscanner.scan(sc), 1)
    testing.equal(goscanner.error_count(sc), 0)

    // gorand2: package-level norm_float64 caches the second normal sample.
    let first = gorand2.norm_float64()
    let second = gorand2.norm_float64()
    let r = gorand2.new_pcg_rand(gorand2.new_pcg(1, 2))
    let want1 = gorand2.rand_norm_float64(r)
    let want2 = gorand2.rand_norm_float64(r)
    testing.close_enough(first, want1, 1e-12)
    testing.close_enough(second, want2, 1e-12)

    print("compat go fixes ok")
}
