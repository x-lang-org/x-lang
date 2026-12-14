// Code generated from _gen/AMD64latelower.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteAMD64latelower.go
module ssa

import internal.buildcfg

function rewrite_value_amd64latelower(v: &Value) -> boolean {
    when v.op is {
        OP_AMD64_MOVBQZX => {
            return rewrite_value_amd64latelower_op_amd64_movbqzx(v)
        }
        OP_AMD64_MOVLQZX => {
            return rewrite_value_amd64latelower_op_amd64_movlqzx(v)
        }
        OP_AMD64_MOVWQZX => {
            return rewrite_value_amd64latelower_op_amd64_movwqzx(v)
        }
        OP_AMD64_SARL => {
            return rewrite_value_amd64latelower_op_amd64_sarl(v)
        }
        OP_AMD64_SARQ => {
            return rewrite_value_amd64latelower_op_amd64_sarq(v)
        }
        OP_AMD64_SHLL => {
            return rewrite_value_amd64latelower_op_amd64_shll(v)
        }
        OP_AMD64_SHLQ => {
            return rewrite_value_amd64latelower_op_amd64_shlq(v)
        }
        OP_AMD64_SHRL => {
            return rewrite_value_amd64latelower_op_amd64_shrl(v)
        }
        OP_AMD64_SHRQ => {
            return rewrite_value_amd64latelower_op_amd64_shrq(v)
        }
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_movbqzx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not zero_upper56_bits(x, 3) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_movlqzx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not zero_upper32_bits(x, 3) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_movwqzx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not zero_upper48_bits(x, 3) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_sarl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goamd64 >= 3) {
            break
        }
        v.reset(OP_AMD64_SARXL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_sarq(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goamd64 >= 3) {
            break
        }
        v.reset(OP_AMD64_SARXQ)
        v.add_arg2(x, y)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_shll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goamd64 >= 3) {
            break
        }
        v.reset(OP_AMD64_SHLXL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_shlq(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goamd64 >= 3) {
            break
        }
        v.reset(OP_AMD64_SHLXQ)
        v.add_arg2(x, y)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_shrl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goamd64 >= 3) {
            break
        }
        v.reset(OP_AMD64_SHRXL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

function rewrite_value_amd64latelower_op_amd64_shrq(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goamd64 >= 3) {
            break
        }
        v.reset(OP_AMD64_SHRXQ)
        v.add_arg2(x, y)
        return true
    }
    return false
}

function rewrite_block_amd64latelower(b: &Block) -> boolean {
    return false
}
