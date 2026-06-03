# JapanTireNews operations

## Hourly news task

The Windows task `JapanTireNewsHourly` runs `scripts/run_once.ps1`.

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\scripts\install_windows_task.ps1
```

`run_once.ps1` writes a run log under `logs/`. If the Python job fails, it creates a GitHub issue with labels `bug`, `automation`, and `fatal`. Duplicate failures are de-duplicated by a hash in `logs/last_failure_issue_hash.txt`.

GitHub issue creation requires one of the following:

- GitHub CLI (`gh`) authenticated with `gh auth login`
- `GITHUB_TOKEN` in `.env` or the task environment, with Issues read/write permission

## Daily Codex review task

The Windows task `JapanTireNewsCodexReview` asks Codex CLI to inspect open issues and propose reliability or news-quality improvements at 09:00.
Before invoking Codex, it also runs `python -m japan_tire_news.quality_audit --force --limit 10`. If category pages, product-list pages, tire/wheel listing pages, motorsports index pages, or other non-news pages are detected in the ranked candidates, it creates a GitHub issue with labels `bug`, `automation`, and `news-quality`.

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\scripts\install_codex_review_task.ps1
```

To allow Codex CLI to apply fatal fixes without asking the user, register the task with `-Autofix`.

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\scripts\install_codex_review_task.ps1 -Autofix
```

The Codex job pulls the latest `main`, reads up to 20 open GitHub issues, and writes its prompt to `logs/codex_daily_prompt.md`. In autofix mode, Codex is instructed to keep changes small, avoid committing secrets or runtime data, run a dry-run check, commit the fix, and leave the repository on a `codex/autofix-*` branch. After Codex exits successfully, the wrapper pushes that branch and creates a GitHub pull request with `gh pr create`.
When a pull request is created successfully, the wrapper posts a Teams notification so the user can see that Codex executed an improvement.

## GitHub issue watch task

The Windows task `JapanTireNewsCodexIssueWatch` polls open GitHub issues and starts the local Codex CLI autofix flow when a new or updated issue is detected.

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\scripts\install_codex_issue_watch_task.ps1
```

By default, the task checks every 15 minutes. The watcher writes its processed issue state to `logs/codex_issue_watch_state.json`, which prevents the same unchanged issue from repeatedly launching Codex.

The issue watch task requires:

- GitHub CLI (`gh`) authenticated with `gh auth login`
- Codex CLI installed and authenticated
- A clean enough working tree for `scripts\daily_codex_review.ps1 -Autofix` to create and push a `codex/autofix-*` branch when it finds a fatal issue

The watcher intentionally calls the existing daily autofix wrapper, so the same safeguards apply: Codex is instructed not to commit `.env`, `.venv`, `data/`, or `logs/`, and the wrapper creates the pull request after Codex exits successfully.

## Windows output encoding

The scheduled tasks set `PYTHONIOENCODING=utf-8` and configure PowerShell output as UTF-8. The Python runner also reconfigures stdout and stderr to UTF-8 with replacement for unsupported characters. This prevents Windows console encoding failures when collected article titles contain characters outside cp932, such as Korean publication names.
