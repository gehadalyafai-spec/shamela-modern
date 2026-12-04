# Shamela Modern

واجهة عربية تجريبية غير رسمية للمكتبة الشاملة، باستخدام Flutter Desktop وSQLite وLucene. تعمل على البيانات المحلية للقراءة فقط.

## التشغيل
يتطلب Flutter وVisual Studio (Desktop development with C++)، ونسخة الشاملة في `D:\shamela`. من جذر المستودع:
```powershell
git pull
.\Run-Desktop.cmd
```
الملف ينسخ المصدر إلى مجلد desktop المحلي ويجهز التطبيق.

## الإصدار 0.3.0 — أدوات الباحث
- فهرس الكتاب من SQLite وعناوينه من Lucene، مع مستويات الأبواب والانتقال إلى الصفحة.
- بحث Lucene تجريبي في المتن (عبارة / جميع الكلمات / أي كلمة)، في جميع الكتب أو الكتاب المفتوح. إجمالي الصفحات المطابقة مع عرض أول 100 نتيجة. لا بحث في الحواشي أو تصفية متقدمة أو ترحيل نتائج بعد.
- الحواشي عند توفر حقل foot، مع الفصل عن المتن.
- تبويبات الكتب، المفضلة، استئناف القراءة بعد الإغلاق، وحفظ الفوائد والملاحظات ونسخها مع مراجعها.
- البيانات الشخصية في %LOCALAPPDATA%\ShamelaModern\profile.db فقط؛ لا تُرفع إلى GitHub.
- تطبيع البحث وفق قواعد التوافق الموصوفة في المشروع المرجعي https://github.com/mohammedMubark/shamela-fiqh-4 (استعلاماتنا مستقلة؛ النص الأصلي لا يطبّع).
- ResearchReader.java مترجم محليًا بـ javac --release 17 -encoding UTF-8، ومضمّن بترميز gzip/base64؛ لا يتطلب JDK على جهاز المستخدم. فك الترميز يتم في مجلد مؤقت. يستعمل Java وLucene المثبتين مع الشاملة.
- اختبار Windows وفهارس Lucene الفعلية لهذا الإصدار ما زال مطلوبًا. محرك القراءة الأساسي السابق محفوظ. 
- لا تُشحن كتب أو قواعد بيانات أو مكتبات الشاملة. لا يمثل المشروع إصدارًا رسميًا.

## 0.4.0 — Research workspace
- Independent side-by-side reading of two books, with separate page navigation and citations; no automatic alignment of editions or verse locations.
- Persistent research projects, assignment of saved pages to multiple projects, editing and removal without deleting global saved pages.
- UTF-8 TXT and escaped HTML export (Word can open HTML; not native DOCX or PDF).
- Search in body or title index, choose any single book or all books, search history, progressive top-result expansion to 500, and printed page metadata when available.
- Favorite filter, author death-year ordering, book information, word highlighting on current page, bounded 60-page in-memory cache and timeout cleanup.
- No dependency or Lucene helper upgrade. Source delimiter checks and schema validation performed; Flutter Windows build and live indexes not tested in development environment.

## 0.4.1 — Catalog coverage
- Dedicated lecture collection, derived from book_type=6 (297 entries in the supplied master.db, spanning 23 scientific categories); original categories preserved and no duplicate records created. The label is a presentation grouping inferred from actual book names, not a category in master.db.
- Hide empty # placeholder only; clear stale search when explicitly selecting collections. Author directory and local availability filter.
- Read-only audit checks expected book SQLite file paths and allows copying the missing file report. Does not verify Lucene document integrity, discover all external titles, or download books. Missing books should be installed using official Shamela, then restart this application.
- Supplied master.db contains 8598 unique IDs and 6 entries with major_ondisk=0. Actual availability is checked on Windows. No database changes and no new dependencies. Windows build pending.

## 0.4.2 — Old catalog compatibility
- 46 groups transcribed from the three old Shamela screenshots, accessible via a separate catalog with counts and report export. Existing 40 original scientific categories remain untouched.
- Author collections by current primary author ID; merged categories by current IDs; approximate thematic collections by title terms or related book types, explicitly marked. Two unverified groups (كتب الطوائف المبتدعة, other langh) are listed as unresolved rather than populated with fabricated matches.
- All 8,598 master.db records have a valid category. Screenshots contain category names only, so exact old membership and missing book-level records cannot be established from them. The prior local-file audit remains available. No new books downloaded, no data changes, no dependencies. Windows build pending.

