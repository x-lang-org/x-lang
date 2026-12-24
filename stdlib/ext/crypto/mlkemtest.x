// X standard library: Go crypto/mlkem/mlkemtest deterministic encapsulation
// (module mlkemtest)
//
// Implements derandomized ML-KEM-768 and ML-KEM-1024 encapsulation
// (ML-KEM.Encaps_internal from FIPS 203) using a caller-supplied 32-byte
// randomness value, matching Go's crypto/mlkem/mlkemtest package for
// known-answer tests.

module mlkemtest

import bytes
import errors
import mlkem

function mlkemtest_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function mlkemtest_encapsulate768(ek: MlkemEncapsulationKey768, random: Bytes) -> Result<(Bytes, Bytes), Error> {
    if bytes.length(random) != 32 then {
        return Result.error(problem: mlkemtest_error("mlkemtest: Encapsulate768: random must be 32 bytes"))
    }
    return mlkem.encaps_state(ek.state, 3, random)
}

function mlkemtest_encapsulate1024(ek: MlkemEncapsulationKey1024, random: Bytes) -> Result<(Bytes, Bytes), Error> {
    if bytes.length(random) != 32 then {
        return Result.error(problem: mlkemtest_error("mlkemtest: Encapsulate1024: random must be 32 bytes"))
    }
    return mlkem.encaps_state(ek.state, 4, random)
}
