#!/usr/bin/env bash
# check-site.sh — assert that the CSP each page declares is a fact
# about that page's markup, and that every local link resolves.
#
# Why this exists: 90691c9's own message says "sonder-site has no
# build system and no tests, verified by re-reading each HTML file".
# Re-reading three files by hand is exactly the check a script should
# hold, and a7626bf then had to come back and remove the
# `'unsafe-inline'` that the first pass needed — the markup and the
# policy drifted inside two commits. A CSP is a claim about what the
# document contains; nothing here measured it.
#
# What a meta-delivered CSP cannot do is as important as what it can.
# Per CSP Level 3, a policy delivered in a <meta> element IGNORES
# frame-ancestors, report-uri, report-to and sandbox: they are parsed
# and discarded. Adding `frame-ancestors 'none'` to these pages would
# read in review as clickjacking protection and deliver none, and no
# browser warning says so. Section 2 below rejects those directives
# outright rather than letting one arrive later and look like cover.
#
# Usage: scripts/check-site.sh   (from the repo root)
# Exit:  0 everything held / 1 a check failed / 2 setup error

set -uo pipefail

PAGES=(index.html consent.html privacy.html)
CSS=style.css

fail=0
checks=0

ok()   { printf '  ok    %s\n' "$1"; checks=$((checks + 1)); }
bad()  { printf '  FAIL  %s\n' "$1" >&2; checks=$((checks + 1)); fail=$((fail + 1)); }

for f in "${PAGES[@]}" "$CSS"; do
    if [ ! -f "$f" ]; then
        echo "ERROR: $f not found — run from the repo root" >&2
        exit 2
    fi
done

# A page list that silently shrinks is the failure mode that makes
# every section below vacuous, so pin it against what is on disk.
on_disk=$(ls -1 *.html 2>/dev/null | sort | tr '\n' ' ')
declared=$(printf '%s\n' "${PAGES[@]}" | sort | tr '\n' ' ')
if [ "$on_disk" != "$declared" ]; then
    echo "ERROR: the page list in this script does not match the repo." >&2
    echo "       on disk : $on_disk" >&2
    echo "       declared: $declared" >&2
    echo "       A new page is covered by nothing until it is added above." >&2
    exit 1
fi

echo "== 1. every page carries the same CSP, referrer policy and favicon =="
first_csp=""
first_icon=""
for f in "${PAGES[@]}"; do
    csp=$(grep -o 'http-equiv="Content-Security-Policy" content="[^"]*"' "$f" \
          | sed 's/.*content="//; s/"$//')
    if [ -z "$csp" ]; then
        bad "$f declares no Content-Security-Policy"
        continue
    fi
    if [ -z "$first_csp" ]; then
        first_csp="$csp"
        ok "$f declares a CSP (the baseline for the other pages)"
    elif [ "$csp" != "$first_csp" ]; then
        bad "$f's CSP differs from ${PAGES[0]}'s"
        printf '        %s: %s\n' "${PAGES[0]}" "$first_csp" >&2
        printf '        %s: %s\n' "$f" "$csp" >&2
    else
        ok "$f's CSP matches ${PAGES[0]}'s"
    fi

    if grep -q 'name="referrer" content="strict-origin-when-cross-origin"' "$f"; then
        ok "$f sets the referrer policy"
    else
        bad "$f does not set referrer=strict-origin-when-cross-origin"
    fi

    # Every page gets the same data-URI favicon. index.html carried it
    # alone until 2026-12-17; consent.html and privacy.html asked the
    # browser for /favicon.ico and got a 404 on a site that has no
    # such file. `img-src 'self' data:` exists in the CSP precisely to
    # permit this link, so a page without it leaves a directive
    # covering nothing.
    icon=$(grep -o '<link rel="icon"[^>]*>' "$f")
    if [ -z "$icon" ]; then
        bad "$f declares no favicon (the browser will request /favicon.ico and 404)"
    elif [ -z "$first_icon" ]; then
        first_icon="$icon"
        ok "$f declares a favicon (the baseline for the other pages)"
    elif [ "$icon" != "$first_icon" ]; then
        bad "$f's favicon differs from ${PAGES[0]}'s"
    else
        ok "$f's favicon matches ${PAGES[0]}'s"
    fi
