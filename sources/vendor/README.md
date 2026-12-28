# Vendored copies

Local copies of third-party web assets, kept in case their GitHub repository becomes private or is deleted. They are kept byte for byte (see `.gitattributes`).

`club-QuickBox/` is installed by swizzin when GitHub cannot provide the theme (`rutorrent_club_quickbox` in `sources/functions/rutorrent`).

| Folder | Source | Version | License |
|---|---|---|---|
| `club-QuickBox/` | https://github.com/3z3qu13l/club-QuickBox (swizzin's fork of QuickBox/club-QuickBox), branch `main` | commit `63fb70f6bc147014e8cfd991dcab378124dc4985` (2026-12-26), theme 2.7.3 with the fork's fixes | Unlicense |

`club-QuickBox/` holds the runtime files only (the repository's `bin/`, `docs/`, `.github/`, `changelogs/`, README and TRANSLATING are left out).

## Refreshing the copy

```
git clone --depth 1 -b main https://github.com/3z3qu13l/club-QuickBox.git
```

Copy `css images js lang init.js plugin.info plugins.css stable.css style.css LICENSE CHANGELOG.md` into `club-QuickBox/`, then update the table above.

## geoip-dbip

swizzin's own ruTorrent plugin, not a copy: a link "IP Geolocation by DB-IP" in the bottom bar while ruTorrent's geoip plugin is installed. DB-IP's free IP to City Lite database, which geoip reads (`scripts/rutorrent-geoip`), is under CC BY 4.0, and DB-IP asks for that link on the pages that show its data. Installed and removed with geoip (`rutorrent_geoip_setup` and `rutorrent_geoip_remove` in `sources/functions/rutorrent`); `box rtx` does not offer to remove it alone.
