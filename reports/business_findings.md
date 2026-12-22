# Business Findings

## Acquisition Channel Performance

The overall observed session purchase conversion rate was 1.35%, based on 4,848 purchasing sessions out of 360,129 identifiable sessions.

| Recorded acquisition category | Sessions | Purchasing sessions | Purchase rate |
|---|---:|---:|---:|
| Unknown or masked | 119,526 | 1,781 | 1.49% |
| Google organic | 112,678 | 1,250 | 1.11% |
| Direct | 83,459 | 1,079 | 1.29% |
| Store-domain referral | 28,849 | 585 | 2.03% |
| Google CPC | 15,617 | 153 | 0.98% |

### Key Observations

- Google organic is the largest identifiable source-and-medium category, but its purchase conversion rate is below the overall benchmark.
- Store-domain referral has the highest observed purchase rate among identified acquisition categories. Its attribution context requires further investigation.
- Google CPC has the lowest observed purchase rate. Advertising profitability cannot be evaluated without marketing costs and reliable attribution.
- Unknown or masked acquisition records account for 33.19% of sessions and 36.74% of purchasing sessions.

### Device Performance

| Device | Sessions | Purchasing sessions | Purchase rate |
|---|---:|---:|---:|
| Desktop | 208,942 | 2,749 | 1.32% |
| Mobile | 143,185 | 1,995 | 1.39% |
| Tablet | 8,002 | 104 | 1.30% |

Desktop represents the largest traffic volume, while mobile has a slightly higher observed purchase conversion rate.

These findings are descriptive associations. They do not establish causal marketing effectiveness, and the recorded traffic-source fields represent original user acquisition rather than verified individual session attribution.



## Product Performance Analysis

### Product Data Coverage

Across the four ecommerce funnel stages, the dataset
contained 3,509,655 item entries.

After excluding 2,534 entries with unusable product
identifiers, 3,507,121 item entries were retained.

The analytical dataset contained 1,392 distinct raw
product identifiers and 2,836 stage-specific product keys.

### Product Popularity

The most viewed products, ranked by distinct viewing
sessions, were:

- Super G Unisex Joggers: 18,243 sessions.
- Google Navy Speckled Tee: 17,591 sessions.
- Google Zip Hoodie F/C: 17,159 sessions.
- YouTube Icon Tee Grey: 14,205 sessions.
- Google Campus Bike Eco Tee Navy: 14,179 sessions.

Apparel products demonstrated strong representation
among the highest-ranked products by observed viewing
and add-to-cart activity.

Google Navy Speckled Tee recorded the highest number
of add-to-cart sessions, with 4,182 sessions.

### Purchasing Performance

The products with the highest number of observed
purchasing sessions were:

- Google Camp Mug Ivory: 181 sessions.
- Google Heathered Pom Beanie: 177 sessions.
- Google Clear Pen 4-Pack: 141 sessions.
- Google Laptop and Cell Phone Stickers: 141 sessions.
- Google Crew Socks: 136 sessions.

Product rankings were calculated independently for
each ecommerce event stage.

### Product Identifier Limitations

Only four raw product identifiers appeared in both
product viewing and purchasing events.

This represented approximately 0.49% of the 809
distinct purchased product identifiers.

Due to inconsistent identifiers across event stages,
reliable same-product view-to-purchase conversion
could not be established.

Products were therefore evaluated using stage-specific
engagement and purchasing metrics rather than
unsupported product-level conversion rates.

### Product Metadata Quality

Product category inconsistencies were particularly
pronounced in viewing and add-to-cart events.

Of the 426 observed viewing-stage product identifiers,
414 had conflicting category values, representing 97.18%.

Ambiguous and missing metadata were retained as explicit
quality classifications rather than assigned arbitrary
product categories.

### Purchase Quantity Coverage

Of 15,555 retained purchase item entries, 12,213
satisfied conservative purchase quantity eligibility
criteria.

The eligible subset represented 78.51% of retained
purchase item entries and contained 18,087 recorded units.

These quantities do not represent total verified units
sold because records with unusable or repeated
transaction identifiers and conflicting item duplication
were excluded from quantity calculations.

### Business Recommendations

- Investigate product merchandising opportunities
  using observed product popularity rankings.
- Review product availability and merchandising for
  frequently purchased products.
- Improve product identifier consistency across
  ecommerce tracking events.
- Standardize product category classifications.
- Improve transaction identifier quality and
  duplicate purchase event prevention.
- Establish reliable same-product tracking before
  evaluating product-level conversion performance.

### Analytical Limitations

Product-level session counts represent session-product
pairs when aggregated across multiple products.

They must not be interpreted as unique shopping
sessions.

Product-event occurrences are distinct event-product
combinations and are not directly comparable with
raw event counts.

Product rankings measure observed activity within
individual stages, not verified sales performance,
profitability or chronological product conversion.