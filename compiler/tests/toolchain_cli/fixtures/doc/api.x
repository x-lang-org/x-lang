module demo

// Module-level constants and functions.

/// Adds two integers.
///
/// Returns the sum.
export function add(a: integer, b: integer) -> integer {
    return a + b
}

// Private helper.
function hidden(x: integer) -> integer {
    return x
}

/// A point in the plane.
export record Point {
    x: float
    y: float
}

/// Shape variants.
export choice Shape {
    Circle(radius: float)
    Empty
}

export interface Greeter {
    function greet(name: string) -> string
}

/// A user identifier.
export newtype UserId = integer

/// Alias for a list of names.
export alias Names = [string]

/// Version string.
export constant VERSION: string = "0.1"