## 0.5.0 — Reading and research tools
- Visual catalog with clearly labeled generated typographic covers (not original cover images), section and registered PDF filters.
- Printed part/page navigation, selected-text quotations, multiple quotations per page, editable titles and notes, direct project assignment, saved quote search.
- Filter only loaded search results by category/book/author; preview the original page without closing the search and copy/save it with citation. Global Lucene scope is unchanged.
- Native DOCX export using standard Dart ZIP/XML, HTML/TXT remain supported; JSON research backup export only (no restore yet).
- Book details parse pdf_links JSON, distinguish cover-only records, expose related group and associated authors. PDF paths are metadata only; no embedded viewer or automatic download.
- No added dependencies, no source database changes. Delimiter and SQLite schema checks; Windows build and DOCX opening pending.

## 0.6.0 — Search scopes and research backup import
- Multi-select actual book IDs from scientific categories, authors via book search, old compatibility collections, favorite books, or individual titles. Scope applies at Lucene query time (not just loaded-result filtering), with exact total and up to 500 hits, subject to runtime validation. Optional exclusion of any entered word. Works on body/title indexes via same existing analyzer approximation; not morphological search.
- ScopedReader.java extends the existing read-only helper; locally compiled using javac --release 17. New gzip/base64 helper is copied by launcher. Scope files are private temporary files. Existing reader and previous global and single-book search paths preserved.
- Backup import validates v1 JSON format, merges projects, saved quotations, favorites and previously absent reading positions, preserves existing settings and notes. Preview and explicit confirmation before committing SQLite changes. No library database changes.
- No new dependencies or CI. Java compilation and source delimiter checks performed. Real Lucene 10.4 indexes and Windows Flutter build not available here. Original cover.db not provided; authentic covers and embedded PDF viewer remain pending.

## 0.6.1 — Original local book covers
- Reads database/cover.db in read-only mode; cover.id maps exactly to master.db book.book_id. Verified supplied cover.db: 1372 valid JPEGs, all 1372 matched to the supplied master.db; zero orphan IDs or missing flagged covers in that snapshot.
- Lazy image loading with an 80-entry compressed-byte cache, placeholders for books without local covers, visual-library filters for actual local covers, favorites and registered PDFs. Original covers also appear in recent/favorite cards, catalog rows and reader header, and can be enlarged in a preview. Missing cover database does not stop reading.
- No books, cover database or images uploaded or redistributed. No new dependencies. Windows Flutter build and visual interaction testing pending.

## 0.7.0 — Local scanned edition workspace
- Native PDF viewer using pdfrx (2.x, compatible versions from 2.4.8) and file_selector. Requires Dart 3.10+ and Windows Developer Mode for plugin build. First setup may download package/native dependencies; no book downloads.
- Independently navigable original text and user-selected local PDF, displayed side by side (stacked on narrow windows). PDF viewer supports scrolling/zoom, independent navigation, and explicit save of one local file association and PDF page per book. No automated equivalence between printed and physical PDF page numbers. Metadata paths are not downloaded or interpreted as URLs. User confirms which edition to link. Scan bindings live in a separate table in the local personal profile and are not yet included in JSON backup.
- Scanned-book directory includes registered PDF entries and locally linked titles; no exclusion from main catalog. The supplied master snapshot contains 1561 PDF registrations but no positive pdf_ondisk flag; actual PDFs have not been provided.
- Optional alternate root: Run-Desktop.cmd "E:\\shamela" (default D:\\shamela); alternate root uses separate local profile to avoid cross-library associations. No library DB edits. No Actions enabled. Source delimiter and SQL checks only; dependency resolution, native build, and live PDF rendering need Windows verification.

## 0.8.0 — Manuscript editor
- Project-local ordered headings, researcher paragraphs and immutable snapshots of saved quotations with citation; reorder, delete, edit author-written blocks, preview and copy. Export current draft as native DOCX, HTML or TXT; print HTML to PDF using browser, not direct PDF generation.
- Explicit local save writes project JSON transactionally as a single SQLite statement, keeps unsaved changes on write failure, prompts before closing, and includes drafts in existing JSON backup. Import validates block shape and separates conflicting same-ID project drafts instead of silently discarding them. Source library stays read-only. References are deduplicated exact citation strings, not full bibliographic normalization.
- No new dependencies. Windows Flutter build, file dialog and export opening remain to be tested. No GitHub Actions.

### Local verification
Run `Check-Desktop.cmd` (or `Check-Desktop.cmd "E:\\shamela"`) to prepare dependencies, run Dart analysis on lib and the manuscript test, and execute draft/export and quick-navigation ranking tests. No GitHub Actions. Tests are added but have not been executed here because Flutter/Dart is unavailable. Existing generated starter tests are not run.

## 0.8.1 — Desktop navigation and diagnostics
- Ctrl+K command palette for book/author lookup and main functions, ranked by normalized title/author match. Up to 40 book matches shown, no catalog exclusions.
- Session-only trail of 100 successful reading positions, keyboard shortcuts with modifiers, scrollable sidebar and compact toolbar, retry failed page loading, local diagnostics report with no automatic transmission.
- No additional runtime dependencies, no data mutations in source library. Source delimiter checks performed; Flutter analysis and Windows interaction tests pending.

