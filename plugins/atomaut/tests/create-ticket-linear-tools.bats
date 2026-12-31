#!/usr/bin/env bats
# create-ticket names the tools and inputs Linear's MCP server has. The server renamed its tools on
# 2026-12-22, so these checks fail if an old name returns, or a step calls a tool it may not.

setup() {
  skill_dir="$(cd "$BATS_TEST_DIRNAME/../skills/create-ticket" && pwd)"
  skill="$skill_dir/SKILL.md"
  attachment="$skill_dir/references/plan-attachment.md"
  goals="$skill_dir/references/goals.md"
  tools="CreateAttachmentFromUpload CreateIssue DeleteAttachment DescribeEntityTypes GetCurrentUser ListIssueLabels ListProjects ListTeams ListUsers PrepareFileUpload ReadFile RetrieveEntities UpdateIssue"
}

frontmatter() {
  awk 'NR > 1 && /^---$/ { exit } NR > 1' "$skill"
}

# The text under one heading, down to the next heading of the same or a higher level, on one line.
section() {
  awk -v heading="$1" '
    BEGIN { level = index(heading, " ") - 1 }
    $0 == heading { seen = 1; next }
    seen && /^```/ { fenced = !fenced }
    seen && !fenced && /^#+ / && index($0, " ") - 1 <= level { exit }
    seen
  ' "$2" | tr '\n' ' ' | tr -s ' '
}

assert_phrases() {
  local text="$1" phrase
  shift
  for phrase in "$@"; do
    grep -qF -- "$phrase" <<<"$text" || { echo "missing: $phrase"; return 1; }
  done
}

@test "no old Linear tool name is left in the skill" {
  run grep -rnE '(save|create|get|list|delete|prepare)_(issue|team|project|attachment)' "$skill_dir"
  echo "$output"
  [ "$status" -eq 1 ]
}

@test "no old Linear input or field name is left in the skill" {
  local old
  for old in 'parentId' 'blockedBy' 'relatedTo' 'retiredAt' 'includeArchived' 'assignee: "me"' \
    'fields: [' '"summary"' '`parent` is `Goal`' 'under the `Goal` parent' '60 seconds' \
    'and the same `title`' '`size`, and `title`' '(the identifier'; do
    run grep -rnF -- "$old" "$skill_dir"
    echo "$old: $output"
    [ "$status" -eq 1 ]
  done
}

@test "allowed-tools lists the same 13 Linear tools under both server prefixes, and no other" {
  local prefix expected
  expected="$(tr ' ' '\n' <<<"$tools" | sort)"
  for prefix in mcp__linear__ mcp__claude_ai_Linear__; do
    diff <(frontmatter | sed -n "s/^  - $prefix//p" | sort) <(echo "$expected")
  done
  [ "$(frontmatter | grep -c '^  - mcp__')" -eq 26 ]
}

@test "every Linear tool the skill's text names is in allowed-tools" {
  local name names
  names="$(grep -rhowE '(mcp__(claude_ai_Linear|linear)__[A-Za-z_]+|(Add|Create|Delete|Describe|Get|List|Post|Prepare|Query|Read|Retrieve|Save|Search|Update)[A-Z][A-Za-z]+)' "$skill_dir" | sed -E 's/^mcp__(claude_ai_Linear|linear)__//' | sort -u)"
  [ -n "$names" ]
  for name in $names; do
    frontmatter | grep -qxF "  - mcp__linear__$name" || { echo "not allowed: $name"; return 1; }
  done
}

@test "Step 6 lists teams by query and checks what came back" {
  assert_phrases "$(section '## Step 6: Resolve the team' "$skill")" \
    '`ListTeams`' '`query`' 'substring' '`includeRetired`' '`retired`' '`page.hasMore`'
}

@test "Step 7 lists open projects and every page of labels, with the fields it reads" {
  assert_phrases "$(section '## Step 7: Resolve the project and labels' "$skill")" \
    '`view: {type: "Team", teamId: <team UUID>}`' \
    '`filter: {"statusType": {"$not": ["completed", "canceled"]}}`' \
    '`select: {name: true, description: true, status: true}`' \
    '`content`' \
    '`view: {type: "Team", team: {id: <team UUID>}}`' \
    '`includeGroups: true`' \
    '`select: {name: true, description: true, group: true, isGroup: true}`' \
    'Never apply an entry whose `isGroup` is true' \
    'entries whose `group` is `Goal`' \
    'Read further pages with `skip` while `page.hasMore` is true, and read every page before you say a label is missing'
}

@test "goals.md reads the Goal group and the parent with the new tools" {
  assert_phrases "$(tr '\n' ' ' <"$goals")" \
    '`select: {name: true, description: true, group: true, isGroup: true}`' '`group` is `Goal`' \
    'while `page.hasMore` is true' '`RetrieveEntities`'
}

@test "Step 9 sends UUIDs to CreateIssue" {
  assert_phrases "$(section '## Step 9: File it' "$skill")" \
    '`CreateIssue`' '`team: {id}`' '`project: {id}`' '`parent: {id}`' '`assignee: {id}`' \
    '`labels: [{id}]`' '`relationships`' '`{isBlockedBy: <uuid>}`' '`{isRelatedTo: <uuid>}`'
}

@test "Step 9 files with no assignee when GetCurrentUser is refused, and says so" {
  assert_phrases "$(section '## Step 9: File it' "$skill")" \
    '`GetCurrentUser`' 'refused or fails' 'may refuse it, file the ticket with no assignee, and the report says so'
}

@test "Step 9 finds a named assignee by profile URL, which RetrieveEntities takes and a name is not" {
  assert_phrases "$(section '## Step 9: File it' "$skill")" \
    'https://linear.app/<workspace>/profiles/<display name>' 'not a bare name'
}

@test "Step 9 looks a name or an email up with ListUsers, naming the fields and reading every page" {
  assert_phrases "$(section '## Step 9: File it' "$skill")" \
    '**A name or an email:** `ListUsers` with `query` set to it' \
    '`select: {name: true, displayName: true, email: true}`' \
    'with `skip` while `page.hasMore` is true, and read every page before you count the matches'
}

@test "Step 9 takes only a same email, whole words of a name or a whole display name as a match" {
  assert_phrases "$(section '## Step 9: File it' "$skill")" \
    'a user it returns is not yet a match' \
    'An email matches the user whose `email` is the same, ignoring case.' \
    'A name matches a user when every word of it is a whole word of their `name`, or it is their whole `displayName`, ignoring case and accents.' \
    '**Exactly one person matches:** use that user'"'"'s `id`. The same user found both ways is one person.'
}

@test "Step 9 also tries a single word as a display name, whatever ListUsers found" {
  assert_phrases "$(section '## Step 9: File it' "$skill")" \
    '**A single word with no `@`** may also be a display name, so try the profile URL built from it too, as in 1, whatever `ListUsers` found.' \
    'so the user the URL returns is a match beside any from 2.' \
    'when `ListUsers` is refused or fails and the profile URL returns a user, use that user.'
}

@test "Step 9 never guesses an assignee: it asks, or files with none and reports names, not emails" {
  assert_phrases "$(section '## Step 9: File it' "$skill")" \
    '**None, more than one, or a refused or failed call:** ask the caller, showing the names' \
    'With nobody to ask, file the ticket with no assignee. The report says so and why, and gives those names, never their emails.'
}

@test "Step 11 reads each ticket back, naming the fields it reports" {
  assert_phrases "$(section '## Step 11: Confirm from the response' "$skill")" \
    '`RetrieveEntities`' \
    'team, project, projectMilestone, parentIssue, relations, priority, labels, status, assignee, attachments and url'
}

@test "an existing ticket is read by key, with its UUID and its attachments asked for by name" {
  local text
  text="$(section '## An existing ticket' "$attachment")"
  assert_phrases "$text" \
    '`entities: [{type: "Issue", id: "ENG-123"}]`' 'its `id` is the UUID' \
    '`selectByType: {Issue:' 'attachments: true' \
    '**replace** them' '`DeleteAttachment`' '`attachment: {id}`' 'not the stored file' \
    '`ReadFile`' '`assetUrl`' 'priority: true, documents: true' '`range: {cursor}`'
}

@test "the upload sends the issue's UUID, and the title only when it creates the attachment" {
  local text
  text="$(section '## Upload' "$attachment")"
  assert_phrases "$text" \
    '`PrepareFileUpload` with `issue: {id}` (the ticket'"'"'s UUID), `filename`' \
    'It takes no title.' '`expiresInSeconds`' \
    '`CreateAttachmentFromUpload` with `issue: {id}`' \
    '`ENG-1234-0001-plan-split-lint-staged-identity.md`'
}

@test "the Planned move uses UpdateIssue, never CreateIssue" {
  local text
  text="$(section '## Status' "$attachment")"
  assert_phrases "$text" '`issueStates`' '`stateType`' '`UpdateIssue`' '`issue: {id}`' '`state: {id}`'
  ! grep -qF CreateIssue <<<"$text"
}
