// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/batch.go
module trace

import bytes
import encoding.binary
import fmt
import io
import internal.trace.tracev2
import internal.trace.version

// Timestamp is an unprocessed timestamp.
type Timestamp = uint64

// Batch represents a batch of trace events.
// It is unparsed except for its header.
struct Batch {
    m: ThreadID,
    time: Timestamp,
    data: [byte],
    exp: tracev2::Experiment,
}

function (b: &Batch).is_strings_batch() -> boolean {
    return b.exp == tracev2::NO_EXPERIMENT and b.data.length() > 0 and b.data[0] as tracev2::EventType == tracev2::EV_STRINGS
}

function (b: &Batch).is_stacks_batch() -> boolean {
    return b.exp == tracev2::NO_EXPERIMENT and b.data.length() > 0 and b.data[0] as tracev2::EventType == tracev2::EV_STACKS
}

function (b: &Batch).is_cpu_samples_batch() -> boolean {
    return b.exp == tracev2::NO_EXPERIMENT and b.data.length() > 0 and b.data[0] as tracev2::EventType == tracev2::EV_CPU_SAMPLES
}

function (b: &Batch).is_sync_batch(ver: version::Version) -> boolean {
    return b.exp == tracev2::NO_EXPERIMENT and b.data.length() > 0 and ((b.data[0] as tracev2::EventType == tracev2::EV_FREQUENCY and ver < version::GO125) or (b.data[0] as tracev2::EventType == tracev2::EV_SYNC and ver >= version::GO125))
}

function (b: &Batch).is_end_of_generation() -> boolean {
    return b.exp == tracev2::NO_EXPERIMENT and b.data.length() > 0 and b.data[0] as tracev2::EventType == tracev2::EV_END_OF_GENERATION
}

// read_batch reads the next full batch from r.
function read_batch(r: interface { io::Reader; io::ByteReader }) -> (Batch, uint64, Error) {
    let (b, mutable err) = r.read_byte()
    if err != nil {
        return (Batch {}, 0, err)
    }
    {
        let typ = b as tracev2::EventType
        if typ == tracev2::EV_END_OF_GENERATION {
            return (Batch { m: NO_THREAD, exp: tracev2::NO_EXPERIMENT, data: [b] }, 0, nil)
        }
    }
    {
        let typ = b as tracev2::EventType
        if typ != tracev2::EV_EVENT_BATCH and typ != tracev2::EV_EXPERIMENTAL_BATCH {
            return (Batch {}, 0, fmt::errorf("expected batch event, got event %d", typ))
        }
    }
    let mutable exp = tracev2::NO_EXPERIMENT
    if b as tracev2::EventType == tracev2::EV_EXPERIMENTAL_BATCH {
        let (e, err) = r.read_byte()
        if err != nil {
            return (Batch {}, 0, err)
        }
        exp = e as tracev2::Experiment
    }
    let mutable gen: uint64 = 0
    (gen, err) = binary::read_uvarint(r)
    if err != nil {
        return (Batch {}, gen, fmt::errorf("error reading batch gen: %w", err))
    }
    let mutable m: uint64 = 0
    (m, err) = binary::read_uvarint(r)
    if err != nil {
        return (Batch {}, gen, fmt::errorf("error reading batch M ID: %w", err))
    }
    let mutable ts: uint64 = 0
    (ts, err) = binary::read_uvarint(r)
    if err != nil {
        return (Batch {}, gen, fmt::errorf("error reading batch timestamp: %w", err))
    }
    let mutable size: uint64 = 0
    (size, err) = binary::read_uvarint(r)
    if err != nil {
        return (Batch {}, gen, fmt::errorf("error reading batch size: %w", err))
    }
    if size > tracev2::MAX_BATCH_SIZE {
        return (Batch {}, gen, fmt::errorf("invalid batch size %d, maximum is %d", size, tracev2::MAX_BATCH_SIZE))
    }
    let mutable data = bytes::Buffer {}
    data.grow(size as integer)
    let mutable n: int64 = 0
    (n, err) = io::copy_n(&data, r, size as int64)
    if n != size as int64 {
        return (Batch {}, gen, fmt::errorf("failed to read full batch: read %d but wanted %d", n, size))
    }
    if err != nil {
        return (Batch {}, gen, fmt::errorf("copying batch data: %w", err))
    }
    return (Batch { m: m as ThreadID, time: ts as Timestamp, data: data.bytes(), exp: exp }, gen, nil)
}
