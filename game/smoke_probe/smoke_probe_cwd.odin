#+build !js
package smoke_probe

import "core:os"

// smoke_probe_cwd_get returns the process working directory through the temp
// allocator.
smoke_probe_cwd_get :: proc() -> (string, os.Error) {
	return os.getwd(context.temp_allocator)
}
