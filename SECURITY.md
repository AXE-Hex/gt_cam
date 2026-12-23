# Security Policy

## Scope and supported versions

GT CAM is an in-game CCTV resource for FiveM / GTA V. The current published resource version is **0.1.0**. It is an early release, not a certified security product. Review and test it in an isolated environment before production deployment.

## Report a concern privately

Use [GitHub private vulnerability reporting](https://github.com/AXE-Hex/gt_cam/security/advisories/new) to report suspected security issues to the maintainers. Do not open a public issue containing sensitive details, credentials, player data, or recordings.

Include the affected version, framework, expected and observed behavior, the affected security boundary, and a sanitized description of the issue. Test only systems you own or have explicit authorization to assess. Do not access other players' data or disrupt live servers.

The maintainer can review reports privately, coordinate a fix where applicable, and publish an advisory when appropriate. No guaranteed response time or bug bounty is offered.

## Deployment safeguards

- Grant the minimum necessary ACE and framework permissions; review trusted integration resources.
- Keep FXServer, the framework, oxmysql and optional capture providers updated.
- Keep server configuration, credentials, database dumps and runtime media outside public source control.
- Protect media storage and backups with restricted filesystem and database access.
- Validate access revocation and authorized job separation in a staging server.
- Avoid exposing player-identifying information or recordings outside the game environment.

GitHub secret scanning and push protection reduce accidental credential exposure; dependency alerts and CodeQL cover supported technologies only. They do not replace manual review or FiveM runtime verification. CodeQL does not constitute a complete Lua security audit.

See [deployment checklist](docs/DEPLOYMENT.md) for operational verification.
