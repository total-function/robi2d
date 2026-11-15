package assetlib

import "base:runtime"
import "core:crypto/sha2"
import "core:encoding/hex"
import "core:encoding/json"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

// Manifest_Asset is one entry in a manifest file.
//
// path is relative to the manifest root. kind is the JSON "type" field. sha256
// is optional and empty when the manifest has no hash for the file. fields
// holds every other JSON field, such as width, sample_rate, or peak. The asset
// owns its strings, the fields map, and every key and value in that map.
//
// path, type, and sha256 are reserved. manifest_parse never puts them in
// fields, and manifest_marshal skips them there so a caller cannot replace the
// required values.
Manifest_Asset :: struct {
	path:   string,
	kind:   string,
	sha256: string,
	fields: map[string]json.Value,
}

// Manifest_Soundfont names the SoundFont a pack's music was rendered with.
//
// name and sha256 are required when the manifest has a soundfont object. name is
// the font file base name. sha256 is 64 lowercase hex characters. license is an
// optional label such as "MIT". The manifest owns every string.
Manifest_Soundfont :: struct {
	name:    string,
	sha256:  string,
	license: string,
}

// Manifest is an asset pack manifest with the same shape as
// assets/examples/pack/manifest.json.
//
// Every field is optional when parsing. A missing field keeps its zero value,
// so a missing assets field is an empty asset list and a missing palette leaves
// an empty path. A field that is present must have the declared type: version
// is a JSON number, root and palette are strings, assets is an array, and
// soundfont is an object. A JSON null is not a missing field.
Manifest :: struct {
	version:   int,
	root:      string,
	palette:   string,
	soundfont: Manifest_Soundfont,
	assets:    []Manifest_Asset,
}

// Manifest_Error names a recoverable manifest failure.
Manifest_Error :: enum {
	None,
	Read_Failed,
	Invalid_JSON,
	Missing_Field,
	Invalid_Field,
	Allocation_Failed,
	Write_Failed,
	Marshal_Failed,
}

// manifest_error_string returns a short message for a manifest error. When err
// is .Invalid_Field, the field name from manifest_parse's error_field output
// tells which field is wrong.
manifest_error_string :: proc(err: Manifest_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Read_Failed:
		return "file read failed"
	case .Invalid_JSON:
		return "invalid JSON"
	case .Missing_Field:
		return "manifest field is missing"
	case .Invalid_Field:
		return "manifest field has the wrong type or value"
	case .Allocation_Failed:
		return "allocation failed"
	case .Write_Failed:
		return "file write failed"
	case .Marshal_Failed:
		return "JSON build failed"
	}
	return "unknown manifest error"
}

// manifest_load reads and parses a manifest file.
//
// The result is zero when err is not .None. Free a successful result with
// manifest_destroy, using the same allocator.
manifest_load :: proc(
	path: string,
	allocator := context.allocator,
) -> (
	manifest: Manifest,
	err: Manifest_Error,
) {
	data, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		return {}, .Read_Failed
	}
	defer delete(data, allocator)
	return manifest_parse(data, allocator)
}

