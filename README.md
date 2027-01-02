# hey-proxie plugins

A Claude Code plugin marketplace. It holds two plugins:

- [`atomaut`](plugins/atomaut/) — ticket-planning and code-review skills used by the atomaut agent
  board, with supporting hooks.
- [`atomaut-tools`](plugins/atomaut-tools/) — memory-note triage with its guard, and the
  `playwright-cli` reference, for the sessions that want them.

```text
/plugin marketplace add hey-proxie/plugin
/plugin install atomaut@hey-proxie
/plugin install atomaut-tools@hey-proxie
```

The marketplace manifest is [`.claude-plugin/marketplace.json`](.claude-plugin/marketplace.json).
