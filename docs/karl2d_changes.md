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
