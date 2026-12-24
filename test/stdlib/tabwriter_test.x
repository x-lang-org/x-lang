import tabwriter
import testing
function main() {
    print(tabwriter.ALIGN_RIGHT)
    let mutable r = tabwriter.new_writer(0, 8, 1, 32, tabwriter.ALIGN_RIGHT)
    tabwriter.write(r, "a\tx\nbbbb\ty\n")
    testing.equal(tabwriter.flush(r), "    ax\n bbbby\n")
    // debug bars: no align
    let mutable d = tabwriter.new_writer(0, 8, 1, 32, tabwriter.DEBUG)
    tabwriter.write(d, "a\tbb\nccc\tdd\n")
    testing.equal(tabwriter.flush(d), "a   |bb\nccc |dd\n")
    // regression: closing escape marker is emitted once (or stripped), never duplicated
    let esc = (tabwriter.ESCAPE as character) as string
    let w_esc = tabwriter.new_writer(0, 8, 1, 32, 0)
    tabwriter.write(w_esc, "a" + esc + "bc" + esc + "d")
    testing.equal(tabwriter.flush(w_esc), "a" + esc + "bc" + esc + "d")
    let w_strip = tabwriter.new_writer(0, 8, 1, 32, tabwriter.STRIP_ESCAPE)
    tabwriter.write(w_strip, "a" + esc + "bc" + esc + "d")
    testing.equal(tabwriter.flush(w_strip), "abcd")
    // regression: formfeed terminates the current column block
    let w_ff = tabwriter.new_writer(0, 8, 1, 32, 0)
    tabwriter.write(w_ff, "a\tbb\nccc\tdd\fxxxx\ty\n")
    testing.equal(tabwriter.flush(w_ff), "a   bb\nccc dd\nxxxx y\n")
    print("tabwriter ok")
}
