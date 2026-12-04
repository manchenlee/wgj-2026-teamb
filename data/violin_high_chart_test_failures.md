# Preexisting High chart test failures

The broader Python chart test run reports two High-only failures:

- `test_generate_violin_chart.ChartGeneratorTests.test_candidate_files_match_deterministic_generation` (`strategy='high'`)
- `test_violin_chart_variant_bank.VariantBankTests.test_shipped_banks_are_reproducible_and_preserve_skeleton` (`strategy='high'`)

The `develop` versions of the High chart and High variant bank record timeline SHA-256 `7cda3f0ed1cf4b0423af8a1cb3e181a64ccd41cfd73be3a177cf6588c63e6063`. The current `data/violin_timeline.json` hashes to `af5f4c870d5a9f2fca5dfe55e51c74761626e4a0b83fee685709f23ecca49367`. Reproduction compares generated charts using the current hash against the stored High files, so the equality assertions fail. This mismatch predates `feat/opt-balance`; the High chart and bank are unchanged in this task.
