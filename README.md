# GT CAM

**Modular in-game CCTV infrastructure for FiveM**

![Version](https://img.shields.io/badge/version-0.1.0-0D9488) ![Platform](https://img.shields.io/badge/platform-FiveM-F40552) ![Framework](https://img.shields.io/badge/framework-Qbox%20%7C%20QBCore-334155) ![Language](https://img.shields.io/badge/language-Lua-000080) ![Database](https://img.shields.io/badge/database-oxmysql-336791) [![License](https://img.shields.io/badge/license-GPL%20v3-blue)](LICENSE)

Developed by **GT** · Copyright (c) 2026 GT. Licensed under the [GNU General Public License v3.0](LICENSE).

[Download source](https://github.com/AXE-Hex/gt_cam/archive/refs/heads/main.zip) · [Installation](#installation) · [Architecture](#resource-architecture) · [Integration API](#public-integration-api) · [Changelog](CHANGELOG.md) · [Security policy](SECURITY.md) · [License](LICENSE)

> **Scope:** GTA V / FiveM roleplay servers only. This resource provides camera infrastructure, not a standalone police MDT, real-world CCTV surveillance system, or anti-cheat product.

## Project Overview

GT CAM (`gt_cam`) provides reusable server-side and client-side infrastructure to discover, register, organize, authorize, calibrate, and view existing GTA V CCTV props. It is deliberately scoped as infrastructure for other GT resources rather than a full MDT or surveillance dashboard. The resource uses a modular Lua backend, a lightweight NUI, relational persistence, and configurable trust boundaries.

### Key Features

- Manual laser-style camera selection and registration (`/cam_add`)
- 3D polygon zone builder with vertical bounds and ground-floor reference (`/cam_zone`)
- Controlled zone-based automatic camera discovery and rescanning (`/cam_scan`)
- Automatic elevation-based floor classification with review flags and manual override management
- Dynamic job and grade discovery from the installed framework (`qbx_core` or `qb-core`)
- Modular permission provider registry for custom roles and granular permissions (50+ supported)
- Zone-level access policies (inherited by all floors and cameras in that zone) with OR across rules, OR across grades/roles, and ANY/ALL matching for permissions
- Fail-closed authorization and unresolved rule detection
- Live access revocation on job/group updates and periodic active-session revalidation
- Calibrated model-local lens offsets transformed to world space, with 90-degree (`+/-45 deg`) and 180-degree (`+/-90 deg`) rotation limits and smooth optical zoom (`1x` to `3x`)
- Minimal dark VS Code-inspired folder tree NUI (HTML, CSS, Vanilla JS, zero external CDNs)
- Documented public server/client exports and local resource events
- In-view camera switching, HUD visibility controls, and adjustable lens clearance
- Optional game-view screenshots and experimental video-only recordings using `screencapture`; server-side media metadata and job-scoped retrieval for authorized integrations

---

## Installation

### Requirements

- FiveM FXServer with OneSync enabled
- `oxmysql` (mandatory)
- `qbx_core` (Qbox) or `qb-core` (QBCore)
- Optional: `screencapture` for screenshots and experimental recordings

### Placement

Extract the `gt_cam` folder into your server's resources directory:

```text
resources/gt_cam
```

You can also place it in any resource category folder, such as `resources/[gt]/gt_cam`. The `[gt]` category is optional; the resource folder itself must be named `gt_cam`.

### Database Setup

By default, `Config.AutoMigrate = true` applies the `001_initial` and `002_media` migrations, with additive column checks for existing databases. Back up the database before upgrading and verify the migration log on a test server first.

For a fresh manually configured database, import both SQL migrations in order. For an existing database, verify the required columns against `server/main.lua` before disabling automatic migration.

### Server Startup Order

For **Qbox (`qbx_core`)**:

```cfg
ensure oxmysql
ensure qbx_core
ensure gt_cam
```

For **QBCore (`qb-core`)**:

```cfg
ensure oxmysql
ensure qb-core
ensure gt_cam
```

### Initial Administrative Setup

Administrative capabilities are **deny-by-default** and separate from normal camera viewing permissions. Grant permissions in your `permissions.cfg` / `server.cfg`:

```cfg
# Full GT CAM administration
add_ace group.admin gt_cam.admin allow

# Or grant individual capabilities:
# add_ace group.admin gt_cam.camera.register allow
# add_ace group.admin gt_cam.camera.edit allow
# add_ace group.admin gt_cam.camera.delete allow
# add_ace group.admin gt_cam.camera.calibrate allow
# add_ace group.admin gt_cam.zone.create allow
# add_ace group.admin gt_cam.zone.edit allow
# add_ace group.admin gt_cam.zone.delete allow
# add_ace group.admin gt_cam.zone.scan allow
# add_ace group.admin gt_cam.floor.manage allow
# add_ace group.admin gt_cam.access.manage allow
```

---

## Resource Architecture

```text
gt_cam/
├── fxmanifest.lua         # Resource entry point
├── config/               # Models, permissions, commands, media, limits
├── shared/               # Constants, data types, geometry and validation
├── database/migrations/  # Initial schema and media metadata
├── server/               # API, services, domain, repositories, security
│   ├── adapters/         # Media storage
│   ├── framework/        # Qbox / QBCore bridge
│   └── permissions/      # Provider registry
├── client/               # Discovery, editor, zones, viewing and media
├── web/                  # NUI (HTML / CSS / JavaScript)
├── CHANGELOG.md
└── SECURITY.md
```

### Architectural Layers

- **Configuration (`config/`):** Editable runtime parameters, command names, camera model registry, floor thresholds, and admin ACE/trust lists.
- **Shared (`shared/`):** Pure Lua helpers safe on both client and server (constants, LuaLS types, geometry, Z-X-Y Euler transforms, validation).
- **Domain (`server/domain/`):** Entity mappers and pure domain rules (`Camera`, `Zone`, `Floor`, `AccessRule`).
- **Repositories (`server/repositories/`):** Exclusive parameterized `oxmysql` data access layer.
- **Framework & Permissions (`server/framework/`, `server/permissions/`):** Isolated adapters for Qbox and QBCore plus a trusted permission provider registry.
- **Services & Security (`server/services/`, `server/security/`):** Business orchestration, caching, rate limiting, fail-closed authorization, and live revocation.
- **API (`server/api/`):** Public exports and validated client RPC handler.
- **Client & Frontend (`client/`, `web/`):** Raycasting, polygon builder, streamed object discovery, scripted camera viewing, and minimal vanilla JS tree UI.

---

## Configuration

| File | Responsibility |
|---|---|
| `config/main.lua` | `Config.Framework` (`auto`/`qbox`/`qbcore`), `Config.AutoMigrate`, viewing/zoom/rotation tuning, zone geometry limits, discovery tolerances, rate limits, cache TTLs |
| `config/commands.lua` | Configurable names for all 9 commands |
| `config/permissions.lua` | `Config.AdminPermissions`, `Config.TrustedPermissionProviders`, `Config.TrustedIntegrationResources` |
| `config/camera_models.lua` | Registry of 10 GTA V CCTV props (`prop_cctv_cam_01a` through `07a`) with category (`90`/`180`), lens offset, rotation offset, FOV, zoom, and calibration status |
| `config/floors.lua` | Floor height, cluster/review thresholds, and naming templates |
| `config/media.lua` | Capture controls, media format, recording limits and retention settings |

---

## Commands

| Command | Permission | Description |
|---|---|---|
| `/cam_add` | `camera.register` | Enter laser selection mode to register an existing CCTV prop |
| `/cam_zone` | `zone.create` | Start interactive 3D polygon zone creation |
| `/cam_scan [zoneId]` | `zone.scan` | Scan currently streamed CCTV props inside the current or specified zone |
| `/cam_list` | Any authenticated player | Open the authorized camera browser |
| `/cam_edit [cameraId]` | `camera.edit` | Open the camera management editor |
| `/cam_view <cameraId>` | Zone viewing policy | Open an authorized camera feed |
| `/cam_exit` | None | Exit active camera viewing |
| `/cam_cancel` | None | Cancel active selection, zone builder, viewing, or NUI |
| `/cam_help` | None | Show available commands |

---

## Authorization & Permission Providers

### Zone Access Policy Semantics

- Access policies are defined **only at the zone level** and inherited by all floors and cameras inside that zone.
- Multiple enabled rules in a zone use **OR** logic.
- A zone with no enabled valid rules **denies viewing** by default.
- Unresolved rules (removed job, missing grade, stopped provider) are flagged in the UI and **fail closed**.
- Within a single rule:
  - `job`: Any member of the selected job.
  - `grade`: Member of the job whose grade matches any selected grade (OR).
  - `role`: Member of the job holding any selected role from the provider (OR).
  - `permission`: Member of the job matching `any` (OR) or `all` (AND) selected permissions from the provider.

### Registering a Custom Permission Provider

Add the provider resource name to `Config.TrustedPermissionProviders` in `config/permissions.lua`, then call from server-side code:

```lua
exports.gt_cam:RegisterPermissionProvider('my_jobs', {
    label = 'My Job System',
    getJobs = function() return { { id = 'police', label = 'Police' } } end,
    getJobGrades = function(jobId) return {} end,
    getJobRoles = function(jobId) return { { id = 'detective', label = 'Detective' } } end,
    getJobPermissions = function(jobId) return { { id = 'camera.view', label = 'View Cameras' } } end,
    -- Replace these placeholders with server-authoritative checks from your job system.
    getPlayerRoles = function(source, jobId) return {} end,
    hasPermission = function(source, jobId, permissionId) return false end,
})
```

This example deliberately denies role and permission access until real server-side membership checks are implemented. Grant only explicitly authorized permissions. All callbacks are optional; implement only what your resource supports. When the owning resource stops, its provider is automatically unregistered and active viewers are revalidated.

---

## Public Integration API

### Server Exports

- `GetCamera(cameraId)`
- `GetCameras(filters)`
- `GetZone(zoneId)`
- `GetZones()`
- `GetFloors(zoneId)`
- `GetCamerasByZone(zoneId)`
- `GetCamerasByFloor(floorId)`
- `GetCameraStatus(cameraId)`
- `IsCameraRegistered(cameraId)`
- `CanAccessZone(playerSource, zoneId)`
- `CanAccessCamera(playerSource, cameraId)`
- `GetAvailableJobs()`
- `GetAvailableJobGrades(jobId)`
- `GetAvailableJobRoles(jobId)`
- `GetAvailableJobPermissions(jobId)`
- `GetZoneAccessRules(zoneId)`
- `RegisterPermissionProvider(providerId, configuration)` (trusted resources only)
- `UnregisterPermissionProvider(providerId)` (owning resource only)
- `SetCameraStatus(cameraId, status)` (trusted integration resources only)

### Media and Integration

The media backend stores captures on the server with metadata in `gt_cam_media`. External resources should use requester-aware authorization checks and the applicable media exports, rather than directly exposing stored files. Screenshots are optional; video recording is experimental and has no game audio by default. See [deployment checklist](docs/DEPLOYMENT.md) for operational guidance.

### Client Exports

- `OpenCamera(cameraId)` (always server-authorized)
- `CloseCamera()`
- `IsViewingCamera()`
- `GetCurrentCamera()`

### Local Server Events

- `gt_cam:camera:registered`
- `gt_cam:camera:updated`
- `gt_cam:camera:removed`
- `gt_cam:camera:statusChanged`
- `gt_cam:zone:created`
- `gt_cam:zone:updated`
- `gt_cam:zone:removed`
- `gt_cam:floor:updated`
- `gt_cam:access:updated`
- `gt_cam:access:revoked`

---

## Database Schema

- `gt_cam_migrations` — Applied migration versions
- `gt_cam_zones` — Zone geometry (JSON polygon), Z bounds, ground reference, enabled flag
- `gt_cam_floors` — Floors linked to zones (`ON DELETE CASCADE`), level, order, elevation bounds, manual override flag
- `gt_cam_cameras` — Camera registrations linked to floors (`ON DELETE CASCADE`), world transform, lens calibration overrides, rotation/zoom limits
- `gt_cam_zone_access_rules` — Zone-level access policies
- `gt_cam_access_rule_grades` — Normalized grade selections per rule
- `gt_cam_access_rule_roles` — Normalized role selections per rule
- `gt_cam_access_rule_permissions` — Normalized permission selections per rule
- `gt_cam_media` — Capture metadata, job ownership, status, file reference, timestamps and dimensions

---

## Known Limitations & Licensing

- **FiveM Streaming:** `GetGamePool('CObject')` only inspects currently streamed world objects and interiors. Administrators should walk through multi-floor buildings or MLO interiors and run additional scans for complete coverage.
- **Model Calibration:** All 10 CCTV model entries in `config/camera_models.lua` are currently marked `calibrationStatus = 'estimated'`. Verify lens positions and default yaw/pitch in-game and adjust via Calibration mode or `config/camera_models.lua`.
- **Client-Side Security:** Server metadata, RPCs, and session authorization are enforced server-side. Client-side scripted camera rendering cannot be made tamper-proof against modified game clients.
- **Licensing:** GT CAM's original source code and documentation are licensed under the [GNU General Public License, version 3 only (GPL-3.0-only)](LICENSE). Copyright (c) 2026 GT. Redistribution and modification are permitted under the conditions of GPLv3. Third-party resources, GTA V assets and trademarks remain subject to their own rights and applicable licenses.
