//x:build windows

module logger

import os
import strings
import syscall
import unsafe

export const SUPPORTS_COLOR_ESCAPES = true

let kernel32 = syscall::new_lazy_dll("kernel32.dll")

let get_console_mode = kernel32.new_proc("GetConsoleMode")

let set_console_text_attribute = kernel32.new_proc("SetConsoleTextAttribute")

let get_console_screen_buffer_info = kernel32.new_proc("GetConsoleScreenBufferInfo")

struct ConsoleScreenBufferInfo {
    dw_size_x: int16,
    dw_size_y: int16,
    dw_cursor_position_x: int16,
    dw_cursor_position_y: int16,
    w_attributes: uint16,
    sr_window_left: int16,
    sr_window_top: int16,
    sr_window_right: int16,
    sr_window_bottom: int16,
    dw_maximum_window_size_x: int16,
    dw_maximum_window_size_y: int16,
}

export function get_terminal_info(file: &os::File) -> TerminalInfo {
    let fd = file.fd()
    let unused: uint32 = 0
    let (is_tty, _, _) = syscall::syscall(get_console_mode.addr(), 2, fd, (((&unused) as unsafe::Pointer) as uintptr), 0)
    let info: ConsoleScreenBufferInfo = ConsoleScreenBufferInfo {}
    syscall::syscall(get_console_screen_buffer_info.addr(), 2, fd, (((&info) as unsafe::Pointer) as uintptr), 0)
    return TerminalInfo { is_tty: is_tty != 0, width: (info.dw_size_x as integer) - 1, height: (info.dw_size_y as integer) - 1, use_color_escapes: not has_no_color_environment_variable() }
}

export const FOREGROUND_BLUE: uint8 = 1 << 0
export const FOREGROUND_GREEN: uint8 = 1 << 1
export const FOREGROUND_RED: uint8 = 1 << 2
export const FOREGROUND_INTENSITY: uint8 = 1 << 3
export const BACKGROUND_BLUE: uint8 = 1 << 4
export const BACKGROUND_GREEN: uint8 = 1 << 5
export const BACKGROUND_RED: uint8 = 1 << 6
export const BACKGROUND_INTENSITY: uint8 = 1 << 7

let windows_escape_sequence_map = ({string: uint8}) { terminal_colors.reset: FOREGROUND_RED | FOREGROUND_GREEN | FOREGROUND_BLUE, terminal_colors.dim: FOREGROUND_RED | FOREGROUND_GREEN | FOREGROUND_BLUE, terminal_colors.bold: FOREGROUND_RED | FOREGROUND_GREEN | FOREGROUND_BLUE | FOREGROUND_INTENSITY, terminal_colors.underline: FOREGROUND_RED | FOREGROUND_GREEN | FOREGROUND_BLUE, terminal_colors.red: FOREGROUND_RED, terminal_colors.green: FOREGROUND_GREEN, terminal_colors.blue: FOREGROUND_BLUE, terminal_colors.cyan: FOREGROUND_GREEN | FOREGROUND_BLUE, terminal_colors.magenta: FOREGROUND_RED | FOREGROUND_BLUE, terminal_colors.yellow: FOREGROUND_RED | FOREGROUND_GREEN, terminal_colors.red_bg_red: FOREGROUND_RED | BACKGROUND_RED, terminal_colors.red_bg_white: FOREGROUND_RED | FOREGROUND_GREEN | FOREGROUND_BLUE | BACKGROUND_RED, terminal_colors.green_bg_green: FOREGROUND_GREEN | BACKGROUND_GREEN, terminal_colors.green_bg_white: FOREGROUND_RED | FOREGROUND_GREEN | FOREGROUND_BLUE | BACKGROUND_GREEN, terminal_colors.blue_bg_blue: FOREGROUND_BLUE | BACKGROUND_BLUE, terminal_colors.blue_bg_white: FOREGROUND_RED | FOREGROUND_GREEN | FOREGROUND_BLUE | BACKGROUND_BLUE, terminal_colors.cyan_bg_cyan: FOREGROUND_GREEN | FOREGROUND_BLUE | BACKGROUND_GREEN | BACKGROUND_BLUE, terminal_colors.cyan_bg_black: BACKGROUND_GREEN | BACKGROUND_BLUE, terminal_colors.magenta_bg_magenta: FOREGROUND_RED | FOREGROUND_BLUE | BACKGROUND_RED | BACKGROUND_BLUE, terminal_colors.magenta_bg_black: BACKGROUND_RED | BACKGROUND_BLUE, terminal_colors.yellow_bg_yellow: FOREGROUND_RED | FOREGROUND_GREEN | BACKGROUND_RED | BACKGROUND_GREEN, terminal_colors.yellow_bg_black: BACKGROUND_RED | BACKGROUND_GREEN }

function write_string_with_color(file: &os::File, mutable text: string) {
    let fd = file.fd()
    let mutable i = 0
    while i < text.length() {
        if text[i] != 033 {
            i += 1
            continue
        }
        let mutable window = text[i..]
        if window.length() > 8 {
            window = window[..<8]
        }
        let mutable m = strings::index_byte(window, 'm')
        if m == -1 {
            i += 1
            continue
        }
        m += i + 1
        let (attributes, ok) = windows_escape_sequence_map[text[i..<m]]
        if not ok {
            i += 1
            continue
        }
        file.write_string(text[..<i])
        text = text[m..]
        i = 0
        set_console_text_attribute.call(fd, (attributes as uintptr))
    }
    file.write_string(text)
}
