module demo
import errors
import "errors" as err
import "floattext" as ft

// exported generic function with a where clause and defaults
export function maximum<T>(a: T, b: T) -> T where T: Ordered {
    if a >= b then {
        return a
    } else {
        return b
    }
}

export record Box<T> {
    value: T,
    function get(self) -> T {
        return self.value
    },
    function set(mutable self, next: T) {
        self.value = next
    },
}

choice Outcome<T, E> {
    ok(value: T),
    error(problem: E),
}
interface Printable {
    function print(self) -> unit,
}
interface Marker {}
newtype Age = integer
export newtype Name = string
alias Number = integer | float
export alias Text = string
constant ANSWER: integer = 42
export constant PI = 3.14159
function main() {
    print(maximum(1, 2))
}
