module xxhash

// Sum64 computes the 64-bit xxHash digest of b.
export function sum64(mutable b: [byte]) -> uint64 {
    let n = b.length()
    let mutable h: uint64 = 0
    if n >= 32 {
        let mutable v1 = prime1v + PRIME2
        let mutable v2 = PRIME2
        let mutable v3 = (0 as uint64)
        let mutable v4 = -prime1v
        while b.length() >= 32 {
            v1 = round(v1, u64(b[0..<8].with_max_capacity(b.length())))
            v2 = round(v2, u64(b[8..<16].with_max_capacity(b.length())))
            v3 = round(v3, u64(b[16..<24].with_max_capacity(b.length())))
            v4 = round(v4, u64(b[24..<32].with_max_capacity(b.length())))
            b = b[32..<b.length()].with_max_capacity(b.length())
        }
        h = rol1(v1) + rol7(v2) + rol12(v3) + rol18(v4)
        h = merge_round(h, v1)
        h = merge_round(h, v2)
        h = merge_round(h, v3)
        h = merge_round(h, v4)
    } else {
        h = PRIME5
    }
    h += (n as uint64)
    let (mutable i, end) = (0, b.length())
    while (i + 8) <= end {
        let k1 = round(0, u64(b[i..<i + 8].with_max_capacity(b.length())))
        h ^= k1
        h = (rol27(h) * PRIME1) + PRIME4
        i += 8
    }
    if (i + 4) <= end {
        h ^= (u32(b[i..<i + 4].with_max_capacity(b.length())) as uint64) * PRIME1
        h = (rol23(h) * PRIME2) + PRIME3
        i += 4
    }
    while i < end {
        h ^= (b[i] as uint64) * PRIME5
        h = rol11(h) * PRIME1
        i += 1
    }
    h ^= h >> 33
    h *= PRIME2
    h ^= h >> 29
    h *= PRIME3
    h ^= h >> 32
    return h
}

function write_blocks(mutable d: &Digest, mutable b: [byte]) -> integer {
    let (mutable v1, mutable v2, mutable v3, mutable v4) = (d.v1, d.v2, d.v3, d.v4)
    let n = b.length()
    while b.length() >= 32 {
        v1 = round(v1, u64(b[0..<8].with_max_capacity(b.length())))
        v2 = round(v2, u64(b[8..<16].with_max_capacity(b.length())))
        v3 = round(v3, u64(b[16..<24].with_max_capacity(b.length())))
        v4 = round(v4, u64(b[24..<32].with_max_capacity(b.length())))
        b = b[32..<b.length()].with_max_capacity(b.length())
    }
    (d.v1, d.v2, d.v3, d.v4) = (v1, v2, v3, v4)
    return n - b.length()
}
