# Product polish CI artifact retention

The product-polish workflow now specifies the retention periods below. This note preserves the rationale and representative measurement for that retention change; it is not a report of current account billing or a guarantee about artifacts from another workflow. The change does not retroactively modify existing artifacts.

A representative successful run, 51851647238 at commit 40b8496, uploaded:

| Artifact | compressed bytes in representative run | Configured retention |
|---|---:|---:|
| tweak | 178,460 | 7 days |
| glass-preview | 6,117,532 | 1 day |
| actual-panel-preview | 23,511,531 | 1 day |
| glass-compatibility-probe | 3,766,876 | 1 day |

The three visual artifacts were 33,395,939 bytes combined (99.47% of this run's artifact bytes). Keeping that evidence for one day rather than seven reduces storage-time by about 200 MB-days per equivalent run, or approximately 85% of the representative steady-state artifact storage at unchanged run cadence. This is a storage-time estimate, not an invoice, and excludes the new compact archive. The extra archive contains only 22 short result records, A/B JSON/plist/TXT and a tiny log-count text; its exact compressed size is not part of this representative measurement.

All existing uploads keep their names, contents and failure behavior; review/download the full screenshots within one day. The actual production dylib remains available for seven days. A small separate `validation-summary` retains panel assertion records, counts of Auto Layout warning/assertion lines in the captured simulator log (or an unavailable marker), and A/B numerical/metadata/not-covered evidence for seven days without duplicating PNG files or the full raw runtime log. The full synthetic simulator runtime log remains in the original one-day panel artifact; this is not the user's application log. Workflow job logs are not changed. If independent visual review requires older full screenshots, explicitly retain the evidence outside this short-lived workflow archive before it expires.

This retention configuration does not remove existing artifacts or reduce GitHub-hosted macOS runner time. Account billing and allowances must be checked independently when estimating costs. GitHub supports custom per-artifact retention via `retention-days`: https://docs.github.com/en/actions/tutorials/store-and-share-data
