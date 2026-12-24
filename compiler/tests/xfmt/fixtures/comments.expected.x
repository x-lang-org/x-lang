// header comment
/// doc line

// group after blank lines
record Entry {
    name: string, // name field
    // note before count
    count: integer, // implicit trailing note for count

    function total(self) -> integer {
        return self.count
    }, // method note
}
function comments_demo(a: integer, b: integer) -> integer {
    // standalone statement comment
    let xs = [
        1, /* inline item */ 2, // trailing item
        3
    ]
    let m = {
        "a": 1, // first entry
        "b": 2,
    }
    let mutable sum = a + /* inline operator */ b // statement trailing
    /* pre-if block comment */
    if sum > 0 then {
        // body comment
        sum += 1
    } else { /* inline else */
        sum -= 1
    }
    /* multi-line block
       with aligned continuation
         and extra indentation */
    let f = function (x: integer) -> integer { /* inside */
        return x + 1
    }
    print(f(sum))
    return sum
}
// eof comment

function main() {
    print(comments_demo(1, 2))
}
