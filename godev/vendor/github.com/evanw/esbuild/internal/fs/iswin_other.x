//x:build (!js || !wasm) && !windows

module fs

export function check_if_windows() -> boolean {
    return false
}