// manifest_parse parses manifest JSON bytes.
//
// The result is zero when err is not .None. A zero result needs no cleanup.
// Free a successful result with manifest_destroy, using the same allocator.
//
// When err is .Invalid_Field, error_field, if not nil, receives the name of the
// rejected top-level field. It receives "" on success and when the rejected
// field is nested inside an asset.
manifest_parse :: proc(
	data: []byte,
	allocator := context.allocator,
	error_field: ^string = nil,
) -> (
	manifest: Manifest,
	err: Manifest_Error,
) {
	if error_field != nil {
		error_field^ = ""
	}

	// A top-level null unmarshals into a zero map without an error, so reject
	// it before decoding. An empty object also gives a nil map, so the check
	// cannot use the map value alone.
	if _manifest_is_null_root(data) {
		return {}, .Invalid_JSON
	}

	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		return {}, .Invalid_JSON
	}

	parsed: Manifest
	defer if err != .None {
		manifest_destroy(&parsed, allocator)
	}

	if value, found := fields["version"]; found {
		version, version_ok := _manifest_version(value)
		if !version_ok {
			err = _manifest_invalid_field(error_field, "version")
			return {}, err
		}
		parsed.version = version
	}

	root := ""
	if value, found := fields["root"]; found {
		text, text_ok := value.(json.String)
		if !text_ok {
			err = _manifest_invalid_field(error_field, "root")
			return {}, err
		}
		root = string(text)
	}
	parsed.root, err = _manifest_clone(root, allocator)
	if err != .None {
		return {}, err
	}

	palette := ""
	if value, found := fields["palette"]; found {
		text, text_ok := value.(json.String)
		if !text_ok {
			err = _manifest_invalid_field(error_field, "palette")
			return {}, err
		}
		palette = string(text)
	}
	parsed.palette, err = _manifest_clone(palette, allocator)
	if err != .None {
		return {}, err
	}

	if value, found := fields["soundfont"]; found {
		object, object_ok := value.(json.Object)
		if !object_ok {
			err = _manifest_invalid_field(error_field, "soundfont")
			return {}, err
		}
		for key in object {
			if key != "name" && key != "sha256" && key != "license" {
				err = _manifest_invalid_field(error_field, "soundfont")
				return {}, err
			}
		}

		name_value, name_found := object["name"]
		if !name_found {
			if error_field != nil {
				error_field^ = "soundfont"
			}
			err = .Missing_Field
			return {}, err
		}
		name, name_ok := name_value.(json.String)
		if !name_ok || name == "" {
			err = _manifest_invalid_field(error_field, "soundfont")
			return {}, err
		}
		parsed.soundfont.name, err = _manifest_clone(string(name), allocator)
		if err != .None {
			return {}, err
		}

		hash_value, hash_found := object["sha256"]
		if !hash_found {
			if error_field != nil {
				error_field^ = "soundfont"
			}
			err = .Missing_Field
			return {}, err
		}
		hash, hash_ok := hash_value.(json.String)
		if !hash_ok || !_manifest_is_sha256(string(hash)) {
			err = _manifest_invalid_field(error_field, "soundfont")
			return {}, err
		}
		parsed.soundfont.sha256, err = _manifest_clone(string(hash), allocator)
		if err != .None {
			return {}, err
		}

		if license_value, license_found := object["license"]; license_found {
			license, license_ok := license_value.(json.String)
			if !license_ok {
				err = _manifest_invalid_field(error_field, "soundfont")
				return {}, err
			}
			parsed.soundfont.license, err = _manifest_clone(string(license), allocator)
			if err != .None {
				return {}, err
			}
		}
	}

	assets: json.Array
	if value, found := fields["assets"]; found {
		parsed_assets, assets_ok := value.(json.Array)
		if !assets_ok {
			err = _manifest_invalid_field(error_field, "assets")
			return {}, err
		}
		assets = parsed_assets
	}

	asset_list, assets_err := make([]Manifest_Asset, len(assets), allocator)
	if assets_err != nil {
		err = .Allocation_Failed
		return {}, err
	}
	parsed.assets = asset_list
	for element, index in assets {
		record, record_ok := element.(json.Object)
		if !record_ok {
			err = .Invalid_JSON
			return {}, err
		}
		asset := &parsed.assets[index]

		path_value, path_found := record["path"]
		if !path_found {
			err = .Missing_Field
			return {}, err
		}
		path, path_ok := path_value.(string)
		if !path_ok || path == "" {
			err = .Invalid_Field
			return {}, err
		}
		asset.path, err = _manifest_clone(path, allocator)
		if err != .None {
			return {}, err
		}

		kind_value, kind_found := record["type"]
		if !kind_found {
			err = .Missing_Field
			return {}, err
		}
		kind, kind_ok := kind_value.(string)
		if !kind_ok || kind == "" {
			err = .Invalid_Field
			return {}, err
		}
		asset.kind, err = _manifest_clone(kind, allocator)
		if err != .None {
			return {}, err
		}

		if hash_value, hash_found := record["sha256"]; hash_found {
			hash, hash_ok := hash_value.(string)
			if !hash_ok {
				err = .Invalid_Field
				return {}, err
			}
			asset.sha256, err = _manifest_clone(hash, allocator)
			if err != .None {
				return {}, err
			}
		}

		extra_count := len(record) - 2
		if _, hash_found := record["sha256"]; hash_found {
			extra_count -= 1
		}
		if extra_count > 0 {
			fields_map, fields_err := make(map[string]json.Value, extra_count, allocator)
			if fields_err != nil {
				err = .Allocation_Failed
				return {}, err
			}
			asset.fields = fields_map
		}
		for key, value in record {
			if key == "path" || key == "type" || key == "sha256" {
				continue
			}
			cloned_key, clone_err := _manifest_clone(key, allocator)
			if clone_err != .None {
				err = clone_err
				return {}, err
			}
			asset.fields[cloned_key] = json.clone_value(value, allocator)
		}
	}

	manifest = parsed
	return manifest, .None
}

