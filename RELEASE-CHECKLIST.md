# Shamela Studio 0.90.0 — development preview acceptance

Confirmed baseline: 0.19.3, clean analyzer and 125 passing tests. 141 authored tests in this preview, not yet run on Windows.

- [ ] git pull --ff-only; Check-Desktop.cmd; all 141 tests, no analyzer issues.
- [ ] Run-Desktop.cmd: wide/narrow RTL, menus, fonts, launchpad, reader and profile compatibility; cache-hit pages show without blank state; record actual times.
- [ ] Extended search beyond page 5 and back in page/title indexes; field/scoped/exclusion/cancel/proximity slop cases; titles resolve through titlePageId; verify real Lucene cursor helper, not linked mode.
- [ ] Compare 1–4 sources in each science domain; independently verify lexical results. Import known TSV references and verify positive/negative witnesses, invalid IDs and foot-only pages. Import lexicon forms and search exact scope. Quran reference import and ambiguous matches. Import curated ordered narrator chains, verify shared prefix and distinct IDs with equal names. No claimed grading, automatic root analyzer or certified mappings.
- [ ] Draft templates, undo/redo with typing, save/reopen, Word cover/footnotes, HTML/PDF rendering (Edge/Chrome), no overwritten files.
- [ ] File audit: metadata mismatch counters; missing six books may require original library downloads. Original data read-only.
- [ ] Startup picker on missing master.db; explicit paths and alternate profile; isolated backup/restore. Picker is process-local.
- [ ] Build-Release.cmd; run portable on multiple Windows PCs, install unsigned local version, verify no original books or personal profile shipped.

Remaining 1.0 gates: actual Windows acceptance, visual QA and benchmarks; verified reference datasets and scientific review; actual verification of index-level proximity and global linked pagination; signed installer/updates and distribution review. No automatic updates in this build.
