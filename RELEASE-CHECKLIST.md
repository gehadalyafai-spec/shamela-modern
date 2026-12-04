# Shamela Studio 0.20.0 — consolidated local acceptance

Baseline: user confirmed 0.19.3 clean analyzer and 125 passing tests on Windows. New 0.20.0 has 130 authored tests, not yet run locally. Not a 1.0 release.

## One acceptance run
- [ ] git pull --ff-only; Check-Desktop.cmd (no analyzer errors/warnings; all 130 tests pass).
- [ ] Run-Desktop.cmd: test wide/narrow UI, Arabic fonts, all themes, category menu, saved sessions and continuous reading.
- [ ] Compare exact page text, printed references, foot-only records and alias source with official reader. Recheck three known unavailable linked destinations, two empty documents, and missing local files without inventing text.
- [ ] Check phrase/all/any, title/body/foot/both, scopes, excluded terms, cancel, grouped results and proximity order (loaded stored fields only). Test large queries, repeated searches, cold and warm page opens; record elapsed time and memory using diagnostics. Run Ctrl+K → قياس أداء القراءة in representative books and copy actual results.
- [ ] Science presets preserve exact scope; verse exact match preserves stored source. No verified Quran verse-to-tafsir mapping, narrator identification or morphology claimed.
- [ ] Create a research project; export DOCX with and without footnotes. Open in Word and inspect actual footnotes, RTL, headings and references. Check HTML/TXT exports and PDF via browser print. Native PDF export not implemented.
- [ ] Verify backup and merge on isolated profile; full SQLite snapshot recovery with app closed, no source DB replacement.
- [ ] Build-Release.cmd; launch from dist without Flutter running; test local PDF and alternate library path. Verify version 0.20.0, runtime DLLs, unsigned per-user install and versioned shortcut.
- [ ] Verify no original books/indexes, personal profile or secrets in distribution. No CI, signing, automatic update or claim of official affiliation.

## Remaining 1.0 gates
- Real performance benchmarks and visual QA on Windows; no invented timings.
- Verified Quran mapping and specialized hadith/narrator and morphology datasets; independent scientific review. Keep lexical search distinct from verified linkage.
- True index-level proximity, bounded cursor pagination beyond 500 source hits, global alias expansion; validate Lucene helper changes with actual indexes.
- Native PDF export with Arabic shaping; update/install strategy and wider machine acceptance.
- User documentation and final distribution/legal review before public release.
