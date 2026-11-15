#+build js
package game

// A web build has no process arguments and no file system. A scripted run
// cannot start there, so there is no scenario to read and no trace to write.

example_play_write_trace :: proc() {}

@(private)
example_play_open_trace :: proc() {}

@(private)
example_play_load_scenario :: proc(path: string) {}

@(private)
example_play_load_script :: proc(path: string) {}
