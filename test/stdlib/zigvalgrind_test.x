import testing
import zigvalgrind
import zigspirv

function main() {
    testing.equal(zigvalgrind.running_on_valgrind(), 0)
    testing.equal(zigvalgrind.count_errors(), 0)
    testing.equal(zigvalgrind.tool_base("CL"), 0x434c0000)
    testing.is_true(zigvalgrind.is_tool("CL", 0x434c1234))
    testing.equal(zigvalgrind.MEMPOOL_AUTO_FREE, 1)
    testing.equal(zigvalgrind.MEMPOOL_META_POOL, 2)
    testing.equal(zigvalgrind.doClientRequest(7, 4097, 0, 0, 0, 0, 0), 7)
    let sem = zigspirv.memory_semantics_none()
    testing.is_false(sem.acquire)
    testing.is_false(sem.volatile_memory)
    print("zigvalgrind ok")
}
