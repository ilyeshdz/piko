<div align="center">
  <img src="assets/branding/piko_app_icon.svg" alt="Piko" width="96" height="96" />
  <h1>Piko</h1>
  <p>A standalone desktop client for Yapin'.</p>
  <p>
    <a href="https://github.com/ilyeshdz/piko/releases">
      <img src="https://img.shields.io/github/v/release/ilyeshdz/piko?include_prereleases&label=alpha&color=A855FF&style=flat-square" alt="Latest alpha release" />
    </a>
    <img src="https://img.shields.io/badge/status-early%20alpha-F59E0B?style=flat-square" alt="Early alpha" />
    <img src="https://img.shields.io/badge/platforms-macOS%20%7C%20Windows%20%7C%20Linux-6B18FF?style=flat-square" alt="Platforms: macOS, Windows, and Linux" />
    <a href="https://github.com/ilyeshdz/piko/commits/main">
      <img src="https://img.shields.io/github/last-commit/ilyeshdz/piko?color=8B5CF6&style=flat-square" alt="Last commit" />
    </a>
  </p>
</div>

<p align="center">
  Piko is an independent desktop application built from the ground up for <a href="https://www.yapin.gg">Yapin'</a>.
  Unlike browser tabs, web wrappers, or client-side modification software that injects patches into a web client, Piko is its own app with its own look, feel, and desktop experience.
</p>

## Screenshots

<p align="center">
  <img src="screenshots/workspace-oled.png" alt="Piko workspace in OLED Black theme" width="100%" />
</p>

<table>
  <tr>
    <td width="50%" align="center">
      <img src="screenshots/workspace-light.png" alt="Piko workspace in Light theme" width="100%" />
      <br />
      <sub>Light theme</sub>
    </td>
    <td width="50%" align="center">
      <img src="screenshots/settings-profile.png" alt="Piko profile customization and live preview" width="100%" />
      <br />
      <sub>Profile customization</sub>
    </td>
  </tr>
</table>

> [!WARNING]
> **Early alpha.** Piko is still very early in development and is not yet ready as a polished daily driver. Expect bugs, missing features, and rough edges, the project is actively worked on every day to improve and become the best experience possible.

## Performance

Piko is built as a standalone native desktop app rather than a browser tab or web wrapper, so it keeps memory and CPU usage low during long sessions and large server navigation.

Results from a read-only signed-in **50-server tour** on a MacBook Air M2 at `1280×800` (see [docs/performance.md](docs/performance.md) for methodology and full details):

| Metric | Piko | Yapin Web |
|---|---:|---:|
| Initial idle memory | 114 MiB | 182 MiB |
| Peak memory | 239 MiB | 847 MiB |
| Post-navigation memory | 195 MiB | 623 MiB |
| Post-navigation CPU | 0.25% | 21% |

After extensive navigation, Piko used approximately **69% less memory** and **99% less CPU** than the measured Yapin Web renderer.

Notes on these measurements:

- These benchmarks were conducted exclusively on macOS.
- Windows and Linux performance has not yet been benchmarked.
- Yapin Web measurements include only the browser renderer process, excluding shared browser processes.
- Results may vary depending on hardware, account size, and workload.

## Download & automatic updates

Grab the latest alpha build for **macOS**, **Windows**, or **Linux** from [GitHub Releases](https://github.com/ilyeshdz/piko/releases). See the [changelog](CHANGELOG.md) for what changed in each build.

You only need to install Piko once. Whenever a newer alpha build is published, Piko checks for updates on launch, downloads and verifies them automatically, and lets you restart into the new version so you can follow the project's evolution day by day.

## Preparing an alpha release

Add user-facing changes to **Unreleased** in [CHANGELOG.md](CHANGELOG.md) as they land. When the next build is ready, move those entries into a new section using the heading format `## [0.1.0-alpha.10] - YYYY-MM-DD` and the next build number after the latest published tag.

The **Alpha releases** workflow on `main` runs daily and can also be started manually. It builds only when the changelog has a new versioned section. After Flutter checks and all three desktop builds pass, it publishes the matching `alpha-N` prerelease at the commit that was built. The GitHub release notes and the in-app update details both come from that changelog section.
