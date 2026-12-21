// A small static HTTP server for the web smoke check.
//
// The smoke tool spawns a second copy of itself with `web --serve` and serves
// the build directory on loopback. Chrome then loads it like a normal page.
package main

import "core:fmt"
import "core:net"
import "core:os"
import "core:path/filepath"
import "core:strings"

// _web_server_mime_type returns the Content-Type for a served file.
@(private)
_web_server_mime_type :: proc(path: string) -> string {
	extension := filepath.ext(path)
	switch {
	case strings.equal_fold(extension, ".html") || strings.equal_fold(extension, ".htm"):
		return "text/html; charset=utf-8"
	case strings.equal_fold(extension, ".js") || strings.equal_fold(extension, ".mjs"):
		return "text/javascript; charset=utf-8"
	case strings.equal_fold(extension, ".css"):
		return "text/css; charset=utf-8"
	case strings.equal_fold(extension, ".json"):
		return "application/json"
	case strings.equal_fold(extension, ".wasm"):
		return "application/wasm"
	case strings.equal_fold(extension, ".png"):
		return "image/png"
	case strings.equal_fold(extension, ".svg"):
		return "image/svg+xml"
	case strings.equal_fold(extension, ".ico"):
		return "image/x-icon"
	case strings.equal_fold(extension, ".ogg"):
		return "audio/ogg"
	case strings.equal_fold(extension, ".wav"):
		return "audio/wav"
	case strings.equal_fold(extension, ".ttf"):
		return "font/ttf"
	}
	return "application/octet-stream"
}

// _web_server_request_line returns the method and target from an HTTP request.
@(private)
_web_server_request_line :: proc(request: string) -> (method: string, target: string, ok: bool) {
	line := request
	if end := strings.index_byte(line, '\n'); end >= 0 {
		line = line[:end]
	}
	line = strings.trim_space(line)
	first_space := strings.index_byte(line, ' ')
	if first_space <= 0 {
		return "", "", false
	}
	method = line[:first_space]
	rest := strings.trim_left_space(line[first_space + 1:])
	second_space := strings.index_byte(rest, ' ')
	if second_space < 0 {
		return "", "", false
	}
	target = rest[:second_space]
	if method != "GET" && method != "HEAD" {
		return method, target, false
	}
	return method, target, true
}

// _web_server_resolve maps a request target inside root. Any parent directory
// segment is rejected so the server cannot read files outside the build.
@(private)
_web_server_resolve :: proc(
	root: string,
	target: string,
	allocator := context.allocator,
) -> (
	path: string,
	ok: bool,
) {
	if len(target) == 0 || target[0] != '/' {
		return "", false
	}
	if strings.contains(target, "..") || strings.contains(target, "\\") {
		return "", false
	}
	requested := target
	if query := strings.index_byte(requested, '?'); query >= 0 {
		requested = requested[:query]
	}
	relative := requested[1:]
	owned_relative := false
	if relative == "" || strings.has_suffix(relative, "/") {
		relative = strings.concatenate({relative, "index.html"}, allocator)
		owned_relative = true
	}
	joined, join_err := filepath.join({root, relative}, allocator)
	if owned_relative {
		delete(relative, allocator)
	}
	if join_err != nil {
		return "", false
	}
	return joined, true
}

// _web_server_handle_request builds a complete HTTP response for one request.
// The caller owns the response and frees it with the same allocator.
@(private)
_web_server_handle_request :: proc(
	root: string,
	request: string,
	allocator := context.allocator,
) -> string {
	method, target, request_ok := _web_server_request_line(request)
	if !request_ok {
		return _web_server_error_response(
			"405 Method Not Allowed",
			"method not allowed\n",
			allocator,
		)
	}
	path, path_ok := _web_server_resolve(root, target, allocator)
	if !path_ok {
		return _web_server_error_response("404 Not Found", "not found\n", allocator)
	}
	defer delete(path, allocator)

	body, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		return _web_server_error_response("404 Not Found", "not found\n", allocator)
	}
	defer delete(body, allocator)

	content_type := _web_server_mime_type(path)
	builder := strings.builder_make(allocator)
	fmt.sbprintf(
		&builder,
		"HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
		content_type,
		len(body),
	)
	if method == "GET" {
		strings.write_bytes(&builder, body)
	}
	return strings.to_string(builder)
}

// _web_server_error_response builds a short error response.
@(private)
_web_server_error_response :: proc(
	status: string,
	body: string,
	allocator := context.allocator,
) -> string {
	builder := strings.builder_make(allocator)
	fmt.sbprintf(
		&builder,
		"HTTP/1.1 %s\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s",
		status,
		len(body),
		body,
	)
	return strings.to_string(builder)
}

// _web_server_send_all writes every byte to a client socket.
@(private)
_web_server_send_all :: proc(client: net.TCP_Socket, data: []u8) -> bool {
	sent := 0
	for sent < len(data) {
		written, send_err := net.send_tcp(client, data[sent:])
		if send_err != nil || written <= 0 {
			return false
		}
		sent += written
	}
	return true
}

// _web_server_serve listens on loopback and serves files from root until the
// process is stopped by its parent.
@(private)
_web_server_serve :: proc(root: string, port: int) -> int {
	endpoint := net.Endpoint {
		address = net.IP4_Loopback,
		port    = port,
	}
	listener, listen_err := net.listen_tcp(endpoint)
	if listen_err != nil {
		fmt.eprintfln("smoke: web server could not listen on 127.0.0.1:%d: %v", port, listen_err)
		return EXIT_FAIL
	}
	defer net.close(listener)

	for {
		client, _, accept_err := net.accept_tcp(listener)
		if accept_err != nil {
			continue
		}
		request_buf: [8192]u8
		bytes_read, recv_err := net.recv_tcp(client, request_buf[:])
		if recv_err == nil && bytes_read > 0 {
			response := _web_server_handle_request(
				root,
				string(request_buf[:bytes_read]),
				context.allocator,
			)
			body := transmute([]u8)response
			_ = _web_server_send_all(client, body)
			delete(response)
		}
		net.close(client)
	}
	return EXIT_OK
}