// manifest_marshal returns manifest JSON bytes with a trailing newline.
//
// Assets are sorted by path. Object keys are sorted, and the layout is stable
// across runs. The caller owns the result. The reserved fields path, type, and
// sha256 always come from the Manifest_Asset fields, never from fields.
manifest_marshal :: proc(
	manifest: ^Manifest,
	allocator := context.allocator,
) -> (
	data: []byte,
	err: Manifest_Error,
) {
	root, root_err := make(map[string]json.Value, 5, allocator)
	if root_err != nil {
		return nil, .Allocation_Failed
	}
	defer delete(root)
	soundfont_document: map[string]json.Value
	defer if soundfont_document != nil {
		delete(soundfont_document)
	}

	asset_objects, asset_objects_err := make(
		[]map[string]json.Value,
		len(manifest.assets),
		allocator,
	)
	if asset_objects_err != nil {
		return nil, .Allocation_Failed
	}
	defer {
		for object in asset_objects {
			delete(object)
		}
		delete(asset_objects, allocator)
	}

	assets_array, array_err := make(
		[dynamic]json.Value,
		len(manifest.assets),
		len(manifest.assets),
		allocator,
	)
	if array_err != nil {
		return nil, .Allocation_Failed
	}
	defer delete(assets_array)

	order, order_err := make([]^Manifest_Asset, len(manifest.assets), context.temp_allocator)
	if order_err != nil {
		return nil, .Allocation_Failed
	}
	defer delete(order, context.temp_allocator)
	for index in 0 ..< len(manifest.assets) {
		order[index] = &manifest.assets[index]
	}
	slice.stable_sort_by(order, proc(a, b: ^Manifest_Asset) -> bool {
		return a.path < b.path
	})

	for asset, index in order {
		field_count := 2 + len(asset.fields)
		if asset.sha256 != "" {
			field_count += 1
		}
		object, object_err := make(map[string]json.Value, field_count, allocator)
		if object_err != nil {
			return nil, .Allocation_Failed
		}
		for key, value in asset.fields {
			if key == "path" || key == "type" || key == "sha256" {
				continue
			}
			object[key] = value
		}
		object["path"] = json.String(asset.path)
		object["type"] = json.String(asset.kind)
		if asset.sha256 != "" {
			object["sha256"] = json.String(asset.sha256)
		}
		// A map can move its data while it grows, so store the final header
		// after every insert. Cleanup then frees the map that json.Object uses.
		asset_objects[index] = object
		assets_array[index] = json.Object(object)
	}

	root["version"] = json.Integer(manifest.version)
	root["root"] = json.String(manifest.root)
	root["palette"] = json.String(manifest.palette)
	if manifest.soundfont.name != "" {
		created_soundfont, soundfont_err := make(map[string]json.Value, 3, allocator)
		if soundfont_err != nil {
			return nil, .Allocation_Failed
		}
		soundfont_document = created_soundfont
		soundfont_document["name"] = json.String(manifest.soundfont.name)
		soundfont_document["sha256"] = json.String(manifest.soundfont.sha256)
		if manifest.soundfont.license != "" {
			soundfont_document["license"] = json.String(manifest.soundfont.license)
		}
		root["soundfont"] = json.Object(soundfont_document)
	}
	root["assets"] = json.Array(assets_array)

	options := json.Marshal_Options {
		spec             = .JSON,
		pretty           = true,
		use_spaces       = true,
		spaces           = 2,
		sort_maps_by_key = true,
	}
	encoded, marshal_err := json.marshal(root, options, allocator)
	if marshal_err != nil {
		return nil, .Marshal_Failed
	}
	with_newline, newline_err := make([]u8, len(encoded) + 1, allocator)
	if newline_err != nil {
		delete(encoded, allocator)
		return nil, .Allocation_Failed
	}
	copy(with_newline, encoded)
	with_newline[len(encoded)] = '\n'
	delete(encoded, allocator)
	return with_newline, .None
}

