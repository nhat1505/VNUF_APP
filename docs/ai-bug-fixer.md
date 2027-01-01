# AI bug fixer

The AI bug fixer reviews Flutter source on main, makes at most one high-confidence fix per run, validates it, and opens a pull request. It never merges automatically.

## When it runs

- After changes to Dart source, pubspec.yaml, or analysis_options.yaml are pushed to main.
- Every Monday at 10:17 AM Vietnam time.
- Manually from Actions → AI bug fixer → Run workflow.

An open AI fix pull request pauses new agent runs, so it does not create duplicate proposals.

## Setup

1. Add an OpenAI API key as a repository Actions secret named OPENAI_API_KEY.
2. In Settings → Actions → General → Workflow permissions, allow GitHub Actions to create pull requests.
3. Review the first run from the repository's Actions page.

The agent uses the gpt-6-luna model with low reasoning effort. API usage is billed to the OpenAI API account that owns the key.

## Scope and validation

The model receives only Dart files under lib/ and test/, plus pubspec.yaml, pubspec.lock, and analysis_options.yaml. The workflow creates a sanitized temporary workspace; it does not copy .env, assets, Supabase files, or Git history into that workspace.

The agent can edit existing Dart files only. A separate job rejects patches outside lib/ and test/, then runs flutter analyze --no-fatal-infos and flutter test when test files exist. Errors and warnings fail the check; info-level diagnostics are reported but do not block it. A pull request is opened only if those checks pass. There are currently no Dart test files, so flutter test is skipped until tests are added.

The standard Flutter CI workflow runs flutter analyze on pushes and pull requests, and runs Flutter tests whenever test files are present.
