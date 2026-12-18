module yaml

// Set the writer error and return false.
function yaml_emitter_set_writer_error(mutable emitter: &Yaml_emitter_t, problem: string) -> boolean {
    emitter.error = YAML_WRITER_ERROR
    emitter.problem = problem
    return false
}

// Flush the output buffer.
function yaml_emitter_flush(mutable emitter: &Yaml_emitter_t) -> boolean {
    if emitter.write_handler == nil {
        panic("write handler not set")
    }
    if emitter.buffer_pos == 0 {
        return true
    }
    {
        let err = emitter.write_handler(emitter, emitter.buffer[..<emitter.buffer_pos])
        if err != nil {
            return yaml_emitter_set_writer_error(emitter, "write error: " + err.error())
        }
    }
    emitter.buffer_pos = 0
    return true
}
