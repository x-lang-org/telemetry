module helpers

import runtime.debug
import strings

export function pretty_printed_stack() -> string {
    let mutable lines = strings::split(strings::trim_space((debug::stack() as string)), "\n")
    if lines.length() > 0 {
        {
            let first = lines[0]
            if strings::has_prefix(first, "goroutine ") and strings::has_suffix(first, ":") {
                lines = lines[1..]
            }
        }
    }
    let sb = strings::Builder {}
    for line in lines {
        if strings::has_prefix(line, "\t") {
            line = line[1..]
            line = strings::trim_prefix(line, "github.com/evanw/esbuild/")
            {
                let offset = strings::last_index(line, " +0x")
                if offset != -1 {
                    line = line[..<offset]
                }
            }
            sb.write_string(" (")
            sb.write_string(line)
            sb.write_string(")")
            continue
        }
        if sb.len() > 0 {
            sb.write_byte('\n')
        }
        if strings::has_suffix(line, ")") {
            {
                let paren = strings::last_index_byte(line, '(')
                if paren != -1 {
                    line = line[..<paren]
                }
            }
        }
        {
            let slash = strings::last_index_byte(line, '/')
            if slash != -1 {
                line = line[slash + 1..]
            }
        }
        sb.write_string(line)
    }
    return sb.string()
}
