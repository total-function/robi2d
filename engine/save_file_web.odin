#+build js
package engine

import "base:runtime"
import "core:encoding/base64"
import "core:strings"
import "core:sys/wasm/js"

// WEB_SAVE_BRIDGE_ID is the hidden DOM element that passes strings between Odin
// and the browser storage calls.
@(private = "file")
WEB_SAVE_BRIDGE_ID :: "robi2d-save-bridge"

// WEB_SAVE_KEY_PREFIX keeps this engine's keys apart from other data on the
// same origin.
@(private = "file")
WEB_SAVE_KEY_PREFIX :: "robi2d:"

// save_write_file encodes the value and stores it in browser localStorage.
// Keys are WEB_SAVE_KEY_PREFIX followed by `path`. The bytes are freed before
// returning, so the caller keeps nothing.
save_write_file :: proc(
	path: string,
	data: $T,
	version: u32,
	allocator := context.allocator,
) -> (
	err: Save_Error,
) {
	bytes, encode_error := save_encode(data, version, allocator)
	if !save_error_ok(encode_error) {
		encode_error.path = path
		return encode_error
	}
	defer delete(bytes, allocator)

	encoded, base64_error := base64.encode(bytes, allocator = allocator)
	if base64_error != nil {
		return Save_Error{kind = .Out_Of_Memory, path = path}
	}
	defer delete(encoded, allocator)

	return _web_save_write(path, encoded)
}

// save_read_file reads and decodes the value stored under `path`. A missing key
// returns Not_Found and leaves `dst` at the zero value. The read buffer is freed
// before returning.
save_read_file :: proc(
	path: string,
	dst: ^$T,
	current_version: u32,
	allocator := context.allocator,
) -> (
	saved_version: u32,
	err: Save_Error,
) {
	assert(dst != nil, "save_read_file: dst is nil")
	dst^ = {}

	encoded, storage_error := _web_save_read(path, allocator)
	if !save_error_ok(storage_error) {
		return 0, storage_error
	}
	defer delete(encoded, allocator)

	bytes, base64_error := base64.decode(string(encoded), allocator = allocator)
	if base64_error != nil {
		return 0, Save_Error{kind = .Invalid_Data, path = path}
	}
	defer delete(bytes, allocator)

	decode_version, decode_error := save_decode(bytes, dst, current_version, allocator)
	if !save_error_ok(decode_error) {
		decode_error.path = path
		return decode_version, decode_error
	}
	return decode_version, {}
}

@(private)
_web_save_ensure_bridge :: proc() {
	js.evaluate(
		"(function() {" +
		"if (document.getElementById('" +
		WEB_SAVE_BRIDGE_ID +
		"')) { return; }" +
		"var bridge = document.createElement('div');" +
		"bridge.id = '" +
		WEB_SAVE_BRIDGE_ID +
		"';" +
		"bridge.style.display = 'none';" +
		"(document.body || document.documentElement).appendChild(bridge);" +
		"})();",
	)
}

@(private)
_web_save_write :: proc(path: string, value: string) -> Save_Error {
	_web_save_ensure_bridge()

	js.set_element_key_string(WEB_SAVE_BRIDGE_ID, "_key", path)
	js.set_element_key_string(WEB_SAVE_BRIDGE_ID, "_data", value)
	defer {
		js.set_element_key_string(WEB_SAVE_BRIDGE_ID, "_key", "")
		js.set_element_key_string(WEB_SAVE_BRIDGE_ID, "_data", "")
	}

	js.evaluate(
		"(function() {" +
		"var bridge = document.getElementById('" +
		WEB_SAVE_BRIDGE_ID +
		"');" +
		"try {" +
		"localStorage.setItem('" +
		WEB_SAVE_KEY_PREFIX +
		"' + bridge._key, bridge._data);" +
		"bridge._status = 'ok';" +
		"} catch (error) {" +
		"bridge._status = 'error:' + (error && error.name ? error.name : 'unknown');" +
		"}" +
		"})();",
	)

	status_buf: [128]u8
	status := js.get_element_key_string(WEB_SAVE_BRIDGE_ID, "_status", status_buf[:])
	if status != "ok" {
		return Save_Error{kind = .Write_Failed, path = path}
	}
	return {}
}

@(private)
_web_save_read :: proc(path: string, allocator: runtime.Allocator) -> ([]byte, Save_Error) {
	_web_save_ensure_bridge()

	js.set_element_key_string(WEB_SAVE_BRIDGE_ID, "_key", path)
	defer {
		js.set_element_key_string(WEB_SAVE_BRIDGE_ID, "_key", "")
		js.set_element_key_string(WEB_SAVE_BRIDGE_ID, "_data", "")
	}

	js.evaluate(
		"(function() {" +
		"var bridge = document.getElementById('" +
		WEB_SAVE_BRIDGE_ID +
		"');" +
		"try {" +
		"var value = localStorage.getItem('" +
		WEB_SAVE_KEY_PREFIX +
		"' + bridge._key);" +
		"if (value === null) {" +
		"bridge._data = '';" +
		"bridge._status = 'missing';" +
		"} else {" +
		"bridge._data = value;" +
		"bridge._status = 'ok';" +
		"}" +
		"} catch (error) {" +
		"bridge._data = '';" +
		"bridge._status = 'error:' + (error && error.name ? error.name : 'unknown');" +
		"}" +
		"})();",
	)

	status_buf: [128]u8
	status := js.get_element_key_string(WEB_SAVE_BRIDGE_ID, "_status", status_buf[:])
	if status == "missing" {
		return nil, Save_Error{kind = .Not_Found, path = path}
	}
	if strings.has_prefix(status, "error:") || status != "ok" {
		return nil, Save_Error{kind = .Read_Failed, path = path}
	}

	length := js.get_element_key_string_length(WEB_SAVE_BRIDGE_ID, "_data")
	if length <= 0 {
		return nil, Save_Error{kind = .Invalid_Data, path = path}
	}

	buffer, alloc_error := make([]u8, length, allocator)
	if alloc_error != nil {
		return nil, Save_Error{kind = .Out_Of_Memory, path = path}
	}
	text := js.get_element_key_string(WEB_SAVE_BRIDGE_ID, "_data", buffer)
	if len(text) != length {
		delete(buffer, allocator)
		return nil, Save_Error{kind = .Invalid_Data, path = path}
	}
	return buffer, {}
}
