# Toblox

**Responsive Roblox UI, checked on every screen size.** A Claude Code skill that audits your interfaces with Roblox's own layout engine across the devices in Studio's Device Simulator, fixes the repetitive problems, and leaves Claude only the design decisions.

![license](https://img.shields.io/badge/license-MIT-blue) ![platform](https://img.shields.io/badge/platform-Windows-lightgrey) ![luau](https://img.shields.io/badge/Luau-Roblox%20Studio-00A2FF)

## What it finds

| Area | Problems |
|---|---|
| Layout | Off-screen, clipped by a container, covered by another element |
| Touch | Buttons under 44px, invisible objects capturing input |
| Text | Overflowing or illegible |
| Scrolling | Empty scroll (and which invisible object stretches it), unreachable content |
| Images | Missing, failing to load, fully transparent, distorting between screens, upscaled |
| Clutter | Ghost objects that draw nothing |

## What it fixes on its own

Small buttons, overflowing text, oversized fixed-size root panels and invisible objects stretching a scroll. Changes are recorded in Studio's history, so `Ctrl+Z` undoes them. Arrangement (overlaps, reflow) is left to Claude and you.

## Requirements

- Windows, Python 3 (only for the one-time install into a place)
- Roblox Studio with **Assistant > … > Manage MCP Servers > Enable Studio as MCP server**
- [Claude Code](https://claude.com/claude-code) connected to that server ([setup guide](https://create.roblox.com/docs/studio/mcp))

## Install

```sh
git clone https://github.com/magthx/Toblox.git "$HOME/.claude/skills/toblox"
```

Open a place with UI, start a new Claude Code session and run `/toblox`.

On first use Toblox adds `ServerStorage.TobloxAudit` to the place. You can also install it yourself:

```sh
python "$HOME/.claude/skills/toblox/studio.py"
```

## Use without Claude

From the Studio command bar, after installing:

```lua
local T = require(game.ServerStorage.TobloxAudit:Clone())
print(T.audit())                      -- report only
T.fix(game.StarterGui.MyScreenGui)    -- safe automatic fixes
```

## Benchmark

In a small A/B test (3 runs per side, one UI, Claude Sonnet 5.6, audit module already installed), sessions using Toblox used **53% fewer tokens** and cost **62% less** on average. Raw numbers and limits: [benchmark/results.md](benchmark/results.md).

## Limits

- Not covered: `SurfaceGui`, `BillboardGui`, notch safe areas, overlap with the thumbstick and jump button.
- Script-created UI needs a second run in Play mode (Client), which has not been tested yet.
- It measures layout, not taste: alignment, style and artwork still need your eyes.

---

Toblox is an independent project. It is not affiliated with, endorsed by or sponsored by Roblox Corporation. Roblox is a trademark of Roblox Corporation.
