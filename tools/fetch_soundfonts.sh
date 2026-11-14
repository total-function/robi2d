#!/bin/bash
# fetch_soundfonts.sh - Fetch the approved SoundFonts into a local cache.
#
# The approved list is tools/soundfonts.lock. Every file is checked by SHA-256
# before it is used. The bank is never committed: the default cache is
# .tools/soundfonts, which git ignores.
#
# Usage:
#   tools/fetch_soundfonts.sh [--list] [--force] [--dir DIR] [id]
#
#   --list      Print the approved ids, files, licenses, and package hints
#   --force     Fetch again even when the cached file is valid
#   --dir DIR   Cache root. Default: <repo>/.tools/soundfonts
#   id          One approved id. With no id, fetch every approved font
#
# A font is linked from a system soundfont directory when one is installed.
# Otherwise the archive is downloaded, checked, and unpacked.
#
# Requirements: bash, curl, tar, and a SHA-256 tool: sha256sum, shasum, or
# openssl.
set -eu
LC_ALL=C
export LC_ALL

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
lock_file="$script_dir/soundfonts.lock"
licenses_dir="$script_dir/licenses"

out_dir="$repo_root/.tools/soundfonts"
force=0
list_only=0
want_id=""

usage() {
  cat <<'EOF'
usage: tools/fetch_soundfonts.sh [--list] [--force] [--dir DIR] [id]

  --list      Print the approved ids, files, licenses, and package hints
  --force     Fetch again even when the cached file is valid
  --dir DIR   Cache root. Default: <repo>/.tools/soundfonts
  id          One approved id. With no id, fetch every approved font

A font is linked from a system soundfont directory when one is installed.
Otherwise the archive is downloaded, checked, and unpacked.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
  --list)
    list_only=1
    shift
    ;;
  --force)
    force=1
    shift
    ;;
  --dir)
    if [ "$#" -lt 2 ] || [ -z "$2" ]; then
      echo "fetch_soundfonts: --dir needs a value" >&2
      exit 1
    fi
    out_dir="$2"
    shift 2
    ;;
  --dir=*)
    out_dir="${1#--dir=}"
    if [ -z "$out_dir" ]; then
      echo "fetch_soundfonts: --dir needs a value" >&2
      exit 1
    fi
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  --)
    shift
    break
    ;;
  -*)
    echo "fetch_soundfonts: unknown option $1" >&2
    usage >&2
    exit 1
    ;;
  *)
    if [ -n "$want_id" ]; then
      echo "fetch_soundfonts: take one id, not $want_id and $1" >&2
      exit 1
    fi
    want_id="$1"
    shift
    ;;
  esac
done

if [ "$#" -gt 0 ]; then
  if [ -n "$want_id" ] || [ "$#" -gt 1 ]; then
    echo "fetch_soundfonts: take one id" >&2
    exit 1
  fi
  want_id="$1"
fi

# sha256_tool prints the name of the first SHA-256 tool that is installed. The
# order matches tools/doctor.sh: sha256sum, shasum, then openssl. Every tool
# prints "<hex> <separator><file>", so the digest is the first field.
sha256_tool() {
  if command -v sha256sum >/dev/null 2>&1; then
    echo sha256sum
  elif command -v shasum >/dev/null 2>&1; then
    echo shasum
  elif command -v openssl >/dev/null 2>&1; then
    echo openssl
  else
    return 1
  fi
}

# sha256_of prints the SHA-256 of one file. It returns 1 when no hash tool is
# installed and 2 when the chosen tool fails to read the file. The tool output
# is captured and checked, so a failed read is not mistaken for a bad hash.
sha256_of() {
  local tool output
  tool="$(sha256_tool)" || return 1
  case "$tool" in
  sha256sum) output="$(sha256sum "$1" 2>/dev/null)" || return 2 ;;
  shasum) output="$(shasum -a 256 "$1" 2>/dev/null)" || return 2 ;;
  openssl) output="$(openssl dgst -sha256 -r "$1" 2>/dev/null)" || return 2 ;;
  *) return 1 ;;
  esac
  if [ -z "$output" ]; then
    return 2
  fi
  # Every tool prints "<hex> <separator><file>"; keep the first field.
  printf '%s\n' "${output%% *}"
}

