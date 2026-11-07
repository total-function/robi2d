#+build !js
package engine

@(private)
_screenshot_process_args :: proc() -> []string {
	return process_args()
}
