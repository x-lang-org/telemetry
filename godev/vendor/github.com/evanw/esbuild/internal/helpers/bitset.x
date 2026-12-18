module helpers

import bytes

export struct BitSet {
    entries: [byte],
}

export function new_bit_set(bit_count: uint) -> BitSet {
    return BitSet { entries: ([byte])::with_length((bit_count + 7) / 8) }
}

export function (bs: BitSet).has_bit(bit: uint) -> boolean {
    return (bs.entries[bit / 8] & (1 << (bit & 7))) != 0
}

export function (mutable bs: BitSet).set_bit(bit: uint) {
    bs.entries[bit / 8] |= 1 << (bit & 7)
}

export function (bs: BitSet).equals(other: BitSet) -> boolean {
    return bytes::equal(bs.entries, other.entries)
}

export function (bs: BitSet).string() -> string {
    return (bs.entries as string)
}
