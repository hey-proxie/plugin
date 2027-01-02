The two skills a ticket session does not use, `tool-playwright-cli` and `tool-promote-memory`, move
with the memory-triage guard from `atomaut` (now 0.8.0) to a second plugin of the same marketplace,
`atomaut-tools`. A session that enables `atomaut` alone lists four skills.

Acceptance:

```bash
npx --yes bats plugins/atomaut/tests/plugin-split.bats
npx --yes bats plugins/atomaut/tests plugins/atomaut-tools/tests
jq -e '.version == "0.8.0"' plugins/atomaut/.claude-plugin/plugin.json
```
