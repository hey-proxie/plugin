# Mechanics

Things that cost time in the pilot runs.

- **Scratch worktree for a repo edit:**
  `git -C <main-checkout> worktree add -b docs/<topic> <scratchpad>/wt/<name> origin/<default-branch>`. Group
  promotions for one repo on one branch per theme.
- **Tests or builds in a scratch worktree:** symlink `node_modules` from the main checkout (`ln -s`). Remove the link
  when you finish (`rm <link>`, never `rm -rf`). Check that `git status` is clean.
- **Prettier on a file in a scratch worktree** fails when `.prettierrc` imports a package. Run it from the main
  checkout: `prettier --stdin-filepath <main-path> < <worktree-file>`, and diff the output.
- **Probe tests:** write them in the worktree, run them, delete them before you commit. Print results with
  `--reporter=verbose`. Run a positive control and a negative control.
- **Commit trailers:** follow the session's attribution rule. Conventional commits: `docs(claude): ...` for rules,
  `docs(<component>): ...` for JSDoc.
- **Shell loops:** do not rely on word-splitting of an unquoted variable. It differs between bash and zsh. Use an
  array or a `while read` loop, which behave the same in both.
