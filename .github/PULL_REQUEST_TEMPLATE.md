## Summary

Briefly describe what this pull request changes and why.

## Related Issues

Closes # (if applicable)

## Type of Change

- [ ] Bug fix
- [ ] New feature or Settings Modal option
- [ ] New theme preset (`themes/themes.json` + `themes/assets/`)
- [ ] Documentation / `SKILL.md` update

## Verification Checklist

- [ ] Rebuilt payload cleanly (`python scripts/build_payload.py --profile ultra` / `--profile lite`)
- [ ] Verified live injection with `node scripts/verify_cdp.js` (if applicable)
- [ ] Preserved Zero-Live-Blur 60fps scrolling and split-browser hole clipping
- [ ] No generated artifacts committed under `dist/` or `releases/`
- [ ] Screenshots attached for visual/UI changes (if applicable)
