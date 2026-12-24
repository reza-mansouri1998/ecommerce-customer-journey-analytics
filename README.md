# E-Commerce Customer Journey & Conversion Analytics

## Project overview

This project reconstructs shopping sessions from Google Analytics 4 event data to understand how visitors reach an online store, interact with products and progress towards a purchase. It combines GoogleSQL in BigQuery with an interactive four-page Power BI report.

**Business objective:** Identify where the recorded shopping journey narrows, which visitor and acquisition groups have different purchase rates, and which products attract activity, while distinguishing genuine behavioral signals from tracking limitations.

## Key findings

| Full-period KPI | Result |
|---|---:|
| Reconstructed sessions | 360,129 |
| Sessions with a recorded purchase | 4,848 |
| Session purchase rate | 1.35% |
| Sessions with a product view | 77,020 |
| Completed ordered shopping journeys | 2,778 |
| Strict view-to-purchase conversion | 3.61% |

- **Shopping journey:** 81.33% of product-view sessions did not reach a qualifying cart addition. Missing cart events on 18 November dates may inflate this observed drop-off. Excluding those dates as a sensitivity check changes strict conversion from 3.61% to 4.45%; this is not a corrected conversion rate.
- **Visitor behavior:** Returning sessions account for 24.98% of visits but 56.89% of purchasing sessions. Their observed purchase rate is 3.07% versus 0.77% for first-observed sessions (approximately 3.96 times higher).
- **Acquisition:** Google organic is the largest identifiable acquisition group (112,678 sessions). Store-domain referral has the highest observed purchase rate among identifiable groups (2.03%). Acquisition is unknown or masked for 33.19% of sessions.
- **Products:** At the purchase stage, the five most active observed products account for 776 of 14,072 session-product pairs (5.51%). Activity is spread across many products; this is not a sales or revenue ranking.

## Power BI dashboard

The original two-page concept was expanded to four focused pages to make every business question easier to read without increasing analytical scope.

| Page | Question answered | Available slicers |
|---|---|---|
| Conversion Funnel | Where does the recorded shopping journey narrow? | Period, device, visitor segment |
| Channel Performance | Which recorded acquisition groups have higher traffic and purchasing rates? | Period, device |
| Customer Behavior | How do first-observed and returning sessions differ? | Period, device |
| Product Performance | Which observed products attract activity within a selected journey stage? | Period, journey stage |

Open the supplied report in Power BI Desktop. The report uses 46 analytical DAX measures and 32 SVG presentation measures, with data-quality qualifications visible on every page.

### Conversion Funnel
![Conversion Funnel](dashboards/01_conversion_funnel.png)

### Channel Performance
![Channel Performance](dashboards/02_channel_performance.png)

### Customer Behavior
![Customer Behavior](dashboards/03_customer_behavior.png)

### Product Performance
![Product Performance](dashboards/04_product_performance.png)

## Business questions

1. How many sessions progress from product view through cart, checkout and purchase in the recorded order?
2. Which recorded acquisition groups bring traffic and have higher purchase rates?
3. How does engagement and purchase behavior differ between first-observed and returning sessions?
4. Which observed products attract activity at each individual journey stage?

## Dataset

Google Merchandise Store GA4 obfuscated e-commerce sample, available in BigQuery as `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`.

Observation period: **November 1, 2020 – January 31, 2021** (92 days). Analytical dates refer to the first observed event date of the reconstructed session. The included CSVs contain aggregated data, not raw user or session identifiers.

| Export | Rows | Grain |
|---|---:|---|
| conversion_funnel.csv | 552 | Date, device, visitor segment |
| channel_performance.csv | 1,376 | Date, recorded acquisition pair/status, device |
| customer_behavior.csv | 552 | Date, device, visitor segment |
| product_performance.csv | 83,275 | Date, event stage, observed product ID |

See the [data dictionary](data/README.md) for all columns and coverage rules.

## Tools and architecture

- **Google BigQuery / GoogleSQL:** event exploration, quality checks, session reconstruction, business analysis and validation.
- **CSV / Power Query:** four aggregated exports loaded into Power BI.
- **Power BI / DAX:** semantic model, metric definitions, interactive report and SVG visualization.
- **Git / GitHub:** source code, reproducibility and portfolio documentation.

```text
Public GA4 events
    → SQL exploration and quality checks
    → Reconstructed sessions and analytical views
    → Four validated CSV exports
    → Power Query and dimensional model
    → DAX measures and four report pages
    → Business findings and recommendations
```

