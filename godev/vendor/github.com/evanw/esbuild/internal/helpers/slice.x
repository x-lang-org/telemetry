module helpers

export function string_slices_are_equal(a: [string], b: [string]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for (i, ai) in a {
        if ai != b[i] {
            return false
        }
    }
    return true
}
