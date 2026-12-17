# sonder-site

Static landing page for [Sonder](https://github.com/amayabdaniel/sonder-clients) — pure HTML + CSS, deployed to GitHub Pages.

## Layout

- `index.html` — hero + how it works + privacy + install grid
- `privacy.html` — full privacy policy (mirrors `sonder-clients/PRIVACY.md`)
- `consent.html` — consent notice + jurisdictional guidance
- `style.css` — single stylesheet, dark/light auto via `prefers-color-scheme`
- `.github/workflows/pages.yml` — Pages deploy, **currently disabled** (see Deploy)
- `scripts/check-site.sh` — asserts the declared CSP matches the markup; run by `make check`

## Deploy

**Nothing deploys on push.** `761fa6d` set the workflow trigger to
`push: branches: [ci-enabled]` plus `workflow_dispatch`, and no
`ci-enabled` branch exists in this repo — so the only way the site
publishes today is a manual run from the Actions tab. That is
deliberate (tech debt, flip the trigger back to `[main]` when the
launch is ready), but this README used to say "Pages deploy on push to
`main`", which is what the workflow said two commits earlier. A
deploy trigger is a fact, and the file describing it had the wrong
one.

GitHub Pages is enabled in repo Settings → Pages → "GitHub Actions"
source. The workflow uploads the repo root as the artifact and
publishes it. No build step.

## Checks

```bash
make check
```

29 checks over the three pages and `style.css`, no network:

| Section | What it holds |
|---------|---------------|
| 1 | All three pages declare the same CSP, referrer policy and favicon |
| 2 | No `frame-ancestors`, `report-uri`, `report-to` or `sandbox` in a `<meta>` CSP — CSP3 **discards** those when the policy is not an HTTP header, so one would read in review as protection and deliver none |
| 3 | The CSP `<meta>` precedes the first subresource in each document; anything above it loads unprotected |
| 4 | The markup honours the policy: no `<script>`, no `on*=` handler, no `javascript:`, no `<style>` block, no `style=` attribute, no `<form>`, no `<base>`, and nothing off-origin in `style.css` |
| 5 | Every same-origin `href` resolves to a file, and every `#fragment` to an `id` in the right page |
| 6 | Every class in the HTML has a rule, and every class rule is used |

The external `https://` links are **not** checked — they point at
github.com and the Chrome Web Store, and verifying them would mean a
network call and a red run whenever GitHub has a bad minute.

To preview locally:

```bash
python3 -m http.server 8080
open http://127.0.0.1:8080
```

## Updating

- Marketing copy → edit `index.html`
- Privacy policy → keep in sync with [`sonder-clients/PRIVACY.md`](https://github.com/amayabdaniel/sonder-clients/blob/main/PRIVACY.md)
- Consent notice → keep in sync with [`sonder-clients/CONSENT.md`](https://github.com/amayabdaniel/sonder-clients/blob/main/CONSENT.md)
