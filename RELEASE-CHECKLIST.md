# Shamela Studio 0.21.0 — consolidated acceptance

Last confirmed Windows baseline: 0.19.3, 125 tests, clean analyzer. 0.20.0 and 0.21.0 add ten authored tests (135 total), not yet run on Windows.

- [ ] git pull --ff-only; Check-Desktop.cmd (clean analysis and all 135 tests).
- [ ] Run-Desktop.cmd; wide/narrow RTL, fonts, themes, catalog, reader, notes, sessions and backup.
- [ ] Ctrl+K → قياس أداء القراءة; record medians and diagnostics on representative books.
- [ ] Ctrl+K → البحث الممتد; common term with >500 matches, move beyond page 5 and back, compare first pages with direct ordinary search, scope/exclusion/foot/both modes, cancel without loss. No alias expansion or titles in cursor mode. Test index change guard on disposable test index only.
- [ ] Quran index: import a trustworthy local UTF-8 reference file, test exact matching/ambiguous refs, browse by surah:ayah; verify reference edition independently. Hadith and language remain textual workflows.
- [ ] Manuscript: open DOCX with actual footnotes in Word, export PDF using installed Edge/Chrome, verify Arabic shaping, pagination and references, try missing browser/error path. No overwrite. Verify HTML/TXT.
- [ ] Compare body/foot-only/aliases against original reader; three unavailable linked targets and two empty docs remain diagnosed, not fabricated.
- [ ] Build-Release.cmd; run from dist with Flutter closed; check version, alternate path, optional installer, isolated profile backup/restore, runtime libraries and absence of original data in package.

## Still required before 1.0
- Windows acceptance, measured performance and visual review; signed installer and safe update policy, broader machine testing.
- Verified Quran and hadith reference sources, narrator identities, root/derivation analysis, scientific review. Text matches are not verified relationships.
- Cursor pagination for linked aliases and titles, index-level proximity, global alias expansion; direct cursor mode requires real data testing.
- PDF via local browser is implemented; native Flutter PDF shaping and layout validation remain separate if required.
