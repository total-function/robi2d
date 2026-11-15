#+build js
package game

// example_exit is a no-op on web. The browser has no process exit, and a web
// build has no arguments to reject.
example_exit :: proc(code: int) {}