done

echo "== 2. no directive that a <meta>-delivered CSP silently discards =="
for d in frame-ancestors report-uri report-to sandbox; do
    hits=$(grep -l "Content-Security-Policy[^>]*$d" "${PAGES[@]}" 2>/dev/null | tr '\n' ' ')
    if [ -n "$hits" ]; then
        bad "$d appears in a meta CSP ($hits) — CSP3 ignores it there; it must be an HTTP header or it does nothing"
    else
        ok "$d absent from the meta CSP (it would be discarded)"
    fi
done

echo "== 3. the CSP sits above everything it is supposed to govern =="
# A meta policy applies to resources the parser reaches AFTER it. A
# <link>, <img> or <script> above the meta tag loads unprotected, and
# nothing in the rendered page shows that it did.
for f in "${PAGES[@]}"; do
    csp_line=$(grep -n 'http-equiv="Content-Security-Policy"' "$f" | head -1 | cut -d: -f1)
    first_res=$(grep -nE '<(link|img|script|iframe|object|embed)\b' "$f" | head -1 | cut -d: -f1)
    if [ -z "$first_res" ]; then
        ok "$f references no subresource at all"
    elif [ "$csp_line" -lt "$first_res" ]; then
        ok "$f: CSP at line $csp_line precedes the first subresource at line $first_res"
    else
        bad "$f: a subresource at line $first_res loads BEFORE the CSP at line $csp_line"
    fi
done

echo "== 4. the markup honours what the CSP allows =="
# script-src 'none'
# `[[:space:]]on[a-z]{2,}=` is written in ERE because grep -E is what
# runs it. The first version said ` on[a-z]\{2,\}=` — BRE bracing fed
# to grep -E, where `\{` is a literal brace — so it matched nothing,
# and matched nothing on a clean tree too. Red-verified by inserting
# `<nav onclick="x()">`: the check reported ok and the script exited
# 0. Same family as the `\b`-in-ERE null enumeration already in the
# fleet notes: a dialect mismatch answers "absent" for everything.
for pat in '<script' '[[:space:]]on[a-z]{2,}=' 'javascript:'; do
    hits=$(grep -lE "$pat" "${PAGES[@]}" 2>/dev/null | tr '\n' ' ')
    if [ -n "$hits" ]; then
        bad "script-src 'none' but '$pat' appears in: $hits"
    else
        ok "script-src 'none': no match for '$pat'"
    fi
done
# style-src 'self' — no inline <style> block, no style= attribute.
# a7626bf removed the last three; this is the fence that keeps them out.
for pat in '<style' 'style="'; do
    hits=$(grep -lF "$pat" "${PAGES[@]}" 2>/dev/null | tr '\n' ' ')
    if [ -n "$hits" ]; then
        bad "style-src 'self' (no unsafe-inline) but '$pat' appears in: $hits"
    else
        ok "style-src 'self': no match for '$pat'"
    fi
done
# form-action 'none' / base-uri 'none' — both directives defend a
# construct the site does not use. If one ever appears, the directive
# stops being defence-in-depth and starts breaking the page.
for pat in '<form' '<base'; do
    hits=$(grep -lF "$pat" "${PAGES[@]}" 2>/dev/null | tr '\n' ' ')
    if [ -n "$hits" ]; then
        bad "the CSP blocks $pat but it appears in: $hits — the page would not work"
    else
        ok "no $pat (the 'none' directive covering it is still vacuous, as designed)"
    fi
