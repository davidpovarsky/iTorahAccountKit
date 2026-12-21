# iTorahAccountKit · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`feat/clean-apple-icons-20261221`)

- **מאגר:** `davidpovarsky/iTorahAccountKit` · **ענף:** `feat/clean-apple-icons-20261221` · **בסיס מסונכרן:** `eb34a00a20d4` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `27` · **תיקיות קוד:** `4`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (feat/clean-apple-icons-20261221)

```text
  .github/  (1)
  .gitignore
  AGENTS.md
  CLAUDE.md
  EVIDENCE_ARCHIVE.md
  Package.swift
  Sources/  (18)
  Tests/  (3)
```

### התפלגות נתיבים (feat/clean-apple-icons-20261221)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מסכים וממשק | 10 | `Sources/iTorahAccountUI/Animations.swift` · `Sources/iTorahAccountUI/ITorahAccountAvatar.swift` |
| משאבים ונכסים | 3 | `.gitignore` · `Sources/iTorahAccountKit/Resources/en.lproj/Localizable.strings` |
| תיעוד | 3 | `AGENTS.md` · `CLAUDE.md` |
| שירותים וליבה | 3 | `Sources/iTorahAccountKit/ExternalProviders.swift` · `Sources/iTorahAccountKit/ITorahAccountClient.swift` |
| בדיקות | 3 | `Tests/iTorahAccountKitTests/AccountBindingTests.swift` · `Tests/iTorahAccountKitTests/ITorahAccountKitTests.swift` |
| בנייה וכלים | 2 | `.github/workflows/evidence-hygiene-guard.yml` · `Package.swift` |
| מימוש | 2 | `Sources/iTorahAccountKit/ITorahSMCPDeviceRegistration.swift` · `Sources/iTorahAccountKit/SharedKeychainVault.swift` |
| מודלים וחוזים | 1 | `Sources/iTorahAccountKit/Models.swift` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/iTorahAccountKit/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
