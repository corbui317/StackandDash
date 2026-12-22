# StacknDash

A native macOS dashboard for a self-hosted media stack. It talks directly to Komodo, Portainer or Docker for servers and containers, and to Plex, Sonarr, Radarr, Prowlarr, Seerr, Tautulli and Glances for live numbers. It shows them in a window, the menu bar, widgets and notifications. Keys stay in the Keychain.

- `StackKit/`: everything that isn't UI, with the tests. Also builds on Linux.
- `App/`: the macOS app. `Widgets/`: the desktop widgets.

## Build and test

Needs macOS 26 and Xcode 26.

```sh
swift test --package-path StackKit   # tests, macOS or Linux
./scripts/build-local.sh             # app and widgets, ad-hoc signed, no shared App Group
```

To run it for real, open `StacknDash.xcodeproj` and pick your team under Signing & Capabilities. Every push runs the tests and the build on GitHub (`.github/workflows/ci.yml`).

## Agent setup (token saving)

```sh
./scripts/setup-token-tools.sh
```

This installs [RTK](https://github.com/rtk-ai/rtk) and adds its hook for this project, so command output reaches the agent compressed. [Ponytail](https://github.com/DietrichGebert/ponytail) is enabled for the project in `.claude/settings.json`; Claude Code asks to install it the first time you open the folder (or run `/plugin install ponytail@ponytail`).

Skills from [mattpocock/skills](https://github.com/mattpocock/skills) and Paul Hudson's Swift skills ([list](https://github.com/twostraws/swift-agent-skills)) are enabled the same way; Claude Code offers them when you trust the folder. Two more from that list are enabled too: [Swift Security Expert](https://github.com/ivan-magda/swift-security-skill) (Keychain, certificate trust) and the [Widgets skill](https://github.com/n0an/Widgets-Agent-Skill) (WidgetKit). The Widgets repo has no marketplace of its own, so this repo's `.claude-plugin/marketplace.json` points at it.

Check savings with `rtk gain`, and ponytail's level with `/ponytail`.
