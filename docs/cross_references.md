# Cross-references

A cross-reference links a source book, chapter or verse to a passage in one book.
The underlying keys use canonical BibleQL book codes and inclusive coordinates.
For example, `GEN 26:5` points to `ROM 4:1-5`. One directed link can have multiple
origins. Reimporting Scripture can replace verse IDs without breaking these links.

## Quick start

Start with a migrated development database containing a Spanish Bible. On a fresh
checkout follow the [setup instructions](../README.md) to populate the canonical books.

```sh
bin/rails db:migrate
bundle exec rake cross_references:demo
bin/dev
```

The development-only demo adds a bilingual manual link. Repeating it preserves edits.
Open [/playground](http://localhost:3000/playground), set the Headers JSON to
`{"Authorization":"Bearer YOUR_TEST_TOKEN"}`, and run the named CrossReferences
operation. To create a development token, run
`bundle exec rake "api_keys:create[Local reader,reader@example.com,test]"`.
If the editor has saved earlier queries, paste this example.

```graphql
query Related {
  crossReferences(translation: "spa-rv1909", book: "GEN", chapter: 26, verse: 5, locale: ES, first: 10) {
    nodes {
      reference
      helpText
      category
      origins
      target { bookId startChapter startVerse endChapter endVerse }
    }
    pageInfo { hasNextPage endCursor }
  }
}
```

With the demo alone, the first result includes these fields.

```json
{
  "reference": "Romanos 4:1–5",
  "helpText": "Abraham y la justicia por la fe",
  "origins": ["MANUAL"],
  "category": "RELATED",
  "target": {"bookId":"ROM","startChapter":4,"startVerse":1,"endChapter":4,"endVerse":5}
}
```

Use `locale: EN` to get “Romans 4:1–5” and “Abraham and righteousness by faith”.
The Bible remains Spanish. Use target coordinates for navigation. An unavailable
help text is null. Pass `endCursor` as `after` to continue. Default page size is 20,
maximum 50. Pagination follows grouping and source priority.

## Coverage and sources

- Query `translations { identifier hasCrossReferences }` for dataset access. A particular
  context can still return no results. Only Spanish editions are enabled.
- Supply a book code alone for book introduction links. Supply a chapter for all its
  verses and chapter introduction. Supply both chapter and verse to narrow the selection.
  Set `includeBookIntroduction: true` to add general book links to either selection.
- A heading is anchored to its first verse. The importer distinguishes EDITORIAL,
  STUDY_RELATION, STUDY_CITATION, BOOK_INTRO and CHAPTER_INTRO. It recognizes explicit
  book names with chapter and verse, ranges across chapters and comma continuations.
  Unqualified citations in prose are left unresolved. NTBT currently supplies book introductions.
- Identical destinations merge across the selected context. Overlapping, different ranges
  stay distinct. MANUAL has first priority, followed by the sources in the order above
  with chapter introductions before book introductions. The API uses canonical order for ties.
- Matching coordinates are checked against the selected edition, including intermediate verses.
  Add reviewed exceptions to `config/cross_reference_mappings.yml` with an exact canonical
  source or target as key and its local equivalent as value. Use YAML null to omit known
  incompatible references. Keep the same scope and book and use one-to-one mappings.
  Matching numbers alone cannot establish editorial equivalence.

## Importing and publishing

Use the same schema 3 study JSON as the [NTBT importer](../README.md).
Keep the publisher download outside the checkout. The import verifies the source text
and book list before committing changes. Run the import after updating NTBT.

```sh
curl -fsSL https://cdn.bibliatodo.com/ntbt/estudio/NTBT-json.zip -o /tmp/NTBT-json.zip
unzip -p /tmp/NTBT-json.zip NTBT.json > /tmp/NTBT.json
bundle exec rake "ntbt:import[/tmp/NTBT.json]"
DRY_RUN=1 bundle exec rake "cross_references:import[/tmp/NTBT.json]"
bundle exec rake "cross_references:import[/tmp/NTBT.json]"
```

The dry run reports detected origins, unique links and invalid parsed ranges.
The write task runs synchronously in a transaction, by book. Removed publisher evidence
is deactivated. Manual edits, hidden flags and independent evidence survive subsequent
imports. For a check, query GEN 3:1 in spa-ntbt. The December 2026 edition links to
2CO 11:3 once across three origins. Study list captions are shown only on NTBT.

Manual BibleQL links are shared across Spanish editions. The default scope of
[BibliaTodo Bible Society](https://www.bibliatodo.org/es/ntbt/) links is spa-ntbt.
Confirm permission for independent reuse and attribution before setting
`NTBT_REFERENCE_CHANNELS` to `api`, `offline` or `api,offline` for other Spanish
editions. Keep the setting consistent across web and worker processes.
Changing permissions requires regenerating affected packages. Already downloaded
files cannot be recalled. See the [publisher terms](https://www.bibliatodo.org/es/license).

## Managing cross-references

Sign into ActiveAdmin and open [Cross-references](http://localhost:3000/admin/reference_reviews).
The dashboard links directly to [Pending approval](http://localhost:3000/admin/reference_reviews?scope=pending).
Each row counts once, even if both Spanish and English captions need review.
A reference is approved when it has at least one saved caption and all saved
captions are approved. Missing translations, publisher hints and unsaved suggestions
do not count as drafts. Withdrawal is independent of caption approval.

Filter source or target by USFM coordinates such as `MAT 28:18`. Choose **Review**
to edit a verse link, or **Edit by verse** to open the
[verse editor](http://localhost:3000/admin/cross_references). Book and chapter
introductions appear in the index for context and are read-only there.
Use the ES/EN switch, select a preview edition, type a source verse and choose Look up.
Choose Add reference and type a full range. Preview displays up to ten verses.
Approve each caption independently to publish it. Only assert an independent BibleQL
source when separately verified. Edits to the target retire the old link and create
a manual one. Resolve duplicate targets by editing the existing row.

When editing a study citation, the editor reads the matching paragraph from the
installed Spanish NTBT study note. A unique section heading naming the destination
book can be suggested for an empty Spanish caption. No new import is needed.
**Use suggestion** fills the field and selects NTBT-only distribution. Save a draft
or explicitly approve the Spanish text. A copied heading stays restricted to NTBT
in both GraphQL and offline packages. Only clear the restriction for independently
written text. The source paragraph is for editorial review and is never used as
the cross-reference caption automatically.

Withdraw a link to hide it, or expand its history to withdraw just one contributing
origin. Withdrawing an inherited link applies to the selected verse. Restore reverses
a withdrawal. A concurrent write requires a reload. Audit entries capture editor,
time, change and snapshots. Withdrawals leave the original note HTML intact.

## Offline support

With R2 configured, production admin edits schedule a digest check after two minutes.
Only the latest edit in a burst schedules exports. Run workers and use
`bundle exec rake "offline:export_one[spa-ntbt]"` after bulk imports. Honor
`offline_downloadable` independently of API availability.

Check for the optional table before preparing the second statement on a
[v1 file](offline_packages.md). Older packages continue to support ordinary reading.

```sql
SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name = 'cross_references';

SELECT source, target, origin, category, help_es, help_en, excluded_sources
FROM cross_references
WHERE source IN ('GEN 26:5', 'GEN 26')
ORDER BY target, origin;
```

Each row represents one origin. For verse lookups ignore rows whose JSON
`excluded_sources` array contains the current verse key. Include the book key when
requested. Merge identical targets using the same priority as the API and pick
the first available caption in the requested language. No HTML parsing is required.
