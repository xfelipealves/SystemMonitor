# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.2.1] - 2026-12-31

### Fixed
- The app no longer crashes when a Mac stays awake for weeks. The kernel's CPU counters have 32 bits and restart from zero, after about 50 days on a 10-core Mac that is mostly idle.
- Python and the tools in `/usr/local` (Homebrew on Intel, Node.js installer) now count as command-line tools, so they also show the app they were started from, like `Python · Terminal`.
- A folder with a name that ends in `.app`, like a website project, is no longer shown as an app.
- Tools with a binary named after its version show their own name instead of a number like `2.1.3`.
- A process that started since the last refresh shows its CPU right away instead of 0%.
- **Quit** on a command-line group now reaches every process in it, even when one of them has a window.
- When a program ignores **Quit**, as shells do, the app now says so and suggests **Force Quit**.
- The installer does nothing if its download is cut short, and it checks that it can write to `/Applications` before it closes the running app.

### Changed
- App names are looked up once instead of on every refresh. The process list takes about 4.5 ms instead of 18 ms, on an M2 with about 500 processes.
- The disk is read every 30 seconds instead of on every refresh. Between readings, the menu bar numbers take about 0.3 ms instead of 5 ms.
- Command-line and system processes share two icons, instead of keeping one more in memory for each new name.

## [1.2.0] - 2026-11-30

### Added
- **Memory pressure** and **swap used** in the menu.
- **Storage Settings…** shortcut, for when the disk fills up.
- **Refresh Every** menu: 1, 2 or 5 seconds.
- Hovering the menu bar item names each indicator (CPU, Memory, Disk).
- Command-line tools show the app they were started from, like `node · Terminal`.

### Changed
- The memory indicator turns yellow or red by memory pressure, like Activity Monitor, instead of by how full RAM is. A full RAM with normal pressure is healthy on macOS.
- The CPU list says its scale: % of one core.

## [1.1.0] - 2026-10-06

### Added
- Ready-to-use download on the Releases page and a one-line installer (`install.sh`).
- **Quit** (like ⌘Q) next to **Force Quit**, so apps can close normally and ask to save.
- English and Portuguese, with a **Language** menu (English by default).
- Safari's and other apps' web page processes now count under the app that opened them, with its icon.
- Icons for command-line tools and system processes.
- Unit tests and GitHub Actions for builds, tests and releases.

### Fixed
- CPU, memory and disk numbers now follow the app's language (for example, `84,2%` in Portuguese).

### Changed
- The project is now a Swift package, organized into `App`, `Metrics`, `Processes` and `Support`.

## [1.0.0] - 2026-10-06

### Added
- CPU, RAM and disk usage in the menu bar, with alert colors at 75% and 90%.
- Top 8 apps by memory and top 5 by CPU, with force quit.
- Open at Login.

[Unreleased]: https://github.com/xfelipealves/SystemMonitor/compare/v1.2.1...HEAD
[1.2.1]: https://github.com/xfelipealves/SystemMonitor/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/xfelipealves/SystemMonitor/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/xfelipealves/SystemMonitor/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/xfelipealves/SystemMonitor/releases/tag/v1.0.0
