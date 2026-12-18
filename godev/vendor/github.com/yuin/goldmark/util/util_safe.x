//x:build (appengine || js)

module util

// BytesToReadOnlyString returns a string converted from given bytes.
export function bytes_to_read_only_string(b: [byte]) -> string {
    return (b as string)
}

// StringToReadOnlyBytes returns bytes converted from given string.
export function string_to_read_only_bytes(s: string) -> [byte] {
    return (s as [byte])
}
