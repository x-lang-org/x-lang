import ctime
import errors
import strings
import testing
import time

function main() {
    testing.equal(ctime.CLOCKS_PER_SEC, 1000000)
    let dt = time.from_unix_seconds(0, 0, 0)
    when dt is {
        Result.ok(value: epoch) => {
            when ctime.strftime("%Y-%m-%d %H:%M:%S", epoch) is {
                Result.ok(value: text) => { testing.equal(text, "1970-01-01 00:00:00") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.equal(ctime.asctime(epoch), "Thu Jan  1 00:00:00 1970\n")
            when ctime.strftime("%a %A %b %B", epoch) is {
                Result.ok(value: text) => { testing.equal(text, "Thu Thursday Jan January") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when ctime.mktime(epoch) is {
                Result.ok(value: secs) => { testing.equal(secs, 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.localtime(0) is {
        Result.ok(value: local) => {
            testing.is_true(ctime.asctime(local).length() > 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.ctime(0) is {
        Result.ok(value: text) => {
            testing.is_true(text.length() > 0)
            testing.is_true(strings.ends_with(text, "\n"))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.close_enough(ctime.difftime(10, 4), 6.0, 0.0001)
    when ctime.timespec_getres(ctime.TIME_UTC) is {
        Result.ok(value: pair) => {
            let (secs, nanos) = pair
            testing.equal(secs, 0)
            testing.is_true(nanos > 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.timespec_get(ctime.TIME_UTC) is {
        Result.ok(value: pair) => {
            let (secs, nanos) = pair
            testing.is_true(secs > 1500000000)
            testing.is_true(nanos >= 0 and nanos < 1000000000)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.strftime("%Q", time.now_utc()) is {
        Result.ok(value: text) => { testing.fail("expected error") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    print("ctime ok")
}