// manifest_write_file writes a manifest with deterministic JSON formatting.
manifest_write_file :: proc(
	path: string,
	manifest: ^Manifest,
	allocator := context.allocator,
) -> (
	ok: bool,
	err: Manifest_Error,
) {
	data, marshal_err := manifest_marshal(manifest, allocator)
	if marshal_err != .None {
		return false, marshal_err
	}
	defer delete(data, allocator)

	write_err := os.write_entire_file(path, data)
	if write_err != nil {
		return false, .Write_Failed
	}
	return true, .None
}

// manifest_destroy frees every field owned by a manifest.
manifest_destroy :: proc(manifest: ^Manifest, allocator := context.allocator) {
	if manifest == nil {
		return
	}
	for &asset in manifest.assets {
		delete(asset.path, allocator)
		delete(asset.kind, allocator)
		delete(asset.sha256, allocator)
		if asset.fields != nil {
			json.destroy_value(json.Object(asset.fields), allocator)
		}
	}
	delete(manifest.assets, allocator)
	delete(manifest.root, allocator)
	delete(manifest.palette, allocator)
	delete(manifest.soundfont.name, allocator)
	delete(manifest.soundfont.sha256, allocator)
	delete(manifest.soundfont.license, allocator)
	manifest^ = {}
}

// manifest_sha256_file returns the lowercase hex SHA-256 digest of a file.
//
// The file is read with the temporary allocator. The digest uses allocator,
// and the caller owns it and frees it with that same allocator.
manifest_sha256_file :: proc(
	path: string,
	allocator := context.allocator,
) -> (
	digest: string,
	err: Manifest_Error,
) {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if read_err != nil {
		return "", .Read_Failed
	}
	defer delete(data, context.temp_allocator)

	ctx: sha2.Context_256
	sha2.init_256(&ctx)
	sha2.update(&ctx, data)
	sum: [sha2.DIGEST_SIZE_256]u8
	sha2.final(&ctx, sum[:])

	encoded, encode_err := hex.encode(sum[:], allocator)
	if encode_err != nil {
		return "", .Allocation_Failed
	}
	defer delete(encoded, allocator)

	result, clone_err := strings.clone_from_bytes(encoded, allocator)
	if clone_err != nil {
		return "", .Allocation_Failed
	}
	return result, .None
}

