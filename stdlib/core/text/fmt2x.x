// X standard library: remaining fmt helpers (module fmt2x)
//
// Sign/NumBuffer/FromFn and write helpers built on fmtx Formatter.  NumBuffer
// stores formatted digits in a small string buffer; FromFn wraps a formatting
// callback; write/write_char/write_str/write_fmt delegate to fmtx functions.

module fmt2x

import errors
import fmtx
import format

choice Sign {
    minus,
    plus,
}

record NumBuffer {
    digits: string,
}

interface NumBufferTrait {
    function new_buffer(self) -> Self,
}

record FromFn {
    formatter: function(integer) -> string,
}

function fmt2x_sign_minus() -> Sign { return Sign.minus }
function fmt2x_sign_plus() -> Sign { return Sign.plus }

function fmt2x_numbuffer_new() -> NumBuffer {
    return NumBuffer(digits: "")
}

function fmt2x_numbuffer_new_buffer() -> NumBuffer {
    return fmt2x_numbuffer_new()
}

function fmt2x_numbuffer_as_str(buffer: NumBuffer) -> string {
    return buffer.digits
}

function fmt2x_from_fn(action: function(integer) -> string) -> FromFn {
    return FromFn(formatter: action)
}

function fmt2x_from_fn_call(wrapper: FromFn, state: integer) -> string {
    let action = wrapper.formatter
    return action(state)
}

function fmt2x_write(formatter: Formatter, text: string) {
    fmtx.write_str(formatter, text)
}

function fmt2x_write_str(formatter: Formatter, text: string) {
    fmtx.write_str(formatter, text)
}

function fmt2x_write_char(formatter: Formatter, ch: character) {
    fmtx.write_str(formatter, ch as string)
}

function fmt2x_write_fmt(formatter: Formatter, text: string) {
    fmtx.write_str(formatter, text)
}

function fmt2x_write_integer(formatter: Formatter, value: integer) {
    fmtx.write_str(formatter, fmtx.display_integer(value))
}

function fmt2x_write_float(formatter: Formatter, value: float) {
    fmtx.write_str(formatter, fmtx.display_float(value))
}

function fmt2x_write_empty(formatter: Formatter) {
    let ignored = fmtx.formatter_contents(formatter)
}
