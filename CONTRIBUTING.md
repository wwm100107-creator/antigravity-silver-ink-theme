# Contributing to Antigravity Custom Theme Skill

Thank you for your interest in contributing to **Antigravity Custom Theme Skill** (`antigravity-silver-ink-theme`)! Community themes, cross-platform CDP improvements, performance optimizations, and bug reports are all very welcome.

## Project Stack & Architecture

- **Injection Engine:** Vanilla JavaScript + Canvas/CSS (`engine/core.js`) using a Zero-Live-Blur 60fps architecture.
- **Background Daemons:** Native Win32 C++ daemon (`daemon/native/` → `daemon/agy_theme_daemon.exe`) for Windows (~1.4 MB RAM) and zero-dependency Node.js (`>= 22`) daemon (`daemon/theme_daemon.js`) for macOS/Linux.
- **Build & Packaging Scripts:** Python `3.9+` (`scripts/build_payload.py`, `scripts/package_releases.py`) and cross-platform installers (`scripts/install-win.ps1`, `scripts/install-unix.sh`).
- **Theme Presets & Skill Docs:** Data-only presets in `themes/themes.json` + `themes/assets/`, plus AI agent guidance in `SKILL.md` and `references/theme-schema.md`.

## Getting Started

1. **Fork** the repository and clone your fork locally:
   ```bash
   git clone https://github.com/<your-username>/antigravity-silver-ink-theme.git
   cd antigravity-silver-ink-theme
   ```
2. **Create a feature or fix branch:**
   ```bash
   git checkout -b feat/your-change
   ```
3. **Prerequisites:**
   - **Antigravity** running with a live Chrome DevTools Protocol (CDP) `DevToolsActivePort`
   - **Python 3.9+** to build payloads (`dist/theme_payload.js` is gitignored)
   - **Node.js 22+** for `daemon/theme_daemon.js`, `scripts/verify_cdp.js`, and `scripts/uninstall.js`

## Local Build & Verification

Before opening a pull request, verify that both editions compile cleanly and pass live CDP diagnostics:

```bash
# Build Ultra and Lite runtime payloads
python scripts/build_payload.py --profile ultra
python scripts/build_payload.py --profile lite

# Verify live CDP injection against a running Antigravity instance
node scripts/verify_cdp.js
```

### Adding a New Theme Preset

- Keep engine logic and theme data separated: add presets only in `themes/themes.json` and compressed assets (WebP/SVG) in `themes/assets/`.
- Follow the schema documented in `references/theme-schema.md`.
- Avoid CSS `backdrop-filter: blur()` on scrolling containers so 60fps scrolling and split-browser clipping remain intact.

## Reporting Bugs & Requesting Features

- Use the **Bug Report** template for crashes, CDP attach failures, visual artifacts, or macOS/Linux daemon feedback.
- Use the **Feature Request** template to propose new settings, presets, or platform integrations.

## Submitting a Pull Request

1. Keep PRs focused on a single concern (one fix, feature, or preset per PR).
2. Do not commit generated artifacts under `dist/` or `releases/`.
3. Include before/after screenshots or `verify_cdp.js` output for visual or CDP changes.
4. Ensure all new code is clean, minimal, and compatible with the MIT License.
