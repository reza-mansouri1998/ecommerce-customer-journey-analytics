# Power BI dashboard validation

## Scope and evidence (23 December 2026)

This report combines the retained SQL/CSV validation results, the supplied DAX query and Power BI screenshots, and a static inspection of the latest project archive. It is not a new execution of Power BI Desktop or BigQuery. The archive and embedded PBIX ZIP containers passed integrity checks; opening and refreshing the PBIX in Desktop remains a local release check.

The eight SQL scripts and four CSV exports are byte-for-byte unchanged from the preceding validated archive. The PBIP contains four report pages, 78 measures (46 analytical and 32 SVG visual), three dimensions, four facts and nine relationships. The regenerated DAX reference is derived from the supplied model, not from manually edited colors in the older reference file.

## Full-period reference and visual checks

| Metric | Expected / displayed |
|---|---:|
| Sessions | 360,129 |
| Purchasing sessions | 4,848 |
| Session purchase rate | 1.35% |
| Funnel views | 77,020 |
| Qualifying carts | 14,380 |
| Qualifying checkouts | 5,187 |
| Completed funnels | 2,778 |
| Strict conversion | 3.61% |
| View-to-cart observed drop-off | 81.33% |
| Cart-to-checkout observed drop-off | 63.93% |
| Checkout-to-purchase observed drop-off | 46.44% |
| Purchasing sessions outside strict funnel | 2,070 |
| Unknown acquisition share | 33.19% |
| Returning sessions | 89,975 |
| First-observed / returning purchase rates | 0.77% / 3.07% |
| Purchase-stage products / pairs / occurrences | 809 / 14,072 / 15,509 |
| Purchase-stage top five pairs / share | 776 / 5.51% |

Displayed results matched the reference in the supplied report views. The overall 100% product-view bar and the filtered 100% bar were visible in the final screenshots after visual correction.

## Filtered acceptance tests

| Page and selection | Reference and visible result |
|---|---|
| Funnel: Dec 2020, mobile, returning | 13,545 sessions; 513 purchasing; 3,517 views; 1,291 carts; 558 checkouts; 361 strict completions; 10.26% strict conversion; 3.79% purchasing rate |
| Channel: Dec 2020, mobile | 52,896 sessions; 850 purchases in sessions; 1.61% purchase rate; 33.05% unknown acquisition |
| Customer: Dec 2020, mobile | 39,351 first-observed sessions, 13,545 returning; 337 and 513 purchasing sessions; 0.86% and 3.79% purchase rates; 0.93 and 1.66 product-view events/session |
| Product: Dec 2020, purchase | 647 observed IDs; 6,397 pairs; 6,739 event-product occurrences; 411 top-five pairs (6.42%) |
| Product: Dec 2020, view_item | 395 IDs; 434,155 pairs; 1,102,890 occurrences; 36,175 top-five pairs (8.33%) |
| Product: Dec 2020, begin_checkout | 674 IDs; 10,584 pairs; 45,026 occurrences; 1,254 top-five pairs (11.85%) |
| Product: Dec 2020, add_to_cart | 763 IDs; 168,069 pairs; 12,220 top-five pairs (7.27%); expected 406,807 occurrences, obscured by the open slicer in the submitted screenshot |

The missing teal 1.66 engagement bar was visible in the corrected Customer Behavior screenshot. The reference DAX query output confirmed 18 known cart-gap dates with 14,658 views and zero qualifying carts, checkouts, or completions; downstream rates with zero denominators were blank. Filter scope was checked with device, visitor segment, acquisition and product stage scenarios. No claim is made that every possible slicer combination has been tested.

## Static release findings

- The PBIP and PBIX are both present. The supplied PBIX is named ecommerce_customer_journey.pbix; the original requested deliverable name was dashboard.pbix.
- The archived Product Performance month slicer is still December 2020, with purchase selected. Reset month to All and keep purchase selected, then resave both files.
- The archived funnel SVG uses the fixed-decimal width format for the initial bar, rather than the later suggested constant-width IF expression. The archived returning engagement width also uses fixed decimals. The screenshots pass both known visual tests, but because the archive still has 27 other optional-decimal SVG width expressions and the exact binary model cannot be inspected here, recheck both fixes after reopening the saved PBIP and PBIX. No model formulas were modified in this documentation package.
- The old measures.dax reference globally replaced slate grey with purple, while the actual model retains slate grey and uses purple in selected Customer Behavior elements. The regenerated reference preserves the actual palette and all model formulas.
- Four CSV source paths are absolute paths on the development machine. Update paths in Power Query when moving the project and refreshing.
- Local .pbi cache/settings should not be committed. The updated .gitignore excludes them; it does not delete existing files or remove any already tracked files.
- No final unfiltered screenshot files were included in the archive. The project owner subsequently reported exporting the four pages to PNG; the new images have not yet been inspected. Store them in the root-level dashboards/ folder and verify that the default filters and bars are correct.

## Release checklist

- [x] SQL/CSV validated and unchanged
- [x] Four analytical components and report pages implemented
- [x] Primary measures and selected filter scenarios checked
- [x] Known missing-bar cases visually corrected in screenshot evidence
- [x] DAX reference synchronized to supplied PBIP
- [x] Business findings, definitions and README updated
- [ ] Reopen saved PBIP and verify both known bar cases
- [ ] Verify December add-to-cart occurrences card = 406,807 with dropdown closed
- [ ] Reset all page filters (Product stage = purchase), select Conversion Funnel as landing page, save
- [ ] Save as dashboard.pbix if using the original required naming; reopen and verify
- [x] Export four PNGs (reported by project owner)
- [ ] Verify the four PNGs in root-level dashboards/ and check the active README preview links
- [ ] Check refresh path instructions and review Git status; publish only when authorized

Phase 11 is functionally implemented with release checks outstanding. Phase 12 findings are documented. Phase 13 documentation is prepared; screenshots, final saved defaults and repository publication remain local tasks.
