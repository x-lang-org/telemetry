module helpers

import fmt
import strings

export function string_arrays_equal(a: [string], b: [string]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for (i, x) in a {
        if x != b[i] {
            return false
        }
    }
    return true
}

export function string_array_to_quoted_comma_separated_string(a: [string]) -> string {
    let sb = strings::Builder {}
    for (i, str) in a {
        if i > 0 {
            sb.write_string(", ")
        }
        sb.write_string(fmt::sprintf("%q", str))
    }
    return sb.string()
}
