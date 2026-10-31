# Karl2D Vendored Sources

`vendor/karl2d/` holds the sources of the karl2d `beta-4` tag. `tools/sync_vendor.sh`
downloads the tag archive and extracts it, so `vendor/` never gets a nested `.git`
directory. To move to another tag, run:

```
KARL2D_TAG=beta-5 ./tools/sync_vendor.sh
```

## Local changes

None. Both patches below were needed for the older `karl2d-jam-hotfix-1` sources.
`beta-4` fixes them upstream, so do not re-apply them.

- `set_screen_size` now sizes the swapchain from the physical screen size
  (`pf.get_screen_width(s.pf_state)`), so the HiDPI patch is gone.
- X11 `x11_get_window_scale` returns `s.window_scale` instead of a hardcoded `1`.

If a new local change becomes necessary, keep it small and record it here.

## What karl2d does not expose

- **Clipboard.** There is no clipboard API, so `ui_set_clipboard` takes
  callbacks and the engine ships no backend. The SDL3 input backend (Phase 4)
  supplies one on desktop. The web build stays on karl2d and has no native
  clipboard yet.
- **Decode error causes.** `load_*_from_file` returns `(value, bool)` and logs
  the reason. The engine reports what it can check itself: a missing file, an
  unreadable file, out-of-memory at read time, and invalid data.
