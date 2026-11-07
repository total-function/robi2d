#+build js
package engine

// process_args returns nil on web. The browser has no process command line.
process_args :: proc() -> []string {
	return nil
}
