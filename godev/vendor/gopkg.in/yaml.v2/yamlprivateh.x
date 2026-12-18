module yaml

// The size of the input raw buffer.
const INPUT_RAW_BUFFER_SIZE = 512
// The size of the input buffer.
// It should be possible to decode the whole raw buffer.
const INPUT_BUFFER_SIZE = INPUT_RAW_BUFFER_SIZE * 3
// The size of the output buffer.
const OUTPUT_BUFFER_SIZE = 128
// The size of the output raw buffer.
// It should be possible to encode the whole output buffer.
const OUTPUT_RAW_BUFFER_SIZE = ((OUTPUT_BUFFER_SIZE * 2) + 2)
// The size of other stacks and queues.
const INITIAL_STACK_SIZE = 16
const INITIAL_QUEUE_SIZE = 16
const INITIAL_STRING_SIZE = 16

// Check if the character at the specified position is an alphabetical
// character, a digit, '_', or '-'.
function is_alpha(b: [byte], i: integer) -> boolean {
    return ((b[i] >= '0') and (b[i] <= '9')) or ((b[i] >= 'A') and (b[i] <= 'Z')) or ((b[i] >= 'a') and (b[i] <= 'z')) or (b[i] == '_') or (b[i] == '-')
}

// Check if the character at the specified position is a digit.
function is_digit(b: [byte], i: integer) -> boolean {
    return (b[i] >= '0') and (b[i] <= '9')
}

// Get the value of a digit.
function as_digit(b: [byte], i: integer) -> integer {
    return (b[i] as integer) - '0'
}

// Check if the character at the specified position is a hex-digit.
function is_hex(b: [byte], i: integer) -> boolean {
    return ((b[i] >= '0') and (b[i] <= '9')) or ((b[i] >= 'A') and (b[i] <= 'F')) or ((b[i] >= 'a') and (b[i] <= 'f'))
}

// Get the value of a hex-digit.
function as_hex(b: [byte], i: integer) -> integer {
    let bi = b[i]
    if (bi >= 'A') and (bi <= 'F') {
        return ((bi as integer) - 'A') + 10
    }
    if (bi >= 'a') and (bi <= 'f') {
        return ((bi as integer) - 'a') + 10
    }
    return (bi as integer) - '0'
}

// Check if the character is ASCII.
function is_ascii(b: [byte], i: integer) -> boolean {
    return b[i] <= 0x7F
}

// Check if the character at the start of the buffer can be printed unescaped.
function is_printable(b: [byte], i: integer) -> boolean {
    return ((b[i] == 0x0A) or ((b[i] >= 0x20) and (b[i] <= 0x7E)) or ((b[i] == 0xC2) and (b[i + 1] >= 0xA0)) or ((b[i] > 0xC2) and (b[i] < 0xED)) or ((b[i] == 0xED) and (b[i + 1] < 0xA0)) or (b[i] == 0xEE) or ((b[i] == 0xEF) and not ((b[i + 1] == 0xBB) and (b[i + 2] == 0xBF)) and not ((b[i + 1] == 0xBF) and ((b[i + 2] == 0xBE) or (b[i + 2] == 0xBF)))))
}

// Check if the character at the specified position is NUL.
function is_z(b: [byte], i: integer) -> boolean {
    return b[i] == 0x00
}

// Check if the beginning of the buffer is a BOM.
function is_bom(b: [byte], i: integer) -> boolean {
    return (b[0] == 0xEF) and (b[1] == 0xBB) and (b[2] == 0xBF)
}

// Check if the character at the specified position is space.
function is_space(b: [byte], i: integer) -> boolean {
    return b[i] == ' '
}

// Check if the character at the specified position is tab.
function is_tab(b: [byte], i: integer) -> boolean {
    return b[i] == '\t'
}

// Check if the character at the specified position is blank (space or tab).
function is_blank(b: [byte], i: integer) -> boolean {
    return (b[i] == ' ') or (b[i] == '\t')
}

// Check if the character at the specified position is a line break.
function is_break(b: [byte], i: integer) -> boolean {
    return ((b[i] == '\r') or (b[i] == '\n') or ((b[i] == 0xC2) and (b[i + 1] == 0x85)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA8)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA9)))
}

function is_crlf(b: [byte], i: integer) -> boolean {
    return (b[i] == '\r') and (b[i + 1] == '\n')
}

// Check if the character is a line break or NUL.
function is_breakz(b: [byte], i: integer) -> boolean {
    return ((b[i] == '\r') or (b[i] == '\n') or ((b[i] == 0xC2) and (b[i + 1] == 0x85)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA8)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA9)) or (b[i] == 0))
}

// Check if the character is a line break, space, or NUL.
function is_spacez(b: [byte], i: integer) -> boolean {
    return ((b[i] == ' ') or (b[i] == '\r') or (b[i] == '\n') or ((b[i] == 0xC2) and (b[i + 1] == 0x85)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA8)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA9)) or (b[i] == 0))
}

// Check if the character is a line break, space, tab, or NUL.
function is_blankz(b: [byte], i: integer) -> boolean {
    return ((b[i] == ' ') or (b[i] == '\t') or (b[i] == '\r') or (b[i] == '\n') or ((b[i] == 0xC2) and (b[i + 1] == 0x85)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA8)) or ((b[i] == 0xE2) and (b[i + 1] == 0x80) and (b[i + 2] == 0xA9)) or (b[i] == 0))
}

// Determine the width of the character.
function width(b: byte) -> integer {
    if (b & 0x80) == 0x00 {
        return 1
    }
    if (b & 0xE0) == 0xC0 {
        return 2
    }
    if (b & 0xF0) == 0xE0 {
        return 3
    }
    if (b & 0xF8) == 0xF0 {
        return 4
    }
    return 0
}
