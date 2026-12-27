# ChessHub Pakistan — deploy notes

## How the shared design works
- `assets/site.css`  → colours, header, footer, hero, chips, cards (used by EVERY page)
- `assets/site.js`   → the header (logo + nav + mobile menu) and footer, injected on every page
- `assets/logo-knight.svg` / `favicon.svg` → the logo mark used in the header, footer and browser tab

To change the nav links, logo or footer, edit `assets/site.js` once. To change colours, edit the
`:root` block at the top of `assets/site.css`. Every page follows.

## Rankings page (`ranking.html`)
It reads `data/pak-rankings.json`, which is built from the official FIDE rating list.
Run this once a month (FIDE publishes on the 1st), then re-deploy:

    python scripts/update_rankings.py

Python 3.8+ only, no extra packages. Until you run it the page shows a friendly
"Rankings are on their way" message.

## Hero banner
`assets/hero-banner.jpg` is used on the home page only. It is 1024px wide, so the hero pins it to the
right at its natural height (see `.hero::before` in `index.html`) and fills the left with matching green
instead of stretching it. To make the hero taller or the artwork bigger, replace the file with a
2400px-wide version (same name) and the same dark-green left edge.

## Swiss Pairing tool (`swiss.html`)
Free tool for clubs/schools/universities. One-time setup: run `swiss-setup.sql` in Supabase → SQL editor (safe to re-run; also upgrades v1).
- Creating requires Google sign-in (enforced in SQL). Organizer picks **Individually** or **Through my club** (only clubs they own, `clubs.user_id`).
- Clubs page shows a badge for clubs that ran Swiss events; each club page lists them (or says it hasn't run any).
- The organizer manages by signing in; the optional co-organizer link `?t=ID&k=KEY` lets an arbiter enter results without logging in.
- Public link `swiss.html?t=ID` is read-only and refreshes every 15 s. Each round has its own URL (`#r1`, `#r2`, `#standings`).
- Pairing + tie-break logic lives between `LOGIC-START` / `LOGIC-END` in `swiss.html`.


## Update: December features

**Run `sql/dec-features.sql` once in Supabase → SQL editor (safe to re-run) BEFORE uploading the site.**
It adds the venue pin columns, the poster fingerprint columns and the duplicate check. Then upload the whole folder to Netlify.

- **Poster information extraction: removed.** Uploading a poster now only stores the poster. (assets/poster-parser.js is gone.)
- **Register button**: a tournament card shows "Register" only when the organiser pasted a Google Form link
  (forms.gle / docs.google.com/forms). No link = View Details only. Uses the existing `reg_link` column.
- **Venue map** (tournament page): when posting, the organiser can press "Choose on map" and drop a pin (or search the venue).
  The tournament page then shows a green ChessHub-themed map with the pin; tapping the map or "Get directions" opens Google Maps.
  Without a pin the page shows a plain "Open in Google Maps" link built from the venue text. Free: Leaflet (self-hosted in assets/leaflet)
  + OpenStreetMap/CARTO tiles. No API key.
- **Duplicate protection** (submit.html + SQL): each poster is fingerprinted in the browser (exact file hash + a look-alike hash that
  survives resizing and re-saving). A new tournament is blocked when the same/similar poster was used within 14 days, or when the name,
  date and place almost match an existing one. Looser matches only show a warning ("Post anyway"). A database trigger enforces the block
  even if the page is bypassed. Editing your own tournament is never blocked.
- **Founder page** (`founder.html`): your story and photo (`assets/founder.jpg`). Edit the text in the file.
- **Club network page** (`network.html`): every approved club as a floating node linked to ChessHub; click a node for its card, including how many tournaments it has posted.
- Footer and Features menu link to both new pages; the About page links to them too.
- **Brackets** (bracket.html, assets/bracket-engine.js, sql/brackets-phase1.sql and phase2.sql): run those SQL files once if you have not already.
