# Shamela Studio 0.15.0 — local release acceptance

Status: release candidate. The previous 0.14.0 local run reported 21 passing tests. The 24 tests for 0.15.0 are authored, not yet confirmed on Windows.

## Build
- [ ] Run git pull --ff-only from the repository, confirm the current commit.
- [ ] Run Check-Desktop.cmd. Analyzer has no warnings/errors and all 24 tests pass.
- [ ] Run Run-Desktop.cmd and inspect desktop UI at wide and reduced sizes.
- [ ] Run Build-Release.cmd; execute the program from the new dist folder with Flutter closed.
- [ ] Check executable icon, DLLs, PDF display and local library loading.
- [ ] Optionally run Install-Studio.cmd inside that portable release; verify the versioned Start menu shortcut. Existing version folders must not be overwritten.
- [ ] Test alternate library path via Launch-Studio.cmd "E:\shamela" with a real compatible library if available.

## Scientific correctness and UI
- [ ] Compare several actual pages and printed references against the official Shamela.
- [ ] Check search phrase/all/any, exclusion and title-only modes; verify scope against real selected book IDs and confirm loaded facets do not claim full-index counts.
- [ ] Filter by book and category; sort and export loaded excerpts. Compare raw ID and source preview.
- [ ] Check original verse and isnad indexes; no verse-to-commentary linkage, narrator identity or authentication may be inferred from internal IDs.
- [ ] Open several books, reorder tabs, close selected tab, use page navigation, TOC and footnotes.
- [ ] Test all palettes in light and dark, compact rail, font/spacing and reduced motion.
- [ ] Save a quote with source, edit its note, assign it to a project, create a manuscript, export Word/TXT/HTML.
- [ ] Backup and merge on an isolated test profile; check that current data and Studio preferences survive.
- [ ] Enable and disable session restoration; check that closed tabs do not reappear.
- [ ] Compare scanned PDF beside text without implying automatic printed-page matching.
- [ ] Check diagnostic counters for repeated page access. Measure time and memory locally before making performance claims.

## Distribution boundaries
- [ ] No original Shamela books/database/index files, secrets, personal research profile, or user data in distributed folder.
- [ ] Independent unofficial interface label retained.
- [ ] Portable package and script-based install are unsigned. No MSI/MSIX, native acrylic, code signing or automatic update service claimed.
- [ ] No GitHub Actions. Verify and build locally.
