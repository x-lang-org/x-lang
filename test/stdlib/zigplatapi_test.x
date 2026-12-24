import testing
import zigplatapi
import hex

function main() {
    testing.is_true(zigplatapi.s_isreg(33088))
    testing.is_true(zigplatapi.s_isdir(16877))
    testing.is_false(zigplatapi.s_isdir(33088))
    testing.is_true(zigplatapi.w_ifexited(0))
    testing.equal(zigplatapi.w_exitstatus(512), 2)
    testing.equal(zigplatapi.w_termsig(9), 9)
    testing.equal(zigplatapi.cap_to_index(65), 1)
    testing.equal(zigplatapi.cap_to_mask(1), 1)
    testing.is_true(zigplatapi.cap_valid(64))
    let ins = zigplatapi.bpf_mov(1, 2)
    testing.equal(ins & 255, 183)
    testing.equal((ins >> 8) & 255, 33)
    let mask = zigplatapi.sigaddset(zigplatapi.sigemptyset(), 15)
    testing.is_true(zigplatapi.sigismember(mask, 15))
    testing.is_false(zigplatapi.sigismember(mask, 14))
    testing.equal(zigplatapi.getpid() > 0, true)
    when hex.decode("00112233445566778899aabbccddeeff") is {
        Result.ok(value: raw) => {
            let g = zigplatapi.guid_format(raw)
            testing.equal(g, "00112233-4455-6677-8899-aabbccddeeff")
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    print("zigplatapi probe ok")
}
