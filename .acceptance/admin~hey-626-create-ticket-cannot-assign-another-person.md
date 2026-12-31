`create-ticket` now finds another assignee by name or email with Linear's `ListUsers`, and files
with no assignee rather than guess between people. The profile URL works as before.

Acceptance:

```bash
npx --yes bats plugins/atomaut/tests/create-ticket-linear-tools.bats
npx --yes bats plugins/atomaut/tests
jq -e '.version == "0.7.2" and .metadata.agentOrg.needs.connectors == ["^mcp__linear__(get|list|search|extract)_"]' plugins/atomaut/.claude-plugin/plugin.json
```
