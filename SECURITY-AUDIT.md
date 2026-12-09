# Security Audit

- **Last audit:** 2026-12-09 (AI-assisted, Claude, iterative loop)
- **Audited commit:** 940afc2 (main) plus audit branch fixes
- **Result:** clean after 2 passes (no builds run; see Needs QA build)
- **Method:** see AUDIT-PROMPT.md template (checklist + fix-until-clean loop)

## Findings fixed
| # | Severity | Area | Summary | Fix commit |
|---|----------|------|---------|------------|
| 1 | Low | Input handling | Share extension, inbox drain and file-URL handler loaded arbitrary-size files fully into memory (memory-exhaustion DoS); now capped at 200 MB per item | this branch |
| 2 | Low | Path handling | Share extension appended an unsanitised remote filename extension to inbox paths; now strict alphanumeric, max 8 chars | this branch |
| 3 | Low | Decoder DoS | Lab/develop decoded any image regardless of declared dimensions (crafted ~1 MB PNG declares 400 MP); now refused from the header above 200 MP, fail-closed | this branch |
| 4 | Low | Input handling | Earlier size cap failed open when file size was unreadable, followed symlinks and had no aggregate budget in the inbox drain; now regular-file-only, fail-closed, 600 MB batch budget | this branch |
| 5 | Low | Path handling | Projector staging used the unsanitised picker file extension; now sanitised | this branch |

## Reviewed, no issue
- Secrets: none in tree or git history (125 commits). `.local-screenshots.conf` holds only local capture settings.
- No networking, no ATS exceptions, no WebView, no Keychain use, no Process/eval. Entitlements: only the app group on both targets.
- URL scheme `revela://` only drains the app-group inbox and opens the lab; file URLs are read as image data only.
- Only dependency: MillerKit 1.1.0 (own package, pinned by revision in Package.resolved).

## Accepted risks (do not re-raise)
- `ci_scripts/ci_post_clone.sh` runs unpinned `brew install xcodegen` on Xcode Cloud (build tool only).

## Owner action required
- None. Optional: add SECURITY.md/Dependabot if the repo ever goes public.

## History
| Date | Commit | Passes | Result |
|------|--------|--------|--------|
| 2026-12-09 | 940afc2 | 2 | clean |
| 2026-12-09 | second auditor | 2 | clean (3 further Low findings fixed; regression tests added; earlier cap test covered only extensions, size cap is now tested) |