// manifest_check_directory compares a manifest with a directory in both
// directions.
//
// directory may be relative or absolute. Every listed asset must exist. Every
// regular file under directory must be listed. An asset with a sha256 field
// must match the file content. Pass the manifest file name and any other
// unlisted pack-root-relative path in ignored.
manifest_check_directory :: proc(
	manifest: ^Manifest,
	directory: string,
	ignored: []string = nil,
	allocator := context.allocator,
) -> (
	report: Report,
) {
	report = report_init(allocator)

	absolute_directory, absolute_err := os.get_absolute_path(directory, context.temp_allocator)
	if absolute_err != nil {
		report_add_error(&report, directory, "path", "cannot resolve the asset directory")
		return report
	}

	listed, listed_err := make(map[string]bool, len(manifest.assets), context.temp_allocator)
	if listed_err != nil {
		report_add_error(&report, "", "", "cannot allocate the manifest path set")
		return report
	}
	defer delete(listed)

	for asset in manifest.assets {
		if asset.path == "" {
			report_add_error(&report, "", "path", "asset entry has an empty path")
			continue
		}
		if listed[asset.path] {
			report_add_error(&report, asset.path, "path", "asset path is listed more than once")
			continue
		}
		listed[asset.path] = true

		full_path, join_err := os.join_path(
			{absolute_directory, asset.path},
			context.temp_allocator,
		)
		if join_err != nil {
			report_add_error(&report, asset.path, "path", "cannot build the asset path")
			continue
		}
		if !os.is_file(full_path) {
			report_add_error(
				&report,
				asset.path,
				"path",
				"asset is listed but missing from the directory",
				report_value("present"),
				report_value("missing"),
			)
			continue
		}
		if asset.sha256 == "" {
			continue
		}
		digest, hash_err := manifest_sha256_file(full_path, context.temp_allocator)
		if hash_err != .None {
			report_add_error(&report, asset.path, "sha256", "cannot hash the asset file")
			continue
		}
		if digest != asset.sha256 {
			report_add_error(
				&report,
				asset.path,
				"sha256",
				"asset hash does not match the manifest",
				report_value(asset.sha256),
				report_value(digest),
			)
		}
	}

	walker := os.walker_create(absolute_directory)
	defer os.walker_destroy(&walker)
	for info in os.walker_walk(&walker) {
		// A failed directory open yields zero File_Info. Skip it here and report
		// the walker error once after the loop.
		if info.fullpath == "" {
			continue
		}
		if info.type == .Directory {
			continue
		}
		relative, relative_err := os.get_relative_path(
			absolute_directory,
			info.fullpath,
			context.temp_allocator,
		)
		if relative_err != nil {
			report_add_error(&report, info.fullpath, "", "cannot build a relative path")
			continue
		}
		relative, _ = strings.replace_all(relative, "\\", "/", context.temp_allocator)
		if _manifest_path_ignored(relative, ignored) {
			continue
		}
		if !listed[relative] {
			report_add_error(
				&report,
				relative,
				"",
				"file is present but not listed in the manifest",
				report_value("listed"),
				report_value("unlisted"),
			)
		}
	}
	if error_path, walk_err := os.walker_error(&walker); walk_err != nil {
		report_add_error(&report, error_path, "", "cannot walk the asset directory")
	}

	return report
}

@(private)
_manifest_version :: proc(value: json.Value) -> (version: int, ok: bool) {
	switch variant in value {
	case json.Integer:
		return int(variant), true
	case json.Float:
		// JSON has no integer type, so a whole number such as 1.0 is a valid
		// version. A fractional number is not.
		integral, fraction := math.modf(f64(variant))
		if fraction != 0 || integral < -9.0e18 || integral > 9.0e18 {
			return 0, false
		}
		return int(integral), true
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	return 0, false
}

@(private)
_manifest_invalid_field :: proc(error_field: ^string, field: string) -> Manifest_Error {
	if error_field != nil {
		error_field^ = field
	}
	return .Invalid_Field
}

@(private)
_manifest_clone :: proc(
	text: string,
	allocator: runtime.Allocator,
) -> (
	cloned: string,
	err: Manifest_Error,
) {
	result, clone_err := strings.clone(text, allocator)
	if clone_err != nil {
		return "", .Allocation_Failed
	}
	return result, .None
}

@(private)
_manifest_is_sha256 :: proc(text: string) -> bool {
	if len(text) != 64 {
		return false
	}
	for index in 0 ..< len(text) {
		byte := text[index]
		if (byte < '0' || byte > '9') && (byte < 'a' || byte > 'f') {
			return false
		}
	}
	return true
}

@(private)
_manifest_is_null_root :: proc(data: []byte) -> bool {
	for byte in data {
		switch byte {
		case ' ', '\t', '\r', '\n':
			continue
		case:
			// A JSON document that starts with "null" unmarshals into the zero
			// struct without an error, so reject it here.
			return byte == 'n'
		}
	}
	return false
}

@(private)
_manifest_path_ignored :: proc(path: string, ignored: []string) -> bool {
	for entry in ignored {
		if path == entry {
			return true
		}
	}
	return false
}
