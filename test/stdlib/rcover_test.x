import errors
import io
import rcover
import testing

function main() {
    rcover.clear_counters()
    testing.is_true(errors.is_error(rcover.write_counters(io.stdout())))
    testing.is_true(errors.is_error(rcover.write_counters_dir("coverage")))
    testing.is_true(errors.is_error(rcover.write_meta(io.stdout())))
    let meta = rcover.write_meta_dir("coverage")
    when meta is {
        Result.ok(value: _) => { testing.fail("expected unsupported") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    print("rcover ok")
}
