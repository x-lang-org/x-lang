// LangArena: Etc::NeuralNet (port of neural_net.c, MIT).  A 2-10-1 XOR
// network: 13 neurons and 30 synapses initialised from the RNG, then 1000
// training epochs per run over 1700+340 runs.  The checksum hashes the sum
// of the four final outputs formatted with %.7f.
import helper

let nn_thr = array_filled_double(13, 0.0)
let nn_pthr = array_filled_double(13, 0.0)
let nn_err = array_filled_double(13, 0.0)
let nn_out = array_filled_double(13, 0.0)
let nn_w = array_filled_double(30, 0.0)
let nn_pw = array_filled_double(30, 0.0)

function nn_hidden_out(j: integer) -> unit {
    let h = 2 + j
    let mut a = nn_w[j] * nn_out[0]
    a = a + nn_w[10 + j] * nn_out[1]
    a = a - nn_thr[h]
    nn_out[h] = 1.0 / (1.0 + exp(0.0 - a))
    return
}

function nn_output_out() -> unit {
    let mut a = 0.0
    let mut k = 20
    while k < 30 {
        a = a + nn_w[k] * nn_out[k - 18]
        k = k + 1
    }
    a = a - nn_thr[12]
    nn_out[12] = 1.0 / (1.0 + exp(0.0 - a))
    return
}

function nn_forward(in0: Float, in1: Float) -> unit {
    nn_out[0] = in0
    nn_out[1] = in1
    let mut j = 0
    while j < 10 {
        nn_hidden_out(j)
        j = j + 1
    }
    nn_output_out()
    return
}

function nn_update_syn(k: integer, h: integer, src_out: Float) -> unit {
    let tmp = nn_w[k]
    nn_w[k] = nn_w[k] +
               (((0.3 * nn_err[h]) * src_out) + (0.3 * (nn_w[k] - nn_pw[k])))
    nn_pw[k] = tmp
    return
}

function nn_update_thr(h: integer) -> unit {
    let tmp = nn_thr[h]
    nn_thr[h] = nn_thr[h] + (((0.3 * nn_err[h]) * (0.0 - 1.0)) +
                             (0.3 * (nn_thr[h] - nn_pthr[h])))
    nn_pthr[h] = tmp
    return
}

function nn_output_train(target: Float) -> unit {
    let d = nn_out[12]
    nn_err[12] = (target - d) * (d * (1.0 - d))
    let mut k = 20
    while k < 30 {
        nn_update_syn(k, 12, nn_out[k - 18])
        k = k + 1
    }
    nn_update_thr(12)
    return
}

function nn_hidden_train(j: integer) -> unit {
    let h = 2 + j
    let sum = nn_pw[20 + j] * nn_err[12]
    nn_err[h] = sum * (nn_out[h] * (1.0 - nn_out[h]))
    nn_update_syn(j, h, nn_out[0])
    nn_update_syn(10 + j, h, nn_out[1])
    nn_update_thr(h)
    return
}

function nn_train(in0: Float, in1: Float, target: Float) -> unit {
    nn_forward(in0, in1)
    nn_output_train(target)
    let mut j = 0
    while j < 10 {
        nn_hidden_train(j)
        j = j + 1
    }
    return
}

function nn_init() -> unit {
    helper_reset()
    let mut i = 0
    while i < 13 {
        let r = helper_next_float(1.0)
        nn_thr[i] = r * 2.0 - 1.0
        nn_pthr[i] = nn_thr[i]
        i = i + 1
    }
    let mut k = 0
    let mut src = 0
    while src < 2 {
        let mut j = 0
        while j < 10 {
            let r = helper_next_float(1.0)
            nn_w[k] = r * 2.0 - 1.0
            nn_pw[k] = nn_w[k]
            k = k + 1
            j = j + 1
        }
        src = src + 1
    }
    let mut j2 = 0
    while j2 < 10 {
        let r = helper_next_float(1.0)
        nn_w[k] = r * 2.0 - 1.0
        nn_pw[k] = nn_w[k]
        k = k + 1
        j2 = j2 + 1
    }
    return
}

function main() -> integer {
    nn_init()
    let iterations = 1700
    let warmup = (iterations * 2) / 10
    let mutable run = 0
    while run < warmup + iterations {
        let mutable it = 0
        while it < 1000 {
            nn_train(0.0, 0.0, 0.0)
            nn_train(1.0, 0.0, 1.0)
            nn_train(0.0, 1.0, 1.0)
            nn_train(1.0, 1.0, 0.0)
            it = it + 1
        }
        run = run + 1
    }
    let mutable sum = 0.0
    nn_forward(0.0, 0.0)
    sum = sum + nn_out[12]
    nn_forward(0.0, 1.0)
    sum = sum + nn_out[12]
    nn_forward(1.0, 0.0)
    sum = sum + nn_out[12]
    nn_forward(1.0, 1.0)
    sum = sum + nn_out[12]
    print_checksum(checksum_f64(sum))
    return 0
}
