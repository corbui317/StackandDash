# StackandDash

## Agent setup (token saving)

```sh
./scripts/setup-token-tools.sh
```

This installs [RTK](https://github.com/rtk-ai/rtk) and adds its hook for this project, so command output reaches the agent compressed. [Ponytail](https://github.com/DietrichGebert/ponytail) is enabled for the project in `.claude/settings.json`; Claude Code asks to install it the first time you open the folder (or run `/plugin install ponytail@ponytail`).

Skills from [mattpocock/skills](https://github.com/mattpocock/skills) and Paul Hudson's Swift skills ([list](https://github.com/twostraws/swift-agent-skills)) are enabled the same way; Claude Code offers them when you trust the folder. Two more from that list are enabled too: [Swift Security Expert](https://github.com/ivan-magda/swift-security-skill) (Keychain, certificate trust) and the [Widgets skill](https://github.com/n0an/Widgets-Agent-Skill) (WidgetKit). The Widgets repo has no marketplace of its own, so this repo's `.claude-plugin/marketplace.json` points at it.

Check savings with `rtk gain`, and ponytail's level with `/ponytail`.
