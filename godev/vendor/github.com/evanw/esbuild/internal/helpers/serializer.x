module helpers

import sync

// Each call to "Enter(i)" doesn't start until "Leave(i-1)" is called
export struct Serializer {
    flags: [sync::WaitGroup],
}

export function make_serializer(count: integer) -> Serializer {
    let flags = ([sync::WaitGroup])::with_length(count)
    {
        let mutable i = 0
        while i < count {
            flags[i].add(1)
            i += 1
        }
    }
    return Serializer { flags: flags }
}

export function (s: &Serializer).enter(i: integer) {
    if i > 0 {
        s.flags[i - 1].wait()
    }
}

export function (s: &Serializer).leave(i: integer) {
    s.flags[i].done()
}