The local check suite now includes six tests, including normalized Arabic command ranking. Tests are not yet executed on Windows.

## 0.8.2 — Analyzer cleanup
- Windows user report on 0.8.1: all six tests passed; four invalid_use_of_protected_member warnings from extension methods calling State.setState.
- Route those four updates through a mounted-aware instance member of the State subclass. No lint suppression; local check now treats analyzer warnings as failures (informational lints remain nonfatal).
- No dependency changes or database modifications. The patched version still requires local verification.

## 0.8.3 — Generated desktop workspace cleanup
- Windows report for 0.8.2: scoped analysis found no issues and all six tests passed. VS Code separately reported the generated counter test referencing MyApp and missing flutter_lints in the generated analysis_options.yaml.
- Launcher now synchronizes a project-owned analyzer config without a missing lint-package include, archives only the recognized default counter test to widget_test.dart.bak, and copies the actual tests on every run. Custom tests are not removed. Generated desktop analyzer configuration is managed by the launcher.
- Check-Desktop.cmd now analyzes the entire generated desktop project and runs all tests, not just the selected source/test paths. No analyzer warnings are suppressed; no runtime dependency changes. Windows verification of this patch is pending.

## 0.9.0 — Scientific research gateways
- Quran/exegesis, Hadith and Arabic language gateways, using verified category names from the supplied master.db (738 Quran-related catalog records, 2037 Hadith-related, 471 language-related). Counts are dynamic; no duplication or removal of books. Category choices and favorites form actual book-ID search scopes. The list filter is explicitly separate from scope. The existing multi-scope Lucene search opens with prefilled text and mode; user executes search.
- Cross-search from the selected reader text, retaining original letters and marks in the query input. These are textual search workflows, not verified ayah-ID, isnad, hadith grading, morphological or semantic linkage. Specialized index schemas remain unverified.
- Added two local unit tests for scope mapping/deduplication and selection whitespace normalization, total eight tests. No new dependencies, source DB changes or GitHub Actions. Delimiter checks and catalog SQL verified; Windows analyze/tests and live search pending.

## 0.9.1 — Source-aware reading and scientific index diagnostics
- Reader parsing preserves the existing plain-text extraction while tracking exact character ranges of source-tagged headings. Toggle between styled headings and plain text; no inferred headings or inserted text. Existing search highlighting and selection offsets remain intact. Cache stores parsed page plus ranges, capped at 60 pages.
- Read-only Lucene schema probe for aya/esnad/title/page (counts, field names, index/doc-values types, up to three stored field samples with lengths and numeric IDs only). Java 17 compilation succeeded and compressed payload verified against the local compiled class; no full-text export. Actual index schemas still need the user's report. Timeouts and missing directories handled separately. No new runtime dependencies, no Actions.
- Three new reader parser tests (11 total). Static delimiter checks and Java compilation completed; Windows Flutter tests and live Lucene probe not yet run.

## 0.9.2 — Direct local scientific index readers
- Based on Windows schema report: aya 6236, esnad 45220, title 4064671 and page 7601964 live documents. Read-only helper enumerates stored fields for small aya/esnad indexes (bounded at 100000 live documents), preserves raw body/majma/amiri, searches stored esnad by folded substring or complete ID. Verse UI uses internal IDs only; no inferred surah mapping. Isnad shows raw fields, preserves repeated IDs and checks candidate local page existence before preview without claiming verified linkage or authenticity. Quran-to-tafsir remains lexical search.
- Compiled ScienceReader with javac --release 17, verified compressed payload. Added two parser tests (13 total). No new dependencies, source DB edits or Actions. Real index rendering and Windows tests pending. The extra m_body/n_body fields require analyzer investigation before morphological search.

## 0.10.0 — Shamela Studio redesign, stage 1
- Implements the approved hybrid concept in Flutter, not an HTML webview: warm editorial home with real local covers and live catalog counts, collapsible hierarchical navigation, compact glass-inspired framed workspace, responsive catalog/metadata preview, draggable catalog divider and right-click book actions. All 40 known category IDs are grouped; unknown categories remain in the fallback group. No sample books or fabricated progress.
- Searchable bounded multi-select category popover for catalog and single-category loaded search-result filtering. Full-screen research results with source preview; existing Lucene query logic, scope, filters and opening the original page preserved. Reader toolbar grouped by function with selection context actions. Existing project/profile data format unchanged.
- No new runtime dependencies, Actions, library DB changes or uploads of original books/covers. This is first implementation stage; native blur and complete redesign of older secondary dialogs not included. Static source checks only; Flutter/Windows layout, anchored menus, keyboard focus and real searches need local tests. Added a group mapping test (14 tests total).

