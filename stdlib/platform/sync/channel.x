// X standard library: typed buffered message channels (module channel)
//
// Language-level unbuffered synchronous channels are the built-in Channel<T>
// type with `.send`/`.receive` and `wait for any`.  This library module adds
// a bounded buffered FIFO record with an explicit closed state: send waits
// for space, receive waits for a message, and a closed and drained channel
// reports channel.closed.  Blocking calls yield the runtime lock while they
// wait, so tasks started with `concurrently` can make progress; because the
// wait is a cooperative polling loop, tasks should prefer the language
// Channel<T> or short waits when possible.  channel.try_send and
// channel.try_receive provide non-blocking operations with explicit results.

module channel

import errors

choice ChannelReceive<T> {
    channel_message(value: T),
    channel_empty,
    channel_closed,
}

record Channel<T> {
    items: [T],
    head: integer,
    capacity: integer,
    closed: boolean,
}

function channel_buffered<T>(capacity: integer) -> Result<Channel<T>, Error> {
    if capacity <= 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "channel.buffered: capacity must be positive"))
    }
    let mutable items: [T] = []
    return Result.ok(value: Channel(items: items, head: 0, capacity: capacity, closed: false))
}

function channel_length<T>(channel: Channel<T>) -> integer {
    let count = channel.items.length() - channel.head
    if count < 0 then {
        return 0
    }
    return count
}

function channel_capacity<T>(channel: Channel<T>) -> integer {
    return channel.capacity
}

function channel_is_closed<T>(channel: Channel<T>) -> boolean {
    return channel.closed
}

function channel_is_empty<T>(channel: Channel<T>) -> boolean {
    return channel_length(channel) == 0
}

function channel_compact<T>(mutable channel: Channel<T>) {
    if channel.head >= channel.items.length() then {
        channel.items.clear()
        channel.head = 0
    }
}

function channel_close<T>(mutable channel: Channel<T>) {
    channel.closed = true
}

function channel_clear<T>(mutable channel: Channel<T>) {
    channel.items.clear()
    channel.head = 0
}

function channel_try_send<T>(mutable channel: Channel<T>, value: T) -> Result<unit, Error> {
    if channel.closed then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "channel.send: channel is closed"))
    }
    if channel_length(channel) >= channel.capacity then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.would_block,
            message: "channel.send: channel is full"))
    }
    channel.items.push(value)
    return Result.ok(value: ())
}

function channel_send<T>(mutable channel: Channel<T>, value: T) -> Result<unit, Error> {
    while not channel.closed and channel_length(channel) >= channel.capacity {
        _runtime_thread_yield()
    }
    return channel_try_send(channel, value)
}

function channel_try_receive<T>(mutable channel: Channel<T>) -> ChannelReceive<T> {
    if channel_length(channel) == 0 then {
        if channel.closed then {
            return ChannelReceive.channel_closed
        }
        return ChannelReceive.channel_empty
    }
    let value = channel.items[channel.head]
    channel.head += 1
    channel_compact(channel)
    return ChannelReceive.channel_message(value: value)
}

function channel_receive<T>(mutable channel: Channel<T>) -> ChannelReceive<T> {
    while not channel.closed and channel_length(channel) == 0 {
        _runtime_thread_yield()
    }
    return channel_try_receive(channel)
}
