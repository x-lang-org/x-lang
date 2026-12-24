import context
import errors
import testing
import time

function main() {
    let background = context.background()
    testing.is_false(context.done(background))
    testing.is_true(errors.option_is_none(context.err(background)))
    testing.is_true(errors.option_is_none(context.value(background, "missing")))

    let parent = context.with_value(background, "user", context.text_value("ada"))
    let child = context.with_value(parent, "request", context.integer_value(7))
    when context.value(child, "user") is {
        Option.some(value: found) => { testing.equal(found.text, "ada") }
        Option.none => { testing.fail("missing inherited value") }
    }
    when context.value(child, "request") is {
        Option.some(value: found) => { testing.equal(found.integer_value, 7) }
        Option.none => { testing.fail("missing own value") }
    }

    let mutable fired = 0
    let callback = function () -> unit { fired += 1 }
    let cancellable = context.with_cancel(parent)
    context.after_func(cancellable, callback)
    testing.is_false(context.done(cancellable))
    context.cancel(cancellable)
    testing.is_true(context.done(cancellable))
    testing.equal(fired, 1)
    when context.err(cancellable) is {
        Option.some(value: problem) => { testing.equal(problem.message, "context canceled") }
        Option.none => { testing.fail("expected canceled error") }
    }

    // Cancellation of a parent is observed by descendants.
    let leaf = context.with_cancel(child)
    testing.is_false(context.done(leaf))
    context.cancel_cause(child, errors.new(kind: ErrorKind.other, message: "boom"))
    testing.is_true(context.done(leaf))
    when context.cause(leaf) is {
        Option.some(value: problem) => { testing.equal(problem.message, "boom") }
        Option.none => { testing.fail("expected inherited cause") }
    }

    // Deadlines expire using the monotonic clock.
    let timed = context.with_timeout(parent, time.milliseconds(5))
    testing.is_true(errors.is_some(context.deadline(timed)))
    testing.is_false(context.done(timed))
    time.sleep(time.milliseconds(10))
    testing.is_true(context.done(timed))
    when context.err(timed) is {
        Option.some(value: problem) => { testing.equal(problem.message, "context deadline exceeded") }
        Option.none => { testing.fail("expected deadline error") }
    }

    // WithoutCancel keeps values but ignores parent cancellation/deadline.
    let detached = context.without_cancel(timed)
    testing.is_false(context.done(detached))
    testing.is_true(errors.option_is_none(context.deadline(detached)))
    when context.value(detached, "user") is {
        Option.some(value: found) => { testing.equal(found.text, "ada") }
        Option.none => { testing.fail("detached context lost value") }
    }
    print("context ok")
}
