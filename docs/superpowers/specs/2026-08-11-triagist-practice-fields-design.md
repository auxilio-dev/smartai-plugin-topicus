# Triagist Name & Practice Fields — Design

**Goal:** Log two additional fields on every click event sent to Supabase — the triagist's name and their practice code — sourced from the Topicus DOM instead of the current unreliable URL-hostname-based practice guess.

**Context:** `content.js` currently derives `gp_name` from `window.location.hostname.split(".")[0]`, which has proven unreliable. The Topicus triage page (`.../call-management/call-aanname/triagist/*`) renders a small grey status line, `<p id="lockInfo">`, e.g.:

```
Aanname: 11-08-2026 om 13:16 uur door Schneijderberg (TSC) M.
```

This element lives in the *same top-level document* as the rest of the page (confirmed via a live DOM dump + screenshot) — not inside the nested `TTMIFrame` where click detection happens. Since `postClickEvent` already runs in that top document, no new cross-frame messaging is needed.

## Parsing

The text after `"door "` follows the pattern `<name-part> (<practice>) <name-part>`, where either name-part may be empty depending on formatting (confirmed against two observed variants: `"Mark Schneijderberg (TSC)"` and `"Schneijderberg (TSC) M."`). A single regex handles both:

```js
function getTriagistInfo() {
  const text = document.getElementById("lockInfo")?.textContent || "";
  const m = text.match(/door\s+(.+?)\s*\(([^)]+)\)\s*(.*)$/i);
  if (!m) return { name: null, practice: null };
  return {
    name: `${m[1]} ${m[3]}`.replace(/\s+/g, " ").trim() || null,
    practice: m[2].trim() || null,
  };
}
```

Called fresh inside `postClickEvent` on every click (same live-DOM-read pattern already used for `gp_name`), not cached at page-load time — so it tolerates `#lockInfo` rendering asynchronously or changing later (e.g. call reassignment).

**Failure mode:** if `#lockInfo` is absent or doesn't match the expected shape, both fields are sent as `null`. This must never block the click event itself from being posted — the columns are nullable, same as `gp_name`/`call_id` today.

## Schema changes

None of `supabase/migrations/000{1,2,3}` have been applied to the live Supabase project yet, so these are edited in place rather than shipping as a new `0004` migration:

- `0001_click_events_schema.sql`: add `triagist_name text` and `triagist_practice text` (nullable) to both `click_events` and `clickmaps`.
- `0002_merge_click_event_trigger.sql`: trigger merges both new columns the same coalesce-on-conflict way `gp_name` and `call_id` are already merged (a later non-null value wins over an earlier null, but never overwrites a real value with null).
- `0003_row_level_security.sql`: unaffected — the existing `insert`-only policy for `anon` on `click_events` already covers all columns; no per-column grants exist to update.

## content.js changes

- Add `getTriagistInfo()` next to `postClickEvent`.
- In `postClickEvent`'s request body, add `triagist_name: getTriagistInfo().name` and `triagist_practice: getTriagistInfo().practice` alongside the existing `gp_name` line.
- `gp_name` (URL-based) is left as-is per explicit decision — the new fields are additive, not a replacement.

## Out of scope

- Replacing the URL-based `gp_name` — kept as-is.
- The sibling `smartai-plugin-healthconnected-latest` repo — HealthConnected's DOM doesn't have this `#lockInfo` element (different EPD), so this change is Topicus-only.
- No automated tests — consistent with the rest of both plugin repos (no test runner, no build step); verification is manual via the Supabase Table Editor and the browser network tab, per the existing project constraints in `docs/superpowers/plans/2026-08-10-click-training-supabase-migration.md`.
