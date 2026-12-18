//x:build js && wasm

module fs

import os

let mutable checked_if_windows: boolean

let mutable cached_if_windows: boolean

export function check_if_windows() -> boolean {
    if not checked_if_windows {
        checked_if_windows = true
        let (_, err) = os::stat("C:\\")
        cached_if_windows = err == nil
    }
    return cached_if_windows
}
