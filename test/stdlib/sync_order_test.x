import testing
import sync

function main() {
    testing.equal(sync.order_code(MemoryOrder.relaxed), 0)
    testing.equal(sync.order_code(MemoryOrder.consume), 1)
    testing.equal(sync.order_code(MemoryOrder.acquire), 1)
    testing.equal(sync.order_code(MemoryOrder.release), 2)
    testing.equal(sync.order_code(MemoryOrder.acquire_release), 3)
    testing.equal(sync.order_code(MemoryOrder.sequential), 4)
    print("sync order ok")
}
