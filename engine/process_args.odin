#+build !js
package engine

import "core:os"

// process_args returns the process command line. Web builds return nil because
// core:os is not available there.
process_args :: proc() -> []string {
	return os.args
}
