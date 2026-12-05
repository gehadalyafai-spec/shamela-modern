# Shamela Studio 0.99.9 — final candidate acceptance

Baseline: user reported all 0.90.0 automated checks passed (141 authored tests). User reported 8/8 local engine acceptance on 0.99.0 (2026-12-05, الحمد لله). This candidate contains 177 authored tests; Windows analyzer and complete test suite still pending.

- [ ] git pull --ff-only; Check-Desktop.cmd; analyzer clean and all 177 tests.
- [x] 0.99.0 baseline: 8/8 actual engine checks succeeded with the reported query and sample.
- [ ] 0.99.1 dashboard and cached search: first page, next page, return to cached first, refresh from index, repeat after TTL. Ctrl+K > فحص تكامل محرك المكتبة; run a common phrase; copy report; investigate failures and repeat inconclusive tests with a suitable term. Actual bridge bytes, body cursor, next/previous, scope, sample read, title mapping, slop.
- [ ] Wide/narrow RTL, navigation groups, scientific launchpad, fonts, light/dark and reading focus. Measure real reader performance. Rapid page navigation, normal exit/reopen, explicit saves.
- [ ] Remember alternate valid library, restart without explicit argument, verify isolated profile, explicit path precedence, disconnected drive and invalid root retry.
- [ ] Draft recovery: edit a draft, wait for checkpoint, terminate app, reopen project, recover or discard; no replacement until explicit Save; blank editable paragraphs, rollback, full SQLite snapshot. Test normal save/close and Word/PDF/HTML exports.
- [ ] Source comparison, imported verse/source/lexicon/narrator TSV, positive/negative witnesses, ambiguous references. No automated grading or root inference. Verified reference datasets not bundled.
- [ ] Library file metadata mismatch audit, original SQLite/index read-only, original six missing books may require official download.
- [ ] Build-Release.cmd; Verify-Release.cmd; copy package, change a test copy file, verify rejection; restore by rebuilding; install verified package and verify destination. Test portable on other Windows computers. No books or user profile bundled.
- [ ] Final visual QA, performance benchmarks, tested Windows package, licensing/distribution review, independent trustworthy signing/update mechanism before public 1.0 release. Global linked alias pagination and curated scientific datasets remain future work. Local hashes are not signatures.

- [ ] 0.99.2: 154 authored tests. Check gallery and sidebar at various sizes; book 297 printed pages 3, 7, 8; distinguish caption-only from explicit local image reference; no redundant retry and correct provenance. Validate actual image storage before claiming complete support.

- [ ] 0.99.3: main continuous reader, single-page toggle, current position/tab/footnotes sync, outline rail and library toggle, slider release, tab switching, focus, narrow layouts, heritage/modern presets. Book 297 printed page 14 heading punctuation; inspect raw markup if still split. Images/foot-only compare with single-page reader. No new dependencies. 159 authored tests; check nearest heading page highlight and exact single-page inspection of images.

- [ ] 0.99.4: cold/retained book metadata open, long book and large outline, lazy scrolling, seek in mounted cards and across windows, cancellation while switching books, toolbar response, profile persistence after idle/normal close. Compare actual performance; inspect diagnostics. 161 authored tests.

- [ ] 0.99.5: validate saved datasets reopen/remove/replace and full backup; compare Debug and optimized Release frame samples using same book and actions; verify DOCX in Word and PDF in viewer; corrupt output and verify rejection; verify optimized build lock preflight. 166 authored tests; actual Windows execution pending.

- [ ] CursorSession: compare first/second/back pages and total/version/IDs against one-shot cursor on actual Lucene for body, foot, title, near, excluded terms and scoped books; cancel/refresh/close; fallback and version-change behavior. Packed helper structurally checked; runtime acceptance pending.

- [ ] Acceptance stage 9: actual parity with the independent cursor first/second/back; do not approve the experimental session on structural Java compilation alone.

- [ ] 0.99.6: actual Tafsir al-Qayyim printed page 360 and several other books, original ligature vs visible full Basmala, selection offsets, copied citations, red inline source styling, dark paper. If still incomplete, collect raw typography evidence; no unverified legacy mappings. 168 authored tests pending.

- [ ] 0.99.7: compare Tafsir al-Qayyim outline roots and Al-Isra branch against original app, manually collapse/expand, current path following, full outline search, missing/cyclic parents, narrow and scaled UI. 170 authored tests, Windows verification pending.

- [ ] 0.99.8: compare book 23606 printed page 360 after newline and symbol styling; roots-only vs active branch; preserve cross-surah source parent and citation selection. 172 authored tests, Windows pending.

- [ ] 0.99.9: read-only snapshot inspection, reject unrelated DB, compare research counts and restore using a separate test profile; export one direct search page and verify source fields and no-overwrite. Review datasets and readiness center. 177 authored tests, actual Windows execution pending.

- [ ] Honorifics: toggle full text vs source glyphs in both reading modes, copy with exact source offsets across multiple ligatures; test PUA unchanged. 177 authored tests.

- [ ] Verify formatted span cache invalidation on font, heading/color, highlight, honorific toggle, new range/retry; package Arabic guide and manifest. 177 authored tests.
