module helpers

import sync.atomic

// Go's "sync.WaitGroup" is not thread-safe. Specifically it's not safe to call
// "Add" concurrently with "Wait", which is problematic because we have a case
// where we would like to do that.
//
// This is a simple alternative implementation of "sync.WaitGroup" that is
// thread-safe and that works for our purposes. We don't need to worry about
// multiple waiters so the implementation can be very simple.
export struct ThreadSafeWaitGroup {
    counter: int32,
    channel: Channel<struct {}>,
}

export function make_thread_safe_wait_group() -> &ThreadSafeWaitGroup {
    return &ThreadSafeWaitGroup { channel: Channel<struct {}>::new(1) }
}

export function (mutable wg: &ThreadSafeWaitGroup).add(delta: int32) {
    {
        let counter = atomic::add_int32(&wg.counter, delta)
        if counter == 0 {
            wg.channel.send(struct {} {})
        } else if counter < 0 {
            panic("sync: negative WaitGroup counter")
        }
    }
}

export function (wg: &ThreadSafeWaitGroup).done() {
    wg.add(-1)
}

export function (wg: &ThreadSafeWaitGroup).wait() {
    wg.channel.receive()
}
