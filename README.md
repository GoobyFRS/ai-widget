# Goobers AI Widget

Monitor Claude Code and Copilot plan utilization in a MacOS widget.

A native menu bar app. It shows `C <Claude session %>  GH <Copilot monthly %>`;
click it for weekly limits and reset times. Refreshes every 5 minutes.

## Requirements

- macOS 14+ and the Xcode Command Line Tools
- [Claude Code](https://code.claude.com), signed in to your plan
- [GitHub CLI](https://cli.github.com), signed in (`gh auth login`)

## Build and run

```sh
./build.sh
open "build/AI Widget.app"
```

To keep it, move the app to `/Applications`, then tick **Open at login**.

Print the numbers without the UI:

```sh
"build/AI Widget.app/Contents/MacOS/AIWidget" --print
```

## Data sources

| Plan | Command | Notes |
| --- | --- | --- |
| Claude | `claude -p "/usage"` | Uses no plan tokens. Parses text, so wording changes can break it. |
| Copilot | `gh api /copilot_internal/user` | Undocumented GitHub endpoint; may change. |

The app never reads or stores credentials; both CLIs use their own logins.
A `?` after a percentage means the last refresh failed and the value is old.

### Community

Join the [Discord](https://discord.gg/ge6necsyxR).