Design follow-up: propagate the studio theme to top-level dialogs, preserve catalog scope while reading, add direct science-category scope selection in full-screen search and a narrow-layout preview action. A widget test exercises anchored menu filtering and applying selections (15 tests authored in total). All tests still require local Flutter execution.

## 0.10.1 — Category popover isolation
- User's Windows report for 0.10.0: 14 tests passed, the category popover widget test failed. Full exception details were not supplied. Replace the original MenuAnchor-based implementation with an anchored bounded dialog route whose stateful content owns the filter and draft; cancel or dismiss without applying, apply returns selected IDs, reopen from original selection. Maintains the custom visual appearance and both single/multiple selection modes.
- Retain the original multi-select filtering assertion; add explicit control keys and an RTL viewport, and add a second test for cancel/reopen and single selection. Total 16 tests authored. No disabled tests or analyzer suppressions. Static checks only; local Flutter execution required to confirm the actual failure is resolved. No dependency changes, database changes or Actions.

## 0.11.0 — Reading room and manuscript workspace
- Reader uses a centered paper sheet, adjustable line measure, original title/printed location, reorderable open-book tabs, neighboring tab selection on close, and optional source inspector with searchable actual TOC, exact-page footnotes and saved-book quotations. Existing modal TOC/footnotes remain the fallback for narrow layouts. Reader opens without the catalog by default to prioritize page space; catalog remains available on wide layouts. All original text extraction and book source access unchanged.
- Manuscript workspace: reorderable block outline, inline editing of selected researcher-written headings/paragraphs, immutable quotation cards, styled full draft preview, searchable quotation library and deduplicated citation panel on wide screens. Original save/export format preserved; empty draft blocks cannot be saved/exported. No native window blur, no new dependencies, no database edits or Actions. One additional reorder unit test (17 authored tests total). Windows analysis and rendering require user verification; static delimiter checks only.

Follow-up: reader catalog and source inspector controls have narrow-window fallbacks; reorder selection is updated within the same state mutation. The paper footer identifies its number as a catalog position, not a printed page.

