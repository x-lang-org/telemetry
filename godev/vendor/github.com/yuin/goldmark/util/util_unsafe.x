//x:build (!appengine && !js)

module util

import reflect
import unsafe

// BytesToReadOnlyString returns a string converted from given bytes.
export function bytes_to_read_only_string(b: [byte]) -> string {
    return *(((&b) as unsafe::Pointer) as (&string))
}

// StringToReadOnlyBytes returns bytes converted from given string.
export function string_to_read_only_bytes(s: string) -> [byte] {
    let mutable bs: [byte] = nil
    _ = bs
    let sh = (((&s) as unsafe::Pointer) as (&reflect::StringHeader))
    let mutable bh = (((&bs) as unsafe::Pointer) as (&reflect::SliceHeader))
    bh.data = sh.data
    bh.cap = sh.len
    bh.len = sh.len
    return bs
}
