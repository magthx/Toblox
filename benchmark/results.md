# Benchmark

Same task, same model (Claude Sonnet 5.6), same installed skills on both sides; only Toblox changed. The broken UI was recreated before each run with [test-ui.luau](test-ui.luau).

Prompt:

> Using the Roblox Studio MCP, make the UI in StarterGui.ABTest responsive: fix every layout problem on phones, tablets and PC, in portrait and landscape, without changing any text and without removing objects. Verify your fix before finishing.

The Toblox runs were prefixed with "Use the toblox skill."

| Run | Total tokens | Output tokens | API cost (USD) | Seconds | Findings left (start: 23) |
|---|---|---|---|---|---|
| Without 1 | 531,884 | 9,517 | 0.4222 | 117 | 4 |
| Without 2 | 428,079 | 7,880 | 0.2134 | 83 | 3 |
| Without 3 | 562,134 | 10,816 | 0.2722 | 116 | 3 |
| Toblox 1 | 234,384 | 3,067 | 0.1670 | 103 | 3 |
| Toblox 2 | 251,356 | 3,049 | 0.0814 | 105 | 3 |
| Toblox 3 | 225,089 | 3,189 | 0.0930 | 105 | 3 |
| **Mean without** | **507,366** | **9,404** | **0.303** | **105** | |
| **Mean Toblox** | **236,943** | **3,102** | **0.114** | **104** | |

## Limits

- One small UI, three runs per side. Other interfaces and models may save less.
- Toblox was improved while working with this same UI.
- "Findings left" is scored by Toblox's own audit, which favors it.
- Token totals include cached context. Cost depends on cache state.
- The cost of installing the module into a place is not included.
