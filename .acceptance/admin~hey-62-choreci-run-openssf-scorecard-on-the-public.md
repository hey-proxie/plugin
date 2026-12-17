Refs HEY-62

Partial: finishes HEY-62 together with the sibling pull request in hey-proxie/atomaut (`docs/scorecard.md`, the triage record).

`.github/workflows/scorecard.yml` runs OpenSSF Scorecard weekly (Monday 05:27 UTC) and on `workflow_dispatch` in hey-proxie/plugin, which went public after the other 12 repositories got the same file. It publishes the score to the public OpenSSF API (`publish_results: true`, the chairman's decision of 2026-12-05 on HEY-62) with the default workflow token, and uploads the SARIF to code scanning. Every action is pinned to a commit SHA. No `push`, no `pull_request_target`, no `run:` step.

Acceptance:

```bash
# GitHub's workflow schema accepts the file (the validator a11ign/.github's gate.yml uses)
npx --yes @action-validator/cli@0.6.0 .github/workflows/scorecard.yml
# the workflow as GitHub parses it (YAML, not text): triggers exactly schedule + workflow_dispatch (any form, so a flow-style `push` is caught), the cron,
# read-all at the top, no top-level env/defaults, one Ubuntu-hosted job with exactly its four permissions and no env/defaults/container/services,
# only the four approved actions, SHA-pinned and in order, no run: step, both uploads `if: always()`, publish_results and fail_on_publish_error true, no repo_token
python3 -c 'import re, yaml; w = yaml.safe_load(open(".github/workflows/scorecard.yml")); on = w.get("on", w.get(True)); triggers = {on} if isinstance(on, str) else set(on); assert triggers == {"schedule", "workflow_dispatch"}, f"triggers are {triggers}"; assert on["schedule"] == [{"cron": "27 5 * * 1"}], on["schedule"]; assert w["permissions"] == "read-all", w["permissions"]; assert not {"env", "defaults"} & set(w), "top-level env/defaults"; assert list(w["jobs"]) == ["analysis"], list(w["jobs"]); job = w["jobs"]["analysis"]; assert job["runs-on"] == "ubuntu-latest", job["runs-on"]; assert not {"env", "defaults", "container", "services"} & set(job), "job env/defaults/container/services"; assert job["permissions"] == {"security-events": "write", "id-token": "write", "contents": "read", "actions": "read"}, job["permissions"]; steps = job["steps"]; assert all(set(step) <= {"uses", "with", "if"} for step in steps), "a step other than uses/with/if (a run: step)"; assert [step.get("if") for step in steps] == [None, None, "always()", "always()"], "both uploads must run if: always()"; pins = [step["uses"].split("@") for step in steps]; assert [action for action, _ in pins] == ["actions/checkout", "ossf/scorecard-action", "actions/upload-artifact", "github/codeql-action/upload-sarif"], pins; assert all(re.fullmatch("[0-9a-f]{40}", ref) for _, ref in pins), pins; scorecard = steps[1]["with"]; assert scorecard.get("publish_results") is True and scorecard.get("fail_on_publish_error") is True, scorecard; assert "repo_token" not in scorecard, "repo_token set: the default workflow token is the Decision"; print("scorecard.yml: as required")'
```

On the base the file is absent, so both lines fail. What cannot be shown before merge: that GitHub fires the schedule and that the Scorecard API accepts the publish. A verifier run checks `curl` answers 200 for hey-proxie/plugin a week after merge.
