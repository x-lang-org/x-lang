import bytes
import bigint
import crypto
import rsa
import testing

function main() {
    let opts = PSSOptions(salt_length: 0, hash_kind: "SHA-256")
    testing.equal(rsa.pss_options_hash_func(opts), "SHA-256", "PSSOptions.HashFunc")
    let bad = rsa.generate_multi_prime_key(1, 512)
    let mutable bad_error = false
    when bad is {
        Result.error(problem: _) => { bad_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_error, "multi-prime rejects nprimes < 2")
    when rsa.generate_multi_prime_key(3, 384) is {
        Result.error(problem: e) => { testing.fail("generate multi-prime: " + e.message) }
        Result.ok(value: key) => {
            testing.equal(key.primes.length(), 3, "three primes")
            testing.equal(bigint.bit_length(key.public_key.n), 384, "multi-prime modulus bits")
            when rsa.private_key_validate(key) is {
                Result.error(problem: e) => { testing.fail("validate multi-prime: " + e.message) }
                Result.ok(value: _) => { }
            }
            let digest = crypto.sha256(bytes.from_string("multi prime message"))
            when rsa.sign_pss(key, "SHA-256", digest, 0) is {
                Result.error(problem: e) => { testing.fail("sign multi-prime: " + e.message) }
                Result.ok(value: sig) => {
                    when rsa.verify_pss(key.public_key, "SHA-256", digest, sig, 0) is {
                        Result.error(problem: e) => { testing.fail("verify multi-prime: " + e.message) }
                        Result.ok(value: _) => { }
                    }
                }
            }
        }
    }
    print("rsa multi ok")
}