done
# default-src 'none' + font-src 'self': the stylesheet may not reach
# off-origin. A Google-Fonts @import is the usual way this breaks.
if grep -qE "@import|url\(\s*['\"]?https?:" "$CSS"; then
    bad "$CSS reaches off-origin (@import or an absolute url()) — default-src 'none' blocks it"
else
    ok "$CSS pulls nothing off-origin"
fi

echo "== 5. local links and fragments resolve =="
for f in "${PAGES[@]}"; do
    grep -o 'href="[^"]*"' "$f" | sed 's/href="//; s/"$//' | while read -r href; do
        case "$href" in
            http://*|https://*|mailto:*|data:*) continue ;;
            \#*)
                frag="${href#\#}"
                if grep -q "id=\"$frag\"" "$f"; then
                    printf '  ok    %s -> %s\n' "$f" "$href"
                else
                    printf '  FAIL  %s -> %s (no id="%s" in this page)\n' "$f" "$href" "$frag" >&2
                    exit 9
                fi ;;
            *\#*)
                target="${href%%#*}"; frag="${href#*#}"
                if [ ! -f "$target" ]; then
                    printf '  FAIL  %s -> %s (no such file)\n' "$f" "$href" >&2; exit 9
                elif ! grep -q "id=\"$frag\"" "$target"; then
                    printf '  FAIL  %s -> %s (no id="%s" in %s)\n' "$f" "$href" "$frag" "$target" >&2; exit 9
                else
                    printf '  ok    %s -> %s\n' "$f" "$href"
                fi ;;
            *)
                if [ -f "$href" ]; then
                    printf '  ok    %s -> %s\n' "$f" "$href"
                else
                    printf '  FAIL  %s -> %s (no such file)\n' "$f" "$href" >&2; exit 9
                fi ;;
        esac
    done
    # The loop above runs in a subshell (pipe), so its exit status is
    # the only thing that crosses back. Reading it through the pipe
    # is what makes this readable in both bash and zsh.
    if [ $? -ne 0 ]; then
        fail=$((fail + 1))
    fi
    checks=$((checks + 1))
done

echo "== 6. CSS classes, both directions =="
# Strip /* */ comments first, across lines: this file's comments cite
# source locations like "consent.html:15", and a naive `\.[a-z]`
# extractor reads `.html` out of them as a class. Measured — the first
# version of this check reported a phantom `html` rule for exactly
# that reason. A line-oriented strip is not enough because the
# comments span lines; perl -0777 reads the whole file so the
# non-greedy match spans them. An instrument that invents a member is
# as wrong as one that drops one.
css_classes=$(perl -0777 -pe 's{/\*.*?\*/}{}gs' "$CSS" \
    | grep -oE '\.[a-zA-Z][a-zA-Z0-9_-]*' | sed 's/^\.//' | sort -u)
html_classes=$(grep -ohE 'class="[^"]*"' "${PAGES[@]}" \
    | sed 's/class="//; s/"$//' | tr ' ' '\n' | grep -v '^$' | sort -u)

unstyled=$(comm -23 <(printf '%s\n' "$html_classes") <(printf '%s\n' "$css_classes") | tr '\n' ' ')
unused=$(comm -13 <(printf '%s\n' "$html_classes") <(printf '%s\n' "$css_classes") | tr '\n' ' ')

if [ -n "${unstyled// /}" ]; then
    bad "class(es) used in HTML with no rule in $CSS: $unstyled"
else
    ok "every class used in the HTML has a rule"
fi
if [ -n "${unused// /}" ]; then
    bad "rule(s) in $CSS for class(es) no page uses: $unused"
else
    ok "every class rule in $CSS is used by a page"
fi

echo
if [ "$checks" -eq 0 ]; then
    echo "ERROR: measured 0 checks" >&2
    exit 1
fi
if [ "$fail" -ne 0 ]; then
    echo "FAILED: $fail of $checks checks did not hold." >&2
    exit 1
fi
echo "OK: $checks checks held across ${#PAGES[@]} pages and $CSS"
