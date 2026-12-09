# Change Log

## [1.7.0] - 2026-12-09

### Changed

- `arm64-chroot` on AMD64 containers now runs QEMU with `QEMU_CPU=max,pauth=off`. QEMU's default CPU model emulates ARM pointer authentication in software on every function return of Ubuntu's arm64 binaries, which made `apt`, `dpkg`, `python3` and `rosdep` in the sysroot tens of times slower than necessary (`apt-get check`: about 21 s before, 2.5 s now). Set `QEMU_CPU` to choose another CPU model; if QEMU rejects the model, the wrapper warns and falls back to QEMU's default.

### Fixed

- `sysroot-rosdep-install` now runs `apt-get update` in the sysroot when its apt package lists are missing (images drop them to save space) or were last refreshed more than 24 hours ago (`SYSROOT_APT_MAX_AGE_HOURS`, `0` refreshes on every run). Before, rosdep skipped every system dependency on an image without lists, and the cross build then failed on missing packages such as `cv_bridge`. When no lists can be fetched (no network or DNS), the script stops with an error; when only a refresh fails, it warns and continues with the lists it has.

## [1.6.0] - 2026-10-28

### Added

- R-Car X5H support: new `x5h_cross.cmake` toolchain file, selected with `PRODUCT=X5H`.

## [1.5.1] - 2026-10-14

### Fixed

- The container no longer hangs at startup on macOS with colima (virtiofs), where the mounted workspace stays owned by `0:0`. The entrypoint now tries the workspace owner reconcile only once, prints a `[WARN]`, and continues. It also marks the workspace as a git `safe.directory`, so git works in it. Takes effect from the next image build.

## [1.5.0] - 2026-10-07

### Updated

- `check_package_versions.py` now also checks vendor packages published by extra APT repositories (default `https://apt.uxpai.dev`).
- New `check_package_versions.py` options: `--repo-uri` (add a repository, repeatable), `--no-repo-check`, `--require-both`, and `--allow-downgrades`.

## [1.4.0] - 2026-09-10

### Changed

- Improved all workspace agent skills (`arm64-cross-build`, `arm64-deploy-debug`, `arm64-ros2-package-conventions`, `arm64-target-autonomous-test`, `git-commit`) after a review against Claude skill-authoring guidance.

## [1.3.0] - 2026-08-26

### Added

- `.agents/skills` symlink to `.github/skills/` so Codex CLI detects all skills; the entrypoint now links `.agents` into the workspace too.
- Two `arm64-cross-build` references: `configure-errors.md` (stale `-NOTFOUND` cache, missing sysroot dependency, non-relocatable CMake export paths) and `strict-flag-errors.md` (`-Werror` / `-Wconversion` / `-pedantic-errors` failures).

### Changed

- The `arm64-cross-build` skill now covers the per-board `<product>_cross.cmake` variants, whose warning strictness differs - the same source can build for one board and fail on another. On a strict-flag failure the agent asks the user before fixing the code or relaxing `CMakeLists.txt`.
- `check_package_versions.py` now compares the full Debian dependency closure of each side, requires every direct dependency on both sides, and syncs to the newest version available to both instead of upgrading each side to its own latest.

### Fixed

- A release that changes `entrypoint.sh` now takes effect on the start that installs it. Previously the running shell kept executing the *previous* release's script after the checkout, so the `/usr/local/bin` wrapper symlinks, template seeding, and workspace skill symlinks stayed one release behind — anything a release added there needed a second `docker restart` to appear. The entrypoint now re-execs the freshly checked-out copy of itself, passing the resolved tag in `TOOLCHAIN_REEXEC_RELEASE` so the update isn't resolved, fetched, or applied twice. It re-execs at most once per start, and only when `entrypoint.sh` actually changed.

## [1.2.0] - 2026-07-11

### Upgrade notice

> **Before running this release, remove the old toolchain files from your mount workspace.**
>
> This release wires the toolchain's skill files (`.vscode/`, `.github/`, `.claude/`, `AGENTS.md`, `.clang-format`) into the workspace as **symlinks** to the decoupled toolchain directory. To avoid destroying anything you own, the entrypoint now **refuses to overwrite a real file or directory already sitting at those paths** - it keeps it and prints a `[WARN]`. Anyone upgrading from the older in-place layout still has real copies of those files in the workspace, so the new symlinks are skipped and the toolchain integration (VS Code tasks, agent skills) never activates.
>
> From your workspace root, delete the stale copies so the entrypoint can recreate them as symlinks on the next container start:
>
> ```sh
> rm -rf .vscode .github .claude AGENTS.md .clang-format
> ```
>
> If you customized `.vscode/settings.json` (e.g. `TARGET_IP`, `TARGET_PASSWORD`), **back up those values first** - after removal, `settings.json` is re-seeded from the template and you re-enter them. Stale *symlinks* left by a prior pre-release are refreshed automatically and need no action.

### Added

- Multi-arch Docker image builds for `amd64` and `arm64` (Apple M1/M2 hosts).
- Host OS support for Ubuntu, Windows, and macOS via Docker Desktop.
- `sysroot-fix-append.template.yaml`, a tracked template seeded on container start to the gitignored `sysroot-fix-append.yaml` when it is missing. This gives users a discoverable, frictionless place to add their own sysroot fixups that auto-update never overwrites or conflicts with (see README "Adding your own sysroot fixups").

### Changed

- On start, `entrypoint.sh` now updates the container to the latest `vX.Y.Z` release tag, so containers track vetted releases. Falls back to the toolchain baked into the image when offline or when no tag is available.
- The auto-update no longer silently discards local edits to tracked toolchain files. It now stashes and re-applies them on top of the release; a clean re-apply is kept, and a conflicting one leaves git conflict markers for the user to resolve (see README "Resolving toolchain update conflicts"). The container still starts either way.
- The released image now bakes in the latest release tag at build time; set the `TOOLCHAIN_REF` build-arg to pin a specific ref.

### Fixed

- Auto-update no longer overwrites *untracked* user files in the toolchain directory. If a new release would add a tracked file with the same name as an untracked local file, the update is skipped with a warning instead of force-checking out over it; non-colliding untracked files never block the update. The entrypoint-generated `cross.cmake` is now gitignored so a pristine container keeps taking the fast clean-tree update path.

## [1.1.0] - 2026-05-11

### Added

- Added support for Claude Code and Codex skills for building, deployment, debugging, and organization management.
- Enhanced deployment and debugging skills.

### Updated

- Updated the `cross-colcon-build` script to enhance the build process and improve error handling.
- Changed the `rzv2h-chroot` command to `arm64-chroot` for better generality and consistency with other architectures.

### Fixed

- Fixed an issue where the `cross-colcon-build` script did not properly handle certain build configurations, which caused all packages to rebuild instead of only the changed ones.

## [1.0.1] - 2026-04-16

### Added

- Added Copilot AI agent skills for building, deployment, debugging, and organization management.

### Fixed

- Fixed a build issue for the `controller_interface` package caused by newer package versions in `sysroot-fix.yaml`.
- Fixed an issue where remote debugging did not work if no ROS environment variable (such as `ROS_DOMAIN_ID`) was set in `~/.bashrc`.

## [1.0.0] - 2026-03-31

### Added

- Initial release of the RZ/V2H Ubuntu XBuild system, providing a robust and efficient build environment for ROS 2-based projects.