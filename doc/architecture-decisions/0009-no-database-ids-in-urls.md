# 9. No database IDs in URLs

Date: 2027-01-01

## Status

Proposed

## Context

Most of our URLs carry database primary keys. CASA cases are the exception: since [#4073](https://github.com/rubyforgood/casa/pull/4073) they use a FriendlyId slug made from the case number. Earlier attempts to change routes broadly in one branch (#2657, #2836, #3121) were not merged.

Sequential IDs let a reader of a URL estimate how much data we hold and guess at other records. Case-number slugs have their own costs:

* Juvenile court case numbers end up in router logs and error reports ([#7263](https://github.com/rubyforgood/casa/issues/7263)).
* Renaming a case changes its slug, which breaks links already sent.
* A case number is only unique within an organization.

## Decision

URLs identify records by a random `public_id`.

* Each routed model gets a `public_id` string column with a unique index, generated with `SecureRandom.base58(12)`. Primary keys and foreign keys do not change.
* This includes CASA cases. Names, email addresses and case numbers do not go in URLs.
* Records are looked up by `public_id` within the current organization. The all-CASA admin area spans organizations by design.
* A `public_id` is not authorization. Every endpoint keeps its Pundit check.
* Old links keep working during the transition. They redirect to the new URL only after the permission check passes.

### Rollout

Work goes one resource group at a time, tracked in [#7660](https://github.com/rubyforgood/casa/issues/7660). Each group ships in separate deploys:

1. Add and backfill the column.
2. Generate new URLs and keep resolving old links.
3. Later, after at least one release cycle, stop resolving old links.

A spec fails when a route takes a database ID, apart from a list of resources not yet migrated. The list only shrinks.

## Alternatives considered

* **Organization and case number in the path** ([#2416](https://github.com/rubyforgood/casa/issues/2416), [#7106](https://github.com/rubyforgood/casa/issues/7106)). Readable, but keeps case numbers in logs and needs slug history to survive renames.
* **UUID primary keys.** Rewrites every foreign key for a change that is only about URLs.
* **Encoding the ID** (for example Hashids or Sqids). No new column, but the ID can be recovered and the scheme is hard to change later.

## Consequences

* Case URLs are no longer readable, which reverses the goal of #2416.
* Every routed table needs a migration and a backfill.
* Links in delivered email and SMS need the old-link support until we remove it.
* FriendlyId can be removed once case slugs are no longer resolved.
