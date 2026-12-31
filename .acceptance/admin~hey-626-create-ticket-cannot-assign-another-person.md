`create-ticket` now finds another assignee by name or email with Linear's `ListUsers`, and files
with no assignee rather than guess between people. The profile URL works as before.
The bats tests read the skill's text. The behaviour probe runs Step 9 in a Claude session against a
stub Linear server, outside CI because it needs a logged-in `claude`:
`node plugins/atomaut/skills/create-ticket/evals/assignee-probe.mjs`.

Acceptance:

```bash
npx --yes bats plugins/atomaut/tests/create-ticket-linear-tools.bats
npx --yes bats plugins/atomaut/tests
jq -e '.version == "0.7.2" and .metadata.agentOrg.needs.connectors == ["^mcp__linear__(get|list|search|extract)_"]' plugins/atomaut/.claude-plugin/plugin.json
```