## 0.11.1 — Flutter reorder API compatibility
- Fix the reported analyzer error: ReorderableListView padding requires EdgeInsets, not EdgeInsetsDirectional. Symmetric padding preserves RTL appearance.
- Migrate both book tabs and manuscript outline to onReorderItem, which supplies the final index after removal. Remove the old manual index decrement. Update the existing test for forward/backward moves, last position, invalid indices, singleton and no-op. 17 tests total; local execution pending.
- Requires Flutter SDK supporting onReorderItem (the user's installed SDK reports it as the replacement). No new packages, database changes or Actions.

## 0.12.0 — Visual library and science gateway redesign
- Full-screen visual library, original-cover grid and detailed list, adjustable tile dimensions, live combined multi-category/lecture scope, favorites/registered-PDF/original-cover filters, title/author/relevance sorting, and a source inspector on wide layouts. On smaller layouts a book opens directly. Source metadata and cover data remain local and read-only. Subtle selection/preview transitions, no native acrylic effects.
- Full-screen Quran, Hadith and language gateways with differentiated color/icon, real counts, segmented query modes and searchable category selection; narrow layouts retain scope controls. No new scientific matching claims or query engine changes.
- One new shelf filter and sorting test (18 authored tests). Static delimiter and wiring checks only; Windows analysis, tests and visual validation pending. No new packages, database changes or Actions.

Design follow-up: custom compact top-centered command palette with book/action tabs, ranked primary result and Enter action, real recent books and explicit keyboard hints. Both shelf tap callbacks use explicit control flow; wide grid double-click opens, narrow grid tap opens. Windows verification pending.

## 0.13.0 — Author directory, saved notebook and Studio mark
- Full-screen author directory groups primary author IDs, not display names. Sort by name, source count or recorded death year; lecture scope, title filter, exact-ID book-scoped search and individual book access. Includes authors linked as primary authors to named catalog records, not an exhaustive author table or coauthor index.
- Saved notebook separates quotes and favorite books, filters by project and text, previews original saved text/citation/notes and supports source navigation, copying filtered/all quotes, project assignment, note editing and confirmed deletion. Existing profile data format unchanged. Narrow-screen fallback shows the list and preview separately.
- Original vector Studio mark drawn in Flutter (no external logo or native executable icon changes), reusable editorial banner and panel. Two extra tests (20 authored total). No new packages, DB changes or Actions. Static source review only; Windows Flutter analyzer, tests and visual checks pending.

## 0.13.1 — Author directory analyzer cleanup
- Remove the redundant null assertion and null-aware access in the author directory after Dart flow promotion, at the two lines reported by the user's analyzer. No behavior or dependency changes. Windows analyzer and the existing 20 tests still need local verification.

## 0.14.0 — Studio personalization and startup
- Three complete color palettes (heritage, research, manuscript), light/dark modes, preview before applying, density, motion, reading typeface/size/line spacing/paper and layout controls. Settings apply only on explicit confirmation. Reset restores appearance defaults without deleting research.
- StudioPreferences validates/clamps restored values and preserves optional session tabs. The new settings are included in every profile JSON write, including manuscript save and backup merge; backup export records them while merge intentionally keeps current settings. Existing profile schema unchanged. Session resume is opt-in and restores the last book only if it was among open tabs.
- Startup shows actual initialization stages, failure details and copy diagnostics. Motion option controls theme and shelf transitions. No native window acrylic, no new dependencies, no original library DB writes or GitHub Actions. Added preference round-trip test (21 authored tests). Static review only; Windows analyzer and tests pending.

Follow-up: full-screen project dashboard with searchable project directory, real counts for saved quotes, manuscript blocks, headings and distinct references, tabs for project quotes, saved draft structure and references. Existing export, edit, source jump, project deletion and unlink behavior preserved. A closed recent tab is never resumed; fallback is the last remaining open tab. Narrow layouts have directory/details navigation.

## 0.15.0 — Research results, page requests and portable release
- Results now include loaded-book facets, category counts computed in one pass, source and author sorting, elapsed request time and TXT export of filtered loaded excerpts with original index IDs. Counts and export are explicitly limited to loaded rows, not all index matches. Original Lucene matching and 500-row cap unchanged. Export never overwrites an existing file.
- Concurrent reads of the same page share a single pending request. Existing 60-page LRU retained; diagnostic counters report cache hits, engine reads and shared requests. No unmeasured speed-up claim.
- Runtime SHAMELA_ROOT environment override supported alongside the compile-time fallback. Three additional tests (24 authored). Windows analysis, tests and release build remain local verification steps.

Portable release: `Build-Release.cmd` reuses the checked desktop scaffold, runs analyzer and all tests, builds Windows release, verifies executable/DLL/assets and copies the full runtime to a new ignored `dist` folder. `Launch-Studio.cmd` accepts an alternate existing Shamela root. No installer, signing, original books or Actions. Native Windows visual effects and executable icon not changed. Do not present as a validated production release until locally tested.

Release follow-up: original multi-size ICO (16/32/48/64/128 px) generated from the StudioMark vector and synchronized into the generated Windows runner. Added opt-in per-user `Install-Studio.cmd`, with confirmation, no existing-version overwrite, versioned Start Menu shortcut, optional library path and separate profile. It is a local script-based installer, not signed MSI/MSIX. Windows validation pending. Book-result menu now has book-specific labels and author/ID disambiguation.

Final candidate checklist: see `RELEASE-CHECKLIST.md` for real Windows functional, scientific and packaging acceptance. Search preview now identifies the stored index field and can copy it with the original internal ID; exported results include excluded terms. No claim of exhaustive scientific verification or production certification.

## 0.15.1 — Missing-page diagnosis and visible legacy groups
- User reported exact Lucene document with missing body in book 30100 (المنتخب من حديث شيوخ بغداد). Recompiled PageReader for Java 17; exact-ID retrieval unchanged. Missing or empty body yields a distinct status and stored field lengths. New read-only inspection samples the exact page and nearby catalog IDs, with SQLite schema and printed references, without exposing body text. No fallback to normalized search fields or unrelated pages. Actual source recovery remains pending the diagnostic report; footnotes and PDF remain separately accessible. Java compile and static checks only.
- Direct modern/legacy group toggle in the expanded navigation and compact menu access; the existing 46 legacy names are shown in their mapped order, with actual counts and unavailable groups marked. Membership is current-catalog mapping, not verified historical membership. The top-level folder label كتب البرامج is not treated as a verified category. The user-supplied master.db has 100 primary-author Ibn Taymiyya records, 74 Ibn al-Qayyim, 61 Ibn Abi al-Dunya and 64 al-Albani. No original data modifications.
- 25 authored Flutter tests; live Windows tests and exact index inspection remain pending. No Actions.

## 0.15.2 — Read available foot-only documents without mislabeling
- User inspection of book 30100 confirmed exact documents for internal pages 1–6 (printed 5–10): body missing, foot stored with lengths 617, 1164, 1033, 669, 897, 1145. The semantic role of foot has not yet been compared with the original reader.
- On missing body, automatically read foot via the existing exact-ID ResearchReader call, require count and row ID match, render the available field as a distinctly labeled alternate reading page with font settings and an explicitly labeled copy action. Do not cache it as body, store it as a verified quotation, or substitute another page. Stale requests are discarded by ticket; alternate state cleared on page/book change. Normal body reading unchanged. If no foot is present or retrieval fails, retain the diagnostic UI. Search behavior unchanged.
- One additional test for strict exact-ID field validation (26 authored tests total). Windows run and original-page comparison pending. No changes to original library files, Java helpers, dependencies or Actions.

## 0.15.3 — Full available reading width
- Direct reader toolbar toggle between original paper width and full available reading area, independent of fullscreen/focus or sidebar visibility. Removes the fixed 1100px limit in fill mode, keeps small readable margins, adapts to resizing and the source inspector. Applies to both normal body and clearly labeled foot-only alternate page. Preserves font and line spacing. Setting persisted independently of custom paper width, also available under Reading settings and menu. Existing profiles default to paper mode. 27 authored tests; Windows verification pending. No new dependencies or source database changes.

## 0.15.4 — Persistent page reader and consistent source display
- Java 17 helper opens the local Lucene page index once and processes serialized exact-ID requests over UTF-8/base64 lines, returning body and foot separately. Warmed on startup; old one-shot reader remains fallback. Single process per app, stopped on dispose or transport failure. Neighbor prefetch after successful main reader navigation, bounded existing 60-page cache and separate 60-entry foot-only cache. No measured Windows latency claim; persistent index snapshot requires restarting after official library changes.
- PDF comparison, two-book comparison and search page preview use the same labeled alternate field handling, not raw stack traces as book text. Foot-only snapshots cannot be saved as verified body quotes in preview. PDF files still require actual local matching edition; no download fabricated.
- Arabic font fallback in reader and search, Unicode-safe excerpt boundary and diagnostic for private-use/presentation/bidi/replacement codepoints. No guess at special glyph meanings or text replacement; comparison with original text/font still needed. Two additional tests (29 authored). Java helper compiled locally with --release 17; no Windows Flutter execution or real Lucene index execution here. No database writes or Actions.

## 0.16.0 — Local integrity audit (first phase)
Ctrl+K → مركز سلامة المكتبة. Structural mode reads each catalog book's SQLite page IDs in read-only mode; deep mode opens a separate persistent Lucene reader and checks each catalog-referenced exact page in the selected scope. Empty book ID selects all records. Reports raw stored-field availability, private-use and replacement codepoints, invalid page IDs, category membership and file availability. Deep scan stops on first failed reader request rather than counting unvisited pages as missing; partial reports are explicitly marked. Export JSON contains book metadata and diagnostic IDs, not page text. Cancel after current request. This is a catalog-to-index audit, not a reverse index inventory, duplicate-ID enumeration, semantic proof of body/foot roles or a printed-edition comparison. No source writes, new packages or Actions. Two authored tests, Windows verification pending.

## 0.16.1 — Fast direct index inventory
The supplied 30100 deep audit completed 249/249 pages in 24.78258 seconds: 181 body, 68 foot-only, zero empty/errors/private-use/replacement/invalid IDs. This is the baseline; it does not establish that foot contains the original body.
- New standalone read-only `Audit-Index.cmd 30100` (default scope 30100). Uses bundled Java and Lucene 10.4.0, no Flutter build or installed JDK required. Output UTF-8 TSV in ignored audit-reports folder. Optional second argument is a different Shamela root. Run `Audit-Index.cmd all` only after scoped validation. All-mode traverses live leaf documents sequentially, retaining only per-book counts. Scoped mode selects indexed ID prefix (up to 250,000 hits). Counts classify raw stored body/foot, missing fields, Unicode private-use, replacement, Arabic presentation forms and bidi controls. Presentation forms and bidi controls are diagnostic, not necessarily faults. Whitespace classification may differ for rare control characters. Reports no source text. Full scan progress on stderr every 50,000 documents, report written only after successful scan; cancellation before completion requires restart. Uses a process-local PowerShell execution-policy override, no persistent policy change. No source DB writes or GitHub Actions.
- Java compiled with --release 17, built-in classification self-test passed. Real Lucene 10.4.0 runtime and Windows script execution unverified here; compare 30100 counts before whole-index scan. Counts are live documents, not distinct page IDs; duplicate/orphan IDs and catalog exact matching remain a separate reconciliation step. Existing Flutter audit unchanged.

## 0.16.2 — Targeted exact-ID reconciliation
Full index inventory supplied by user: 7,601,964 live documents, 8,590 distinct book IDs, 748 books with foot-only documents (45,725 total), two empty documents (books 83 and 1144), two entirely foot-only books (615 and 21514). Cross-reference against previously supplied master.db (8,598 records): all indexed book IDs are present in catalog; eight catalog IDs absent in index, including six known missing local files and two further IDs 284 and 23700. Snapshot comparison does not establish exact page coverage or text correctness.
- Integrity center accepts multiple positive book IDs separated by comma, Arabic comma or whitespace, rejects unknown IDs, distinguishes exact-ID missing/duplicate responses from transport failure, and continues after the former. Duplicate means at least two matching live docs (Java's existing top-2 query), not a count of all duplicate documents. Other errors still stop deep scans. Export v2 includes all detected empty/missing/duplicate exact IDs, attempted count and snapshot scope/mode. UI previews first 30 IDs per type. No source database writes or Java binary changes. Catalog-to-index only; extra index IDs require a separate reverse reconciliation. Two added tests (33 authored), Windows analyzer and execution pending.
- Recommended deep scope: 83,1144,284,23700,615,21514,30100. Compare foot-only examples in original reader before any semantic remapping.

## 0.16.3 — Exact-page errors and explicit index coverage
User's seven-book audit completed 10,854 requests in 35.107 seconds: 5,497 matching documents (5,293 body, 202 foot-only, 2 empty), 5,357 absent exact IDs, zero duplicates or transport errors. 23700: 3512/3512 absent; 284: 182/182 absent; 615: 887/917 absent; 21514: 776/830 absent. Empty IDs: 83-39 and 1144-13. These are catalog-to-index findings, not proof that the official library has lost its text. The local reader now rethrows typed exact-count failures without closing the persistent engine or retrying via one-shot Java; a separate Arabic missing/duplicate message is shown. Audit displays structural status separately from index coverage and adds index_coverage to v2 JSON. Two authored tests (35 total); Windows verification pending. No source recovery, file modification, new dependencies or Actions. Next investigate the four book SQLite schemas and original reader behavior before mapping any alternate storage.

## 0.16.4 — Official alias page resolution
The four user-supplied book databases were inspected read-only. All 5,357 previously absent exact IDs correspond exactly to rows in the official `alias(this_id, book_id, page_id)` tables: 23700→1564 (3512), 615 (887 across four source books), 21514 (776 across 21 source books), 284 (182 across eight source books). SQLite quick_check passed for all four; no orphan alias rows. These are intentional links, not missing documents in themselves. Target text availability remains to be validated locally.
- Shared resolver loads page IDs and alias maps read-only, caches up to 48 book snapshots, follows exact links with cycle and depth checks, requires source book file and page row, and never guesses a target. Reading, alternate foot fields, comparisons, PDF text, full-page previews, footnote pane and inspection use the resolved document while preserving requested book/page identity. Citation includes explicit source key and catalog title when linked. Search indexes/TOC search and reverse mapping not expanded yet; original data unchanged. Restart after updating source library to refresh cached mappings.
- Deep integrity audit v3 counts linked pages and successful resolved reads, retains requested IDs for missing/duplicate counts, records invalid link errors and continues when a link is invalid. Structural-only scan does not count aliases. Existing field classification remains separate. One additional authored test (36 total); Dart/Flutter Windows verification pending. No new dependencies or Actions.

## 0.16.5 — Full alias failure diagnostics
User's v3 audit: 5,354 of 5,357 linked pages resolved; 5,438 of 5,441 requested positions recovered across four books, 5,216 body and 222 foot-only, zero empty/missing exact documents/duplicates, three alias errors all in 21514. Elapsed 18.425 seconds. v4 exports every caught StudioAliasException with requested ID, traversal trace and error; no longer loses them after the 12-sample limit. UI previews first 30 and copies all failures. A malformed or duplicate target row for an addressable source page is isolated to that page rather than preventing the entire book from loading; orphan/unaddressable alias rows are outside this traversal and are not validated by it. No fallback or guessed target. Re-run only 21514 and send alias_failures. One authored test (37 total); Windows execution pending. No original DB modifications or Actions. Search alias expansion and semantic validation of foot-only text remain pending.

## 0.16.6 — Exact index verification for terminal alias targets
User v4 report for 21514: 827/830 positions retrieved; the only failures are 21514-672→950-169, 21514-673→950-170 and 21514-829→992-65, whose destinations lack SQLite page rows. This does not establish their existence in Lucene. Resolver now permits an explicit terminal target with no page row as an index candidate only, still requires the target book database, rejects direct requests lacking a page row, malformed/duplicate/cyclic links and addressable orphan aliases. Existing readers require exact unique matching stored document; no guessed page or offset. Citation/inspection labels the metadata discrepancy. v5 report retains target candidates, exact read result and separate index_only_resolved count. One added SQLite fixture test (38 authored); Windows validation pending. Re-run 21514; recovery is not confirmed until the report demonstrates exact document reads. No source database writes, dependencies, or Actions. Search alias support remains pending.

## 0.16.7 — Single-book linked-body search
User v5 audit for 21514 completed 830/830 attempts in 8.48 seconds, 827 retrieved, three explicit terminal destinations absent in both SQLite and Lucene (21514-672→950-169, 21514-673→950-170, 21514-829→992-65), no alias/transport errors or duplicates. Do not guess alternate sources; leave as diagnosed unavailable in this local snapshot.
- Single selected book, body search: if alias rows exist, resolve the exact page IDs in that book, build source-to-requested map, use TermInSetQuery to constrain the existing body term/phrase and exclusion logic. Re-expand returned unique source hits only to the matching requested positions; the exact source ID remains in the result, preview and export. Count is physical source documents, pagination follows loaded source documents (up to 500); multiple requested positions can share a source. Invalid link resolutions counted separately. No search in foot fields, no linked-title expansion or multi-book/global alias expansion yet; direct search remains labeled. Bound of 250,000 candidate positions, no new dependency. Java helper compiled with --release 17 using a compile-time stub of existing ResearchReader signatures (not shipped); actual reflection signatures checked against Lucene 10.4 docs, real index execution and Flutter tests pending. One added authored test (39 total). No source DB changes or Actions.

## 0.16.8 — Multi-book linked body search
Opt-in “تضمين الصفحات المرتبطة” for custom multi-book scopes; normal single-book automatic linked behavior and broad direct searches retained. Includes ordinary local books as well as linked books, merges exact source IDs once, maps source hits only to requested positions, reports skipped link resolutions and missing local book files, caches the per-search plan for loading further results. Limits: 100 selected books and 250,000 requested positions including skipped resolutions; larger scopes require a smaller selection or direct search explicitly, never silent widening. Existing Java exact-ID helper reused. Global linked search, title linking, and foot search not implemented in this release. Two additional authored tests (41 total), Windows execution pending. No source modifications, dependency changes or Actions.

## 0.16.9 — Field-aware page search
Page search offers body, foot, or both. The existing body path remains unchanged; new FieldSearchReader searches the indexed `foot` field with the existing normalization/token rules. Both is an OR of complete queries per field (phrase/all words within a field), not a cross-field phrase. Excluded words are checked in the selected field(s). A unique matching document is returned once, with explicit matched-field flags and separate stored text fields; linked mode maps only to the selected book positions, not unrelated source pages. Direct all-library and selected-book scopes supported, linked scopes use the existing 100-book/250,000-position bound. Results, previews, snippets and exports label the matching field; missing stored text is explicitly marked, never replaced with body. Global alias expansion and linked title searches remain pending. Java compiled against signature stubs of existing helpers, binary transfer verified, not run against actual Lucene; normalization compatibility of foot index needs local testing. One new authored Dart test (42 total). No source data writes or Actions.

## 0.16.10 — Arabic presentation forms
- Unicode-derived mapping of 249 contextual Arabic forms to individual letters or lam-alef only. Original reading, offsets, citations and exports remain unchanged. Unknown private-use characters, religious ligatures, replacement characters and bidi controls are not rewritten. A separate optional preview is available from the existing symbol inspector. Reader/search highlighting and excerpt selection use the same conservative folding while preserving original UTF-16 offsets. Added font fallback to the footnote dialog. This does not change Lucene query tokenization or recover missing glyph meanings. Two new authored tests (44 total); Windows Flutter analysis, tests and actual index validation pending. No source database writes, new dependencies or Actions.

## 0.16.11 — Reader cache reuse
- Keep up to eight immutable page/outline metadata snapshots (at most 20,000 rows per cached book); check local book file existence on each open. Reopen recently visited books without repeated SQLite metadata queries. Restart after library updates, as with existing alias/page caches. Cache up to 100 exact requested-page foot strings, including empty fields, from existing live page responses; reuse in footnotes and share concurrent foot requests, wait for an already running page read before fallback. No change to body/foot distinction, alias resolution, citations or original DB. Diagnostics expose cache hits and last page load duration (including unsuccessful loads). Two authored tests (46 total); Windows build, actual performance and Flutter tests pending. No added dependencies or Actions.

## 0.16.12 — Foreground-first reader queue
- Serialize uncached page requests in a foreground-first queue, with FIFO within each priority. A direct request for an already queued or active prefetch shares its result and promotes its priority. Obsolete queued prefetches are discarded when selected book/page generation changes. A running Java request is not interrupted; its response must be consumed to preserve exact-ID protocol synchronization. Failed reads remain retriable; close discards queued work. Diagnostics show waiting jobs, promotions and discarded work. Existing 60-page cache, alias resolution, footnote cache, citations and one-shot fallback remain unchanged. Fallback reads are also serialized; this avoids parallel Java process contention but can delay concurrent uncached comparisons. Four authored tests (50 total); Windows Flutter analysis/tests and measured latency pending. No new dependencies, source DB writes or Actions.
