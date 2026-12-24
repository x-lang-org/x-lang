import errors
import errorx
import logging
import logx
import testing

function main() {
    testing.equal(logx.LDATE, 1)
    testing.equal(logx.LTIME, 2)
    testing.equal(logx.LSTDFLAGS, 3)
    testing.equal(logx.LUTC, 32)
    let logger = logging.new_logger(2, LogLevel.error, "", false)
    let mutable caught = false
    try {
        logx.panic(logger, "boom")
    } catch value: string {
        caught = value == "boom"
    }
    testing.is_true(caught)
    let missing = errors.new(kind: ErrorKind.not_found, message: "missing")
    testing.is_true(errors.option_is_none(errorx.unwrap(missing)))
    print("logx ok")
}
