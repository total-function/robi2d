# Karl2D Local Changes

> Vendored-library modifications at `vendor/karl2d/`. Re-apply these when syncing to an upstream karl2d — they are not present in upstream.

## set_screen_size — resize swapchain to the platform's physical size (HiDPI)

**File:** `vendor/karl2d/karl2d.odin` (in `set_screen_size`, ~line 421)

**Problem:** `rb.resize_swapchain(width, height)` used the requested **logical** size. On HiDPI platforms the GL surface is sized in **backing (physical)** pixels (`logical × window_scale`, e.g. 1280×720 → 2560×1440 on 2× Retina). Rendering a logical-size viewport into the physical framebuffer drew into only the bottom-left corner.

**Original:**
```odin
rb.resize_swapchain(width, height)
```

**Modified:**
```odin
rb.resize_swapchain(pf.get_screen_width(), pf.get_screen_height())
```

Reads the size back from the platform after `pf.set_screen_size()` has applied the scale factor. The projection matrix is rebuilt on the existing resize paths (`Event_Screen_Resize`, `set_camera`), so no projection change is required here.