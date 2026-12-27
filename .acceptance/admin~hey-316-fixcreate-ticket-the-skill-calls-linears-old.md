`create-ticket` now names the tools and inputs that Linear's MCP server has. A new test file fails
when an old tool or input name returns, when the two server prefixes differ, or when the skill's text
names a Linear tool that `allowed-tools` lacks.

Acceptance:

```bash
bats plugins/atomaut/tests
jq -e '.version == "0.7.1" and .metadata.agentOrg.needs.connectors == ["^mcp__linear__(get|list|search|extract)_"]' plugins/atomaut/.claude-plugin/plugin.json
```
