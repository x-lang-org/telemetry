module compat

struct V {
    major: uint16,
    minor: uint8,
    patch: uint8,
}

// Returns <0 if "a < b"
// Returns 0 if "a == b"
// Returns >0 if "a > b"
function compare_versions(a: V, b: [integer]) -> integer {
    let mutable diff = (a.major as integer)
    if b.length() > 0 {
        diff -= b[0]
    }
    if diff == 0 {
        diff = (a.minor as integer)
        if b.length() > 1 {
            diff -= b[1]
        }
    }
    if diff == 0 {
        diff = (a.patch as integer)
        if b.length() > 2 {
            diff -= b[2]
        }
    }
    return diff
}

// The start is inclusive and the end is exclusive
struct VersionRange {
    start: V,
    end: V,
}

function is_version_supported(ranges: [VersionRange], version: [integer]) -> boolean {
    for r in ranges {
        if (compare_versions(r.start, version) <= 0) and ((r.end == (V {})) or (compare_versions(r.end, version) > 0)) {
            return true
        }
    }
    return false
}