require_sha_tool() {
  if ! sha256_tool >/dev/null; then
    echo "fetch_soundfonts: need sha256sum, shasum, or openssl" >&2
    exit 1
  fi
}

require_download_tools() {
  require_sha_tool
  if ! command -v curl >/dev/null 2>&1; then
    echo "fetch_soundfonts: need curl to download a font" >&2
    exit 1
  fi
  if ! command -v tar >/dev/null 2>&1; then
    echo "fetch_soundfonts: need tar to unpack a font" >&2
    exit 1
  fi
}

# system_font_for prints the first installed copy of one file, or nothing.
system_font_for() {
  local file="$1"
  local candidate
  for candidate in \
    "/usr/share/soundfonts/$file" \
    "/usr/share/sounds/sf2/$file" \
    "/usr/local/share/soundfonts/$file"; do
    if [ -f "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  if [ -n "${HOME:-}" ]; then
    candidate="$HOME/.local/share/soundfonts/$file"
    if [ -f "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  fi
  return 1
}

write_license() {
  local license_file="$1"
  local target_dir="$2"
  local source="$licenses_dir/$license_file"
  if [ ! -f "$source" ]; then
    echo "fetch_soundfonts: missing license text $source" >&2
    exit 1
  fi
  cp "$source" "$target_dir/LICENSE"
}

# write_source records where one font came from. The local path is empty for a
# download, so the line is left out.
write_source() {
  local id="$1"
  local file="$2"
  local url="$3"
  local archive_sha="$4"
  local sf2_sha="$5"
  local license="$6"
  local target_dir="$7"
  local local_path="${8:-}"
  {
    printf 'id: %s\n' "$id"
    printf 'file: %s\n' "$file"
    printf 'url: %s\n' "$url"
    printf 'archive_sha256: %s\n' "$archive_sha"
    printf 'sf2_sha256: %s\n' "$sf2_sha"
    printf 'license: %s\n' "$license"
    printf 'fetched: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    if [ -n "$local_path" ]; then
      printf 'local: %s\n' "$local_path"
    fi
  } >"$target_dir/SOURCE"
}

fetch_one() {
  local id="$1"
  local file="$2"
  local url="$3"
  local archive_sha="$4"
  local archive_member="$5"
  local sf2_sha="$6"
  local license="$7"
  local license_file="$8"
  local hint="$9"
  local target_dir="$out_dir/$id"
  local target="$target_dir/$file"
  local actual=""

  require_sha_tool

  if [ -f "$target" ] && [ "$force" -eq 0 ]; then
    if ! actual="$(sha256_of "$target")"; then
      echo "fetch_soundfonts: cannot hash $target; keeping the cached font" >&2
      echo "fetch_soundfonts: check sha256sum, shasum, or openssl" >&2
      exit 1
    fi
    if [ "$actual" = "$sf2_sha" ]; then
      if [ ! -f "$target_dir/LICENSE" ]; then
        write_license "$license_file" "$target_dir"
      fi
      if [ ! -f "$target_dir/SOURCE" ]; then
        write_source "$id" "$file" "$url" "$archive_sha" "$sf2_sha" "$license" "$target_dir"
      fi
      echo "ok: $id $target"
      return 0
    fi
    echo "fetch_soundfonts: $target: hash mismatch, fetching again" >&2
    rm -f "$target"
  fi

  mkdir -p "$target_dir"

  local system_font=""
  if system_font="$(system_font_for "$file")"; then
    ln -sf "$system_font" "$target"
    if ! actual="$(sha256_of "$target")"; then
      rm -f "$target"
      echo "fetch_soundfonts: cannot hash $system_font" >&2
      echo "fetch_soundfonts: check sha256sum, shasum, or openssl" >&2
      exit 1
    fi
    if [ "$actual" != "$sf2_sha" ]; then
      rm -f "$target"
      echo "fetch_soundfonts: $system_font: sha256 mismatch" >&2
      echo "fetch_soundfonts: expected $sf2_sha" >&2
      echo "fetch_soundfonts: actual   $actual" >&2
      exit 1
    fi
    write_license "$license_file" "$target_dir"
    write_source \
      "$id" "$file" "$url" "$archive_sha" "$sf2_sha" "$license" "$target_dir" "$system_font"
    echo "ok: $id $target"
    return 0
  fi

  require_download_tools

  local downloads_dir="$out_dir/downloads"
  local archive="$downloads_dir/$id.tar.gz"
  local partial="$downloads_dir/$id.tar.gz.part"
  mkdir -p "$downloads_dir"

  local archive_cached=0
  if [ -f "$archive" ]; then
    if ! actual="$(sha256_of "$archive")"; then
      echo "fetch_soundfonts: cannot hash $archive; keeping the cached archive" >&2
      echo "fetch_soundfonts: check sha256sum, shasum, or openssl" >&2
      exit 1
    fi
    if [ "$actual" = "$archive_sha" ]; then
      archive_cached=1
      echo "archive: $archive (cached)"
    fi
  fi

  if [ "$archive_cached" -eq 0 ]; then
    rm -f "$partial"
    echo "download: $url"
    if ! curl -fL --retry 3 --connect-timeout 30 --output "$partial" "$url"; then
      rm -f "$partial"
      echo "fetch_soundfonts: download failed for $id" >&2
      echo "fetch_soundfonts: package hint: $hint" >&2
      exit 1
    fi
    if ! actual="$(sha256_of "$partial")"; then
      rm -f "$partial"
      echo "fetch_soundfonts: cannot hash the download for $id" >&2
      echo "fetch_soundfonts: check sha256sum, shasum, or openssl" >&2
      exit 1
    fi
    if [ "$actual" != "$archive_sha" ]; then
      rm -f "$partial"
      echo "fetch_soundfonts: $id: archive sha256 mismatch" >&2
      echo "fetch_soundfonts: expected $archive_sha" >&2
      echo "fetch_soundfonts: actual   $actual" >&2
      exit 1
    fi
    mv "$partial" "$archive"
  fi

  local unpacked="$target_dir/.$file.part"
  rm -f "$unpacked"
  if ! tar -xzf "$archive" -O "$archive_member" >"$unpacked"; then
    rm -f "$unpacked"
    echo "fetch_soundfonts: cannot extract $archive_member from $archive" >&2
    exit 1
  fi
  if ! actual="$(sha256_of "$unpacked")"; then
    rm -f "$unpacked"
    echo "fetch_soundfonts: cannot hash the unpacked $file for $id" >&2
    echo "fetch_soundfonts: check sha256sum, shasum, or openssl" >&2
    exit 1
  fi
  if [ "$actual" != "$sf2_sha" ]; then
    rm -f "$unpacked" "$target"
    echo "fetch_soundfonts: $id: $file sha256 mismatch" >&2
    echo "fetch_soundfonts: expected $sf2_sha" >&2
    echo "fetch_soundfonts: actual   $actual" >&2
    exit 1
  fi
  mv "$unpacked" "$target"
  chmod 644 "$target"
  write_license "$license_file" "$target_dir"
  write_source "$id" "$file" "$url" "$archive_sha" "$sf2_sha" "$license" "$target_dir"
  echo "ok: $id $target"
}

found=0
while IFS=$'\t' read -r id file url archive_sha archive_member sf2_sha license license_file hint ||
  [ -n "${id:-}" ]; do
  case "$id" in
  "" | "#"*)
    continue
    ;;
  esac
  if [ -z "${hint:-}" ]; then
    echo "fetch_soundfonts: $lock_file: $id needs nine tab-separated fields" >&2
    exit 1
  fi
  if [ -n "$want_id" ] && [ "$want_id" != "$id" ]; then
    continue
  fi
  if [ "$list_only" -eq 1 ]; then
    printf '%s\t%s\t%s\t%s\n' "$id" "$file" "$license" "$hint"
    found=1
    continue
  fi
  fetch_one "$id" "$file" "$url" "$archive_sha" "$archive_member" "$sf2_sha" "$license" \
    "$license_file" "$hint"
  found=1
done <"$lock_file"

if [ "$found" -eq 0 ]; then
  if [ -n "$want_id" ]; then
    echo "fetch_soundfonts: unknown id $want_id; run --list to see the approved ids" >&2
  else
    echo "fetch_soundfonts: no fonts in $lock_file" >&2
  fi
  exit 1
fi
