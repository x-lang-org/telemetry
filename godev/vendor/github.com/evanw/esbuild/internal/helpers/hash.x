module helpers

// From: http://boost.sourceforge.net/doc/html/boost/hash_combine.html
export function hash_combine(seed: uint32, hash: uint32) -> uint32 {
    return seed ^ (hash + 0x9e3779b9 + (seed << 6) + (seed >> 2))
}

export function hash_combine_string(mutable seed: uint32, text: string) -> uint32 {
    seed = hash_combine(seed, (text.length() as uint32))
    for c in text {
        seed = hash_combine(seed, (c as uint32))
    }
    return seed
}
