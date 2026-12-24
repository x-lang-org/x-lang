import collections
import filesystem
import path
import testing
import time
function is_small(v: integer) -> boolean { return v < 3 }
function main() {
    let a = collections.set_from_list([1, 2, 3])
    let b = collections.set_from_list([2, 3, 4])
    let u = collections.set_union(a, b)
    testing.equal(collections.set_length(u), 4)
    let inter = collections.set_intersection(a, b)
    testing.equal(collections.set_length(inter), 2)
    testing.equal(collections.set_length(collections.set_difference(a, b)), 1)
    testing.equal(collections.set_length(collections.set_symmetric_difference(a, b)), 2)
    testing.is_true(collections.set_is_subset(inter, a))
    testing.is_true(collections.set_is_superset(a, inter))
    testing.is_false(collections.set_is_disjoint(a, b))
    let mutable c = collections.set_clone(a)
    collections.set_retain(c, is_small)
    testing.equal(collections.set_length(c), 2)
    collections.set_extend(c, b)
    testing.equal(collections.set_length(c), 4)
    testing.is_true(path.is_relative("foo/bar"))
    testing.is_false(path.is_relative("C:/x"))
    testing.is_true(path.has_root("C:/x"))
    testing.is_false(path.has_root("foo"))
    testing.is_true(filesystem.is_directory("."))
    testing.equal(time.NS_PER_S, 1000000000)
    testing.equal(time.MS_PER_MIN, 60000)
    let short = time.milliseconds(1500)
    testing.equal(time.duration_microseconds(short), 1500000)
    testing.equal(time.duration_total_minutes(time.seconds(90)), 1)
    testing.equal(time.duration_total_hours(time.minutes(90)), 1)
    let unit_second = time.seconds(1)
    testing.equal(time.duration_nanoseconds(time.duration_round(time.milliseconds(1600), unit_second)), 2000000000)
    testing.equal(time.duration_nanoseconds(time.duration_truncate(time.milliseconds(1900), unit_second)), 1000000000)
    when time.from_unix_seconds(10) is {
        Result.ok(value: early) => {
            when time.from_unix_seconds(12) is {
                Result.ok(value: late) => {
                    testing.is_true(time.datetime_before(early, late))
                    testing.is_true(time.datetime_after(late, early))
                    testing.is_false(time.datetime_equal(early, late))
                    testing.is_true(time.datetime_equal(early, early))
                    let difference = time.datetime_subtract(late, early)
                    when difference is {
                        Result.ok(value: d) => { testing.equal(time.duration_nanoseconds(d), 2000000000) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let millis = time.datetime_to_unix_milliseconds(late)
                    when millis is {
                        Result.ok(value: v) => { testing.equal(v, 12000) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let micros = time.datetime_to_unix_microseconds(late)
                    when micros is {
                        Result.ok(value: v) => { testing.equal(v, 12000000) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("set/path/time extras ok")
}
