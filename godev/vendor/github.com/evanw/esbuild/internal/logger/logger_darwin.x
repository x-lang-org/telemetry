//x:build darwin

module logger

import os
import "golang.org/x/sys/unix"

export const SUPPORTS_COLOR_ESCAPES = true

export function get_terminal_info(file: &os::File) -> TerminalInfo {
    let mutable info: TerminalInfo = TerminalInfo {}
    _ = info
    let fd = file.fd()
    {
        let (_, err) = unix::ioctl_get_termios((fd as integer), unix::TIOCGETA)
        if err == nil {
            info.is_tty = true
            info.use_color_escapes = not has_no_color_environment_variable()
            {
                let (w, err_1) = unix::ioctl_get_winsize((fd as integer), unix::TIOCGWINSZ)
                if err_1 == nil {
                    info.width = (w.col as integer)
                    info.height = (w.row as integer)
                }
            }
        }
    }
    return info
}

function write_string_with_color(file: &os::File, text: string) {
    file.write_string(text)
}
