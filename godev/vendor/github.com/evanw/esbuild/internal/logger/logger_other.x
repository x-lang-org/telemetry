//x:build !darwin && !linux && !windows

module logger

import os

export const SUPPORTS_COLOR_ESCAPES = false

export function get_terminal_info(_: &os::File) -> TerminalInfo {
    return TerminalInfo {}
}

function write_string_with_color(file: &os::File, text: string) {
    file.write_string(text)
}
