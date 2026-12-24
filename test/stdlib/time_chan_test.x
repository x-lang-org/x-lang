import channel
import testing
import time
import time_ext

function main() {
    let timer = time_ext.new_timer(time.milliseconds(5))
    when channel.receive(timer.c) is {
        ChannelReceive.channel_message(value: dt) => {
            testing.is_true(dt.year >= 2000)
        }
        ChannelReceive.channel_empty => { testing.fail("timer channel empty") }
        ChannelReceive.channel_closed => { testing.fail("timer channel closed") }
    }
    let mutable ticker = time_ext.new_ticker(time.milliseconds(5))
    when channel.receive(ticker.c) is {
        ChannelReceive.channel_message(value: dt2) => {
            testing.is_true(dt2.year >= 2000)
        }
        ChannelReceive.channel_empty => { testing.fail("ticker channel empty") }
        ChannelReceive.channel_closed => { testing.fail("ticker channel closed") }
    }
    time_ext.ticker_stop(ticker)
    print("time chan ok")
}
