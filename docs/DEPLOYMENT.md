# Deployment and Verification Checklist

## Before installation

- Confirm OneSync, oxmysql and a compatible Qbox or QBCore installation.
- Extract the resource as `gt_cam` under your server resources directory.
- Back up the database and test migrations in a separate staging environment.
- Review the configuration files, especially job access, ACE permissions and trusted integration resources.
- Keep capture data and server logs out of source control.

## Functional acceptance checks

| Area | Expected behavior |
| --- | --- |
| Startup | Required dependencies are available, and schema initialization completes without errors. |
| Registration | An authorized administrator can register legitimate camera props; duplicates are handled. |
| Zones and floors | Saved geometry, floor assignment and settings persist across a resource restart. |
| Viewing | A permitted player can view a camera; unauthorized players cannot. |
| Role changes | Active access is re-evaluated when job and permission information changes. |
| Capture | If the optional provider is installed, authorized captures are stored and failures are reported. |
| Media | Authorized retrieval respects the server's configured job ownership and access policies. |
| Client lifecycle | Exiting viewing restores normal gameplay and closes the camera HUD. |
| Upgrade | Existing configurations and database records remain intact after migration. |

These are **acceptance criteria**, not a claim that all checks have passed on every FiveM build. Record the actual results for your deployment before enabling access for players.

## Operational maintenance

Review logs and storage quotas regularly. Configure media retention according to server policy. Back up the database and media files together when needed. Do not distribute private recordings, player identifiers, secrets or live configuration with the resource source code.
