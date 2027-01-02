# 9. No database IDs in URLs

Date: 2027-01-01

## Status

Proposed

## Context

Many of our URLs carry database primary keys, in paths, query strings, emails and SMS links. The path segment for a CASA case is the exception: since [#4073](https://github.com/rubyforgood/casa/pull/4073) it is a FriendlyId slug made from the case number. Earlier attempts to change routes broadly in one branch (#2657, #2836, #3121) were not merged, apart from a first commit (#2822).

Sequential IDs let a reader of a URL estimate how much data we hold and guess at other records. Pundit already controls access, so hiding them is a second line of defense.

Usability is our top priority. People who use CASA know a case by its organization and case number, and should be able to recognize it in a link, their browser history or an address bar ([#2416](https://github.com/rubyforgood/casa/issues/2416)).

Today's case slugs fall short of that:

* The URL does not say which organization the case belongs to, and a case number is only unique within one.
* Renaming a case changes its slug, which breaks links already sent.

## Decision

No URL carries a database ID. This covers paths, query strings, and URLs built in JavaScript, emails and SMS.

### CASA cases: organization and case number

```
/org/prince-george-casa/casa_cases/cina-21-1234
/org/prince-george-casa/casa_cases/cina-21-1234/emancipation
```

* The organization slug is set when the organization is created and does not change when it is renamed. Two similar names get different slugs.
* The case slug comes from the case number, and capitalization in a typed URL does not matter.
* Renaming a case keeps its old URL working, using FriendlyId history.
* A case's current number always wins over another case's old one, so reusing or correcting a number gives the case that holds it the plain URL.
* Cases are looked up within the signed-in user's organization. The organization in the path must match it; it never selects which organization is searched.
* Query strings that refer to a case use the case slug.

### Everything else: a random `public_id`

* Each routed model gets a `public_id` string column with a unique index, generated with `SecureRandom.base58(12)`. Primary keys and foreign keys do not change. The column is `null: false` once backfilled.
* Organizations are the exception: they use their slug.
* Names and email addresses do not go in URLs.
* Records that belong to an organization are looked up within it. The all-CASA admin area spans organizations by design.

### Access and old links

* A slug or a `public_id` is not authorization. Every endpoint keeps its Pundit check.
* Old links keep working. A GET redirects to the new URL, only after the permission check passes. Other requests, such as a form left open during a deploy, are handled at the old URL without a redirect.
* Old case links made from a slug (`/casa_cases/cina-21-1234`) keep redirecting for good.
* Old links made from a database ID stop resolving only after at least one release cycle, and once logs show that they are no longer used. Until then those IDs can still be guessed.

### Rollout

Work goes one resource group at a time, tracked in [#7660](https://github.com/rubyforgood/casa/issues/7660), in separate deploys.

For cases:

1. Backfill missing case and organization slugs, make organization slugs unique, and start recording slug history.
2. Accept the new URLs alongside the old ones.
3. Generate the new URLs and redirect the old ones.

For records that use `public_id`:

1. Add the column, generate it for new records and backfill the rest.
2. Generate new URLs and keep resolving old links.

A spec fails when a route takes a database ID, apart from a list of resources not yet migrated. The list only shrinks. A route does not show what fills its parameters, so request specs also check that pages, emails and SMS contain no database IDs.

## Alternatives considered

* **`public_id` for cases too.** Keeps case numbers out of URLs and logs and needs no slug history, but nobody can tell which case a link points to.
* **Case number without the organization** (today). Shorter, but the same URL can mean different cases in different organizations.
* **UUID primary keys.** Rewrites every foreign key for a change that is only about URLs.
* **Encoding the ID** (for example Hashids or Sqids). No new column, but the ID can be recovered and the scheme is hard to change later.

## Consequences

* Case URLs are readable and say which organization they belong to, and are longer.
* Juvenile court case numbers stay in URLs, so they reach router logs, log drains and browser history. [#7263](https://github.com/rubyforgood/casa/issues/7263) can redact them from error reports, but not from everywhere.
* Renames made before slug history is recorded stay broken.
* Every other routed table needs a migration and a backfill.
* FriendlyId stays.