The semantic model contains four fact tables and three shared dimensions (Date, Device and Visitor Segment), with nine one-to-many relationships. Date filters all facts; Device filters funnel, channel and customer; Visitor Segment filters funnel and customer only. Product stage filters product activity only. Facts are not joined to one another.

## Methodology

1. **Exploration:** examine the source schema, event types and date range.
2. **Data quality:** inspect missing identifiers, duplicate risks, acquisition coverage and product metadata.
3. **Session reconstruction:** use retained events and composite observed identifiers to build sessions; assign session dates and visitor segments within the observation period.
4. **Acquisition analysis:** group by recorded source/medium and coverage status, retaining unknown acquisition.
5. **Customer behavior:** compare observed visitor segments, viewing activity and purchasing-session rates.
6. **Product analysis:** rank observed product identities within a single event stage; avoid unsupported cross-stage joins.
7. **Funnel analysis:** require chronological view, cart, checkout and purchase events in the same session.
8. **Validation:** reconcile SQL outputs and exports, then compare Power BI measures and slicer behavior against reference cases.

## KPI definitions

Session purchase rate = purchasing sessions / all sessions.

Strict view-to-purchase conversion = sessions completing the ordered funnel / product-view sessions.

Observed drop-off = sessions not reaching the next qualifying recorded stage / sessions entering the preceding stage. It is not proof of actual abandonment.

Product session counts are distinct session-product-stage combinations, not unique store visits or units sold. The complete [KPI definitions](reports/kpi_definitions.md) explain denominators, coverage and filtered tests.

## Business recommendations

1. Audit cart event instrumentation and recorded acquisition quality before comparing performance or allocating resources.
2. Investigate product-page and cart friction once event coverage is understood.
3. Test onboarding and repeat-visit experiences; higher returning-session purchase rates are observational, not proof of a retention effect.
4. Investigate the context of store-domain referrals before changing marketing strategy.
5. Review a broad set of products within individual stages and improve consistency of product identifiers.

## Limitations

- Eighteen November dates have no recorded cart events despite other purchasing activity.
- Recorded acquisition is user-level and not verified session attribution; unknown/masked values remain included.
- First observed does not mean a confirmed first-ever customer visit.
- The sample is obfuscated and covers only 92 days; events, sessions and visitor identities may be incomplete.
- Product identities are inconsistent across stages, so same-product conversion, verified sales, orders, revenue and total units sold are not supported.
- Month and device comparisons are available through slicers and documented SQL results rather than separate trend or device dashboard pages.

## Repository structure

```text
README.md
.gitignore
dashboards/                  # Four exported PNG report pages
  01_conversion_funnel.png
  02_channel_performance.png
  03_customer_behavior.png
  04_product_performance.png
sql/                         # Eight numbered GoogleSQL scripts
data/                        # Four analytical CSVs and data dictionary
powerbi/
  ecommerce_customer_journey.pbip
  ecommerce_customer_journey.Report/
  ecommerce_customer_journey.SemanticModel/
  ecommerce_customer_journey.pbix
  measures.dax               # Reference export of semantic-model measures
reports/
  business_findings.md
  kpi_definitions.md
  sql_audit.md
  dashboard_validation.md
```

## How to reproduce

### Open the existing report

1. Download the repository and keep the Power BI project folders together.
2. Open `powerbi/ecommerce_customer_journey.pbip` or the separate PBIX in Power BI Desktop.
3. If refreshing or rebuilding, update the four Power Query CSV source paths to your local `data/` directory. The supplied model uses an absolute Windows path from the development machine.
4. Refresh, compare all-period KPIs with the table above, and use the acceptance tests in the [dashboard validation report](reports/dashboard_validation.md).
5. Use All for period and device to view the full study; use purchase as the default product stage. Other device and visitor filters apply only where the data supports them.

### Rebuild the analytical exports

1. In BigQuery, select a project with permission to create the `ecommerce_analytics` dataset in the US location.
2. Run the scripts in numerical order from `01_data_exploration.sql` through `08_data_validation.sql`, with applicable dataset/project references set to your environment.
3. Export the four daily analytical views according to [data/README.md](data/README.md), preserving headers and file names.
4. Confirm the validation results and expected coverage warning, then refresh Power BI from the regenerated CSVs.

## References

- [Public GA4 dataset table identifier and export documentation](data/README.md)
- [SQL and data audit](reports/sql_audit.md)
- [KPI definitions](reports/kpi_definitions.md)
- [Business findings](reports/business_findings.md)
- [Dashboard validation](reports/dashboard_validation.md)
...