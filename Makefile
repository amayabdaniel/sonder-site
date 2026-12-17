# Makefile — `make check` is the check 90691c9 did by hand.
#
# That commit's own message says: "sonder-site has no build system and
# no tests, verified by re-reading each HTML file to confirm the meta
# tag ordering doesn't break the pre-existing tags". Re-reading three
# files is a check; doing it by eye is not a repeatable one, and
# a7626bf then had to come back and remove the `'unsafe-inline'` the
# first pass needed — markup and policy drifted inside two commits
# with nothing watching.
#
# There is still no build system here, and that is correct: three
# static files served by GitHub Pages need no toolchain. What they do
# need is for the CSP each one declares to stay true about what the
# file contains.
#
#   make check   run scripts/check-site.sh (29 checks, no network)
#
# Deliberately not here: a link checker that resolves the external
# https:// URLs. Those point at github.com and the Chrome Web Store;
# checking them means a network call per run, a rate limit, and a red
# build when GitHub has a bad minute. The local half — every
# same-origin href and every #fragment — is checked, and that is the
# half this repo can break on its own.

.PHONY: check

check:
	./scripts/check-site.sh
