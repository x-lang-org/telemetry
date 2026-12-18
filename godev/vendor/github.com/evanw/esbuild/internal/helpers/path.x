module helpers

import strings

export function is_inside_node_modules(mutable path: string) -> boolean {
    loop {
        let slash = strings::last_index_any(path, "/\\")
        if slash == -1 {
            return false
        }
        let (dir, base) = (path[..<slash], path[slash + 1..])
        if base == "node_modules" {
            return true
        }
        path = dir
    }
}
