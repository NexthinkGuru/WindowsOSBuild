# Caching update — design brief

> This is a design brief for a future, separate effort. It is **not** implementation, and
> it is **not** "Phase 6" — it does not continue the `AGENT-RUNBOOK.md` phase numbering.
> Phase 5 (hardening) touches no cache code at all; see `AGENT-RUNBOOK.md` §7 for that
> phase's own (deliberately narrow) caching note.

## Why this is its own effort

The current cache (`Get-CachedContent` and friends, inside `Public/Get-LatestOSBuild.ps1`)
is a flat 8-hour TTL keyed by SHA256 of `Method|Uri`, added in 2607.1 specifically to avoid
Akamai CDN denial-of-service protection on `support.microsoft.com`/`learn.microsoft.com`
(issue #62). It works, but it treats every page the same regardless of how often that page
actually changes.

The goals for the next iteration, as scoped in conversation:

- Retrieve only when content is genuinely stale, not on a fixed short clock.
- TTL in the **1–2 week** range rather than 8 hours, since most of these pages update far
  less often than every 8 hours.
- **Per-release update-cadence analysis** — different releases go quiet for different
  lengths of time. A release still receiving monthly Patch Tuesday updates needs fresher
  data than one that reached end-of-service years ago.
- **Bake frozen historical releases into the module as static data** — once a release will
  provably never be updated again (past end-of-service, or simply old enough that Microsoft
  has stopped touching that row), stop fetching for it entirely. This mirrors an approach
  already used in the user's macOS equivalent of this tool: hardcode the releases that no
  longer receive updates, and only fetch/cache the ones that still might.
- **Cache at both levels** — page-level (what exists today) and a release-level layer on
  top of it that knows which releases are "live" (worth fetching) vs. "frozen" (served from
  static data, no fetch at all).

This is a real design problem — it needs data (how often does each release's row actually
change, in practice?) before it needs code. That analysis, plus the static-data schema and
the promotion/demotion logic for when a "live" release becomes "frozen," is substantial
enough to warrant its own branch, its own PR, and its own review — not a line item inside a
hardening pass.

## Empirical findings from this session

Gathered while investigating Phase 5's conditional-GET question, so the next effort doesn't
need to re-derive them.

**Conditional GET works on one host family, not the other.**

- `learn.microsoft.com` release-health pages (`release-information`,
  `windows11-release-information`) serve **both** `ETag` and `Last-Modified` on every
  response. Verified live:
  ```
  GET https://learn.microsoft.com/en-us/windows/release-health/release-information
    ETag: "or5qi2yJQkAk73DHfEpbL1AYtOI="
    Last-Modified: Wed, 05 Aug 2026 08:55:40 GMT
    Cache-Control: public, max-age=76
  ```
  A follow-up request with `If-None-Match` **or** `If-Modified-Since` each independently
  returned **304, 0 bytes**. Both validators work; either is sufficient.

- `support.microsoft.com` update-history pages (used for Server2022/2025 and all three
  Hotpatch variants) serve **neither** header, and return `X-Cache: CONFIG_NOCACHE`.
  Conditional GET is not available there — any caching strategy for those pages is TTL-only,
  which makes the per-release cadence analysis (rather than a page-level validator) the only
  lever available for them.

**304 handling differs by PowerShell host.** A `304` response is *not* treated as success by
either host's `Invoke-WebRequest`:
- PowerShell 7 needs `-SkipHttpErrorCheck`, or the 304 surfaces as a normal HTTP-error
  exception (catchable, but must be special-cased — a 304 means "cache is still good," not
  "the request failed").
- Windows PowerShell 5.1 raises a `System.Net.WebException` with `StatusCode -eq
  [System.Net.HttpStatusCode]::NotModified` — different exception type, needs its own catch
  branch. Confirmed via direct invocation under `powershell.exe` (5.1), not just inferred
  from documentation.

Both paths need explicit handling; a naive `Invoke-WebRequest` call will not treat 304 as a
cache hit on either host without one.

**`Invoke-CachedHtmlWebLoad` can't do conditional GET as written.** It uses
`(New-Object HtmlAgilityPack.HtmlWeb).Load($Uri)`, which cannot send custom request headers
(`If-None-Match`/`If-Modified-Since`) or expose the response's `ETag`/`Last-Modified` back to
the caller. Conditional GET on the `learn.microsoft.com` pages requires switching that path
to `Invoke-WebRequest` (to get and set headers) followed by `HtmlDocument.LoadHtml()` on the
returned content — structurally similar to what `Invoke-CachedWebRequestContent` already
does. Side benefit: `HtmlWeb.Load` also doesn't send the browser `User-Agent` that
`$Headers` defines (`Get-LatestOSBuild.ps1` lines ~131-135) — those fetches currently hit
Akamai with HtmlAgilityPack's own default UA instead of the CDN-blocking mitigation the rest
of the module already uses. Fixing the conditional-GET path fixes this for free.

**Today's stale-serve has no age cap and is nearly silent.** `Get-CachedContent`'s failure
path (`Get-LatestOSBuild.ps1`, the `Catch` block in that function) already serves stale cache
content on a fetch failure - genuinely useful, keep it - but:
- There is no maximum age check. A cache entry from a month ago is served exactly like one
  from ten minutes ago, with no distinction.
- It logs via `Write-Verbose` only. Nothing surfaces by default; a caller who doesn't pass
  `-Verbose` has no way to know they got stale data.
- Passing `-NoCache` disables the stale-serve fallback entirely (by design - `-NoCache` means
  "don't touch the cache at all" - but worth remembering when this gets reworked, since a
  two-level cache may want `-NoCache` to mean something more granular).

Any redesign should decide: what's the maximum age worth serving stale (especially once TTLs
move to 1-2 weeks - a "stale" 2-week-old page could otherwise be served indefinitely on
repeated fetch failures), and should the warning be louder than `Write-Verbose` by default.

## Open questions for the next effort

- What's the actual per-release update cadence, empirically? Needs a data-gathering pass
  (e.g. logging cache age at hit-time in production/interactive use for a while) before
  picking thresholds - don't guess at "2 weeks" vs "1 week" vs something release-dependent
  without evidence.
- What signal promotes a release from "live" to "frozen" in the static-data model? End-of-
  service date is the obvious candidate, but Windows 10 22H2, for instance, kept receiving
  updates well past when some editions reached EOS while others didn't - the boundary isn't
  uniform across SKUs sharing one version number.
- Where does the static "frozen release" data live - hardcoded in the module (versioned with
  code, requires a release to update) or a separate fetchable dataset (more flexible, but
  reintroduces "what if that fetch also gets CDN-blocked")?
- Does the two-level cache change the meaning of `-NoCache`/`-RefreshCache`/`-CacheTTLHours`,
  or do those stay page-level only with new release-level parameters added alongside?
