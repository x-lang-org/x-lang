import slicex
import testing

function expect_none(result: Option<[[integer]]>, label: string) {
    when result is {
        Option.some(value: _) => { testing.fail(label) }
        Option.none => { }
    }
}

function main() {
    expect_none(slicex.get_disjoint_mut([10, 20, 30], [0, 0]), "duplicate index 0")
    expect_none(slicex.get_disjoint_mut([10, 20, 30], [2, 0, 2]), "duplicate non-adjacent index")
    expect_none(slicex.get_disjoint_mut([10, 20, 30], [3]), "out of range index")
    expect_none(slicex.get_disjoint_mut([10, 20, 30], [-1]), "negative index")
    when slicex.get_disjoint_mut([10, 20, 30], [2, 0]) is {
        Option.some(value: groups) => {
            testing.equal(groups.length(), 2)
            testing.equal(groups[0][0], 30)
            testing.equal(groups[1][0], 10)
        }
        Option.none => { testing.fail("unique indices rejected") }
    }
    when slicex.get_disjoint_mut([10, 20, 30], []) is {
        Option.some(value: groups) => { testing.equal(groups.length(), 0) }
        Option.none => { testing.fail("empty indices rejected") }
    }
    print("slicex disjoint regressions ok")
}
