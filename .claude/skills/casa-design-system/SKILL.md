---
name: casa-design-system
description: CASA UI and design-system rules (buttons, headings, sentence case, multiselects, modals, page headers, component checks). Use before any UI work: views, ViewComponents, Stimulus, Tailwind styles or user-facing copy.
---

# CASA design system

Read `design.md` (repo root) first. It is the source of truth.

- Buttons come from the `button_classes(:primary|:secondary|:danger|:danger_outline|:success)` helper (one shared 40px height token, never hand-written class strings; before finishing UI work, grep the touched views for clickable elements with a hand-rolled button shape (`inline-flex` + `rounded-lg` + `px-`/`py-` + `bg-`/`border-`) and convert them to `button_classes` (the tertiary ghost is the only documented exception): this drift, a bespoke string at a different height next to the 40px token, is a recurring bug).
- Section headings and subtitles are sentence case with **no trailing colon** (colons only on inline key:value fact labels; audit `grep '<h[123][^>]*>[^<]*:</h'`); sentence case also covers app-shipped content (seed defaults and constants like `ContactTypeGroup::DEFAULT_CONTACT_TYPE_GROUPS`, shown as the multiselect chips), not just view copy, so before finishing scan the touched views AND app-shipped names/defaults for Title Case or ALL-CAPS and fix them (proper nouns/acronyms CASA, IEP excepted; never force-case free-form org data); person names are dark identifying text (`font-medium text-slate-800`), not brand nav links, and avoid sending the user out of the current flow via a name without a clear path back.
- Multiselects (TomSelect) load blank with a placeholder, never pre-selected with every option (the dropdown's Select/Unselect all covers that), and their chevron is a `.ts-wrapper::after` base64-SVG caret with **`z-index: 2`** (TomSelect's opaque `.ts-control` paints over a plain `::after`, so without the z-index the caret is hidden behind it; a `content` glyph escape and a raw data URI both broke in the build). Verify chevrons at the pixel level (screenshot + darkest-pixel), not by computed style.
- Native-dialog modals use the `Dialog::` ViewComponent suite (`Dialog::GroupComponent` + `Dialog::HeaderComponent`/`BodyComponent`/`FooterComponent`), not the legacy Bootstrap `Modal::*`.
- Page headers use one primary CTA plus a `More` overflow menu (native `<details>` + the `dropdown` controller): keep core actions visible and overflow only occasional ones, never bury a core action (also breaks non-JS specs, which can't open `<details>`). On mobile, collapse the remaining visible secondaries into `More` too (render twice with `hidden sm:contents` / `sm:hidden`) so only the primary CTA and `More` share the top line.
- Leading icons on menu/list items top-align to the first line (`items-start`), never centered against wrapped text.
- When you build and verify a component or pattern, document it in `design.md` immediately (do not wait for approval) and reuse it from there: `design.md` is the source of truth, so match it and never re-derive or let it drift.
- Before finishing a new or changed component, **check it against `design.md` and its sibling components and pixel-verify the match** (e.g. the multiselect chevron must match the single-select chevron, measured via screenshot + darkest-pixel, never eyeballed or trusted from computed style): rendering is not the same as matching.
