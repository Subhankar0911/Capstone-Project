# QuickKart: Why Don't Tier-2 Customers Come Back?

SQL capstone (MySQL 8) on a synthetic quick-commerce dataset: 5 tables, ~80,000 rows, Jan to Nov 2026.

**Answer for the CEO:** Pause the 10-store Tier-2 expansion until the five failing Tier-2 stores reach Coimbatore's delivery and stock standard. A Tier-2 customer with a good first order repeats at 64% (Tier-1: 71%), but only 1 in 3 Tier-2 customers gets one.

## Key findings
| | Tier-1 | Tier-2 |
|---|---|---|
| Repeat rate (Q16) | 63.9% | 38.7% |
| Avg delivery minutes | 11.4 | 16.0 |
| Late orders (>15 min) | 12.2% | 53.1% |
| Stock-out rate | 2.6% | 8.9% |
| Good first order | 79.8% | 33.8% |
| Repeat rate after good / bad first order (Q22) | 70.9% / 36.1% | 64.1% / 25.8% |

| Leadership view | Verdict |
|---|---|
| Operations: stores are slow | Supported (5 of 6 Tier-2 stores) |
| Category: stores run out of stock | Supported (same 5 stores) |
| Marketing: WELCOME100 deal-seekers | Secondary factor (about 10 pts) |
| CFO: Tier-2 customers order less | Not supported |

Opportunity (Q28): about **511** extra repeat customers if bad first orders repeated like good ones (about 357 if Tier-2 only matched Tier-1's first-order mix).

## Repository
```
sql/quickkart_solution.sql   all 28 answers + extra evidence queries, each with a one-line result comment
sql/setup_from_csv.sql       optional: builds the database from the CSVs
report/QuickKart_Findings_Report.pdf
charts/                      figures used in the report
```

## How to run
1. Run `quickkart_setup.sql` (or `sql/setup_from_csv.sql`) in MySQL Workbench.
2. Run `sql/quickkart_solution.sql` top to bottom (about 1 minute). Row counts should be 18 / 5,200 / 74 / 19,820 / 55,274.
3. Add your ER-diagram screenshot (Database > Reverse Engineer) here.

## Method notes
* Definitions follow section 4 of the brief; repeat analysis uses signups up to 31 Oct 2026.
* Customer tier = tier of the dark store in the customer's city.
* Two views are created: `vw_first_order_experience` (helper) and `vw_customer_summary` (Q27).
* SQL skills: JOINs, GROUP BY/HAVING, CASE, subqueries, CTEs, ROW_NUMBER, LEAD, RANK, running totals, views.
