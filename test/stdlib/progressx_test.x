import progressx
import testing

function main() {
    let mutable node = progressx.node("build", 10)
    testing.equal(progressx.get_name(node), "build")
    testing.is_false(node.started)
    progressx.start(node)
    testing.is_true(node.started)
    progressx.complete_one(node)
    progressx.complete_one(node)
    testing.equal(node.completed, 2)
    progressx.set_completed_items(node, 5)
    testing.equal(node.completed, 5)
    progressx.set_estimated_total_items(node, 20)
    testing.equal(node.estimated_total, 20)
    progressx.increase_estimated_total_items(node, 5)
    testing.equal(node.estimated_total, 25)
    progressx.set_name(node, "link")
    testing.equal(node.name, "link")
    progressx.end(node)
    testing.is_true(node.ended)
    let formatted = progressx.start_fmt("render", 4)
    testing.equal(formatted.name, "render")
    testing.equal(formatted.estimated_total, 4)
    print("progressx ok")
}
