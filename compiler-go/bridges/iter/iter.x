module std.iter

export type Seq<V> = ((V) -> boolean) -> unit

export type Seq2<K, V> = ((K, V) -> boolean) -> unit

struct PullResult<V> {
    val: V,
    ok: boolean,
}

struct PullResult2<K, V> {
    k: K,
    v: V,
    ok: boolean,
}

export function pull<V>(seq: Seq<V>) -> (() -> (V, boolean), () -> unit) {
    let mutable next_ch = Channel<boolean>::new()
    let mutable val_ch = Channel<PullResult<V>>::new()
    let mutable stopped = false
    let mutable exhausted = false

    concurrently {
        let cont = next_ch.receive()
        if not cont {
            val_ch.send(PullResult<V> { val: V::zero(), ok: false })
            return
        }
        seq(function(v: V) -> boolean {
            val_ch.send(PullResult<V> { val: v, ok: true })
            return next_ch.receive()
        })
        val_ch.send(PullResult<V> { val: V::zero(), ok: false })
    }

    let next = function() -> (V, boolean) {
        if stopped or exhausted {
            return (V::zero(), false)
        }
        next_ch.send(true)
        let res = val_ch.receive()
        if not res.ok {
            exhausted = true
            return (V::zero(), false)
        }
        return (res.val, true)
    }

    let stop = function() {
        if not stopped {
            stopped = true
            if not exhausted {
                next_ch.send(false)
                _ = val_ch.receive()
                exhausted = true
            }
        }
    }
    return (next, stop)
}

export function pull2<K, V>(seq: Seq2<K, V>) -> (() -> (K, V, boolean), () -> unit) {
    let mutable next_ch = Channel<boolean>::new()
    let mutable val_ch = Channel<PullResult2<K, V>>::new()
    let mutable stopped = false
    let mutable exhausted = false

    concurrently {
        let cont = next_ch.receive()
        if not cont {
            val_ch.send(PullResult2<K, V> { k: K::zero(), v: V::zero(), ok: false })
            return
        }
        seq(function(k: K, v: V) -> boolean {
            val_ch.send(PullResult2<K, V> { k: k, v: v, ok: true })
            return next_ch.receive()
        })
        val_ch.send(PullResult2<K, V> { k: K::zero(), v: V::zero(), ok: false })
    }

    let next = function() -> (K, V, boolean) {
        if stopped or exhausted {
            return (K::zero(), V::zero(), false)
        }
        next_ch.send(true)
        let res = val_ch.receive()
        if not res.ok {
            exhausted = true
            return (K::zero(), V::zero(), false)
        }
        return (res.k, res.v, true)
    }

    let stop = function() {
        if not stopped {
            stopped = true
            if not exhausted {
                next_ch.send(false)
                _ = val_ch.receive()
                exhausted = true
            }
        }
    }
    return (next, stop)
}
