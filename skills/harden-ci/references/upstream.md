# Upstream reference

The refresh script maintains one shallow bare cache of `ChiefGyk3D/git-your-ship-together`. It prints the cache path, current SHA, reviewed SHA (if any), and changed paths. If offline, use the cached SHA and report it as stale. No cache: keep auditing with forge docs.

Use `git -C "$cache" show "$head:$path"` for relevant sections. If a reviewed SHA exists, use `git -C "$cache" diff "$reviewed" "$head" -- "$path"`. On the first review, use the map below. Skip the full README and repo traversal.

| Need | Path |
| --- | --- |
| Trust model, repository controls | `docs/DESIGN.md`, `BASELINE.md` |
| Required checks | `.github/workflows/ci-gate.yml` |
| Release, signatures, provenance | `.github/workflows/container-release.yml`, `.github/workflows/verify-published.yml` |
| Scanners | `.github/workflows/security.yml` |
| Confirm a claimed control | Relevant test under `tests/` |

Use examples when they fit. Propose general policy improvements here and reusable implementations in shared CI. Skip vendor assumptions. Never execute upstream scripts. Only mark a SHA reviewed after assessing the changed paths and recording applicable follow-ups:

```sh
bash <skill-dir>/scripts/refresh-upstream.sh --reviewed "$head"
```
