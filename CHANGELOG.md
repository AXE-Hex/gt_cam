# Changelog

All notable changes to GT CAM (`gt_cam`) are documented in this file.

## [0.1.0] - 2026-12-23

### Changed
- **Seamless In-View Camera Switching:** Added compact top-center searchable camera selector dropdown (`TAB` activates cursor and suspends camera rotation/zoom) supporting instant authorized switching across floors and zones without exiting viewing mode.
- **Centralized Media Infrastructure (No Internal Gallery):** Removed the internal `Media` gallery/preview UI (`web/js/media.js` and `#media-preview-root`) while keeping GT CAM as the authoritative capture, storage, organizational ownership, and retrieval backend for external resources (`gt_police`, `gt_laptop`, etc.).
- **Organizational Ownership & Background Processing:** Added `owner_job`, `processing_error`, and `completed_at` columns non-destructively, strict organizational isolation, decoupled background screenshot persistence with server-pushed completion notifications even after leaving the camera/GT CAM, and expanded cross-resource exports (`GetJobMedia`, `GetMyMedia`, `GetPlayerMedia`, `GetMediaContent`, `GetMediaCount`, `GetMediaStatistics`, `DeleteMedia`).
- **Editable Rotation Range & Contextual Help:** Added `[ 90° ] [ 180° ]` horizontal rotation range selector showing model defaults and manual override status, plus reusable `?` contextual help popovers (`web/js/help.js`) beside every lens calibration field.

### Added
- **Camera Clipping Fix & Lens Clearance:** Added forward-vector displacement (`Origin = World Lens Position + Normalized Forward * Lens Clearance`, clamped `0.05m`–`0.35m`) recomputed dynamically during rotation, non-destructive `lens_clearance` column migration, `SetCamNearClip(cam, 0.05)` safeguard, and editable Lens Clearance in the calibration panel.
- **Refined Viewing HUD:** Added server-authoritative live real-world date/time clock, `LIVE` / pulsing `REC HH:MM:SS` indicator, compact keycap bottom control bar (`WASD`, `Wheel`, `R`, `C`, `F6`, `F7`, `H`, `ESC`), and toggleable HUD visibility (`H`).
- **Media Capture & Library:** Integrated optional `screencapture` v0.18.1 backend for real game-view screenshots (`F6`, WebP/JPG/PNG) and experimental WebM/VP9 video recording (`F7`, video-only, max 5 min), persistent `gt_cam_media` metadata table (`002_media.sql`), local server storage adapter (`gt_cam/media_data`), media-specific ACE capabilities, 7 server exports, 5 client exports, 6 media events, and an in-game Media Library browser with inline preview/playback, rename, and delete modals.

### Fixed
- **Rate Limiting (`FIX-001`):** Replaced single global `'rpc'` cooldown with per-player, per-category token-bucket rate limits (`read`, `registry`, `write`, `zone`, `floor`, `scan`, `view`), eliminated nested handler rate-limit checks, fixed first-request small-timer edge case, stopped echoing `NET_CLIENT_REFRESH` back to the initiating client, and added in-flight read coalescing, debounced client refreshes, and short-TTL registry metadata caching.
- **External JavaScript Dialogs (`FIX-002`):** Removed all native `confirm()` calls and replaced them with a reusable internal NUI modal dialog system (`web/js/dialogs.js`) and toast notification stack (`web/js/notifications.js`) styled in the GT CAM dark theme with Escape-key priority handling and double-submit protection.

### Added
- Initial production-ready architecture for `gt_cam` with Qbox (`qbx_core`) and QBCore (`qb-core`) framework adapters.
- Mandatory `oxmysql` persistence with normalized relational schema (`database/migrations/001_initial.sql`).
- Registry of 10 GTA V CCTV camera models (`prop_cctv_cam_01a` through `07a`) with 90-degree and 180-degree rotation classifications and estimated calibration defaults.
- Manual laser-style camera selection (`/cam_add`) and duplicate registration protection.
- Interactive 3D polygon zone builder (`/cam_zone`) with geometry validation and vertical bounds.
- Controlled zone-based automatic camera discovery and rescanning (`/cam_scan`).
- Automatic floor classification with review flags, manual floor management, and override preservation.
- Dynamic job/grade discovery and trusted custom permission provider registry supporting roles and granular permissions.
- Zone-level access policies with inheritance, ANY/ALL permission matching, fail-closed unresolved rule detection, and live revocation.
- Scripted camera viewing with calibrated model-local lens transformation, smooth clamped rotation, and limited optical zoom (`1x` to `3x`).
- Minimal dark VS Code-inspired hierarchical NUI browser and editors using vanilla HTML/CSS/JS.
- Public server/client exports, local integration events, and configurable commands.
