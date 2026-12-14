-- =====================================================================
--  QuickKart: Why Don't Tier-2 Customers Come Back?
--  SQL Capstone Project  |  MySQL 8.0
--  Author: <Subhankar Dutta>   |   Data: 1 Jan 2026 - 30 Nov 2026
-- =====================================================================
--  How to run: execute quickkart_setup.sql (or setup_from_csv.sql) first,
--  then run this file top to bottom. Every query was tested on MySQL 8.0.
--
--  Conventions used throughout (from section 4 of the brief)
--    * Repeat customer = 2+ delivered orders; repeat rate = repeaters / customers
--    * Repeat analysis uses only customers with signup_date <= 2026-10-31
--    * Late order = delivered AND delivery_minutes > 15
--    * GIV = SUM(quantity * unit_price) of Delivered items
--    * Net sales = GIV - discount_amount, delivered orders only
--    * Customer tier = tier of the dark store in the customer's city
--      (every customer orders from one store, in their own city)
--    * Queries marked [extra] go beyond the 28 questions to test the
--      four leadership views.
-- =====================================================================
USE quickkart;

-- Sanity check: counts must be 18 / 5200 / 74 / 19820 / 55274
SELECT 'dark_stores' AS table_name, COUNT(*) AS row_count FROM dark_stores
UNION ALL SELECT 'customers', COUNT(*) FROM customers
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'orders', COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items;



-- #####################################################################
-- LEVEL 1: UNDERSTAND THE DATA (single table)
-- #####################################################################


-- Q1. Tier-2 dark stores, oldest first
SELECT store_id, store_name, city, opening_date
FROM dark_stores
WHERE city_tier = 'Tier-2'
ORDER BY opening_date ASC;;
-- RESULT: Six Tier-2 stores: five opened 1 Apr 2026 and Coimbatore (RS Puram) a month later on 2 May 2026.


-- Q2. Customers per acquisition channel
SELECT acquisition_channel, COUNT(*) AS customers
FROM customers
GROUP BY acquisition_channel
ORDER BY customers DESC;;
-- RESULT: Instagram Ads (1,433) and Google Ads (1,411) bring ~55% of customers; Offline Pamphlet is tiny (214).


-- Q3. Products sold below MRP with discount % (top 15 shown; remove LIMIT for all)
SELECT product_id, product_name, category, mrp, selling_price,
       ROUND((mrp - selling_price) / mrp * 100, 1) AS discount_pct
FROM products
WHERE selling_price < mrp
ORDER BY discount_pct DESC
LIMIT 15;;
-- RESULT: 47 of 74 products are below MRP (see next query); the deepest discount is only 13.3%, so everyday pricing is not aggressive.


-- Q3 (check). How many products are below MRP
SELECT COUNT(*) AS products_below_mrp, (SELECT COUNT(*) FROM products) AS all_products FROM products WHERE selling_price < mrp;;
-- RESULT: 47 of the 74 products are priced below MRP.


-- Q4. Delivered vs Cancelled orders
SELECT order_status, COUNT(*) AS orders
FROM orders
GROUP BY order_status;;
-- RESULT: 18,959 delivered and 861 cancelled, an overall cancellation rate of 4.3%.


-- Q5. 10 most expensive products in Staples and Personal Care
SELECT product_id, product_name, category, selling_price, mrp
FROM products
WHERE category IN ('Staples', 'Personal Care')
ORDER BY selling_price DESC
LIMIT 10;;
-- RESULT: Aashirvaad Atta 5 kg (Rs 265) is the priciest; both categories mix full-MRP staples and discounted personal care.


-- Q6. Delivered orders in Oct 2026 that took more than 20 minutes
SELECT COUNT(*) AS delivered_orders_over_20_min_oct_2026
FROM orders
WHERE order_status = 'Delivered'
  AND delivery_minutes > 20
  AND order_datetime >= '2026-10-01' AND order_datetime < '2026-11-01';;
-- RESULT: 179 delivered orders in October took over 20 minutes, twice the 10-minute promise.



-- #####################################################################
-- LEVEL 2: JOINS AND AGGREGATION
-- #####################################################################


-- Q7. Orders, delivered orders and cancellation rate % by city
SELECT s.city, s.city_tier,
       COUNT(*) AS total_orders,
       SUM(o.order_status = 'Delivered') AS delivered_orders,
       ROUND(100 * SUM(o.order_status = 'Cancelled') / COUNT(*), 2) AS cancellation_rate_pct
FROM orders o
JOIN dark_stores s ON s.store_id = o.store_id
GROUP BY s.city, s.city_tier
ORDER BY cancellation_rate_pct DESC;;
-- RESULT: Cancellations are a Tier-2 problem: all six Tier-2 cities (6.8% to 11.1%) cancel more than any Tier-1 city (2.1% to 3.6%); Lucknow is worst at 11.1%.


-- Q8. Monthly net sales (Rs lakh) for Tier-1 and Tier-2
WITH order_giv AS (
    SELECT order_id, SUM(quantity * unit_price) AS giv
    FROM order_items
    WHERE item_status = 'Delivered'
    GROUP BY order_id
)
SELECT DATE_FORMAT(o.order_datetime, '%Y-%m') AS order_month,
       ROUND(SUM(CASE WHEN s.city_tier = 'Tier-1' THEN g.giv - o.discount_amount END) / 100000, 2) AS tier1_net_sales_lakh,
       ROUND(SUM(CASE WHEN s.city_tier = 'Tier-2' THEN g.giv - o.discount_amount END) / 100000, 2) AS tier2_net_sales_lakh
FROM orders o
JOIN dark_stores s ON s.store_id = o.store_id
JOIN order_giv g ON g.order_id = o.order_id
WHERE o.order_status = 'Delivered'
GROUP BY order_month
ORDER BY order_month;;
-- RESULT: Tier-2 sales grew from Rs 0.47 lakh (Apr) to Rs 2.23 lakh (Sep) but fell in Oct and Nov, while Tier-1 keeps growing until Oct: Tier-2 volume is not collapsing, it is stalling because new customers do not come back.


-- Q9. Delivery performance by store (slowest first)
SELECT s.store_id, s.store_name, s.city, s.city_tier,
       ROUND(AVG(o.delivery_minutes), 2) AS avg_delivery_min,
       ROUND(100 * AVG(o.delivery_minutes <= 10), 1) AS pct_within_10_min,
       ROUND(100 * AVG(o.delivery_minutes > 15), 1) AS pct_late
FROM orders o
JOIN dark_stores s ON s.store_id = o.store_id
WHERE o.order_status = 'Delivered'
GROUP BY s.store_id, s.store_name, s.city, s.city_tier
ORDER BY avg_delivery_min DESC;;
-- RESULT: TESTS THE OPERATIONS VIEW. Five of six Tier-2 stores average 15.9 to 21.6 minutes with 54% to 91% late orders (Lucknow: 21.6 min, only 0.5% within 10 min); Coimbatore (12.0 min) is as fast as Tier-1.


-- Q10. GIV, gross margin and margin % by category
SELECT p.category,
       SUM(i.quantity * i.unit_price) AS giv,
       SUM(i.quantity * (i.unit_price - p.unit_cost)) AS gross_margin,
       ROUND(100 * SUM(i.quantity * (i.unit_price - p.unit_cost)) / SUM(i.quantity * i.unit_price), 2) AS margin_pct
FROM order_items i
JOIN products p ON p.product_id = i.product_id
WHERE i.item_status = 'Delivered'
GROUP BY p.category
ORDER BY giv DESC;;
-- RESULT: Margins are healthy and similar (20.6% to 23.2%); Dairy & Bread is the largest category by GIV (Rs 10.2 lakh) with the lowest margin, so stock-outs there hurt the most.


-- Q11. Stores with stock-out rate above 5%
SELECT s.store_id, s.store_name, s.city, s.city_tier,
       COUNT(*) AS items,
       SUM(i.item_status = 'Out of Stock') AS out_of_stock_items,
       ROUND(100 * SUM(i.item_status = 'Out of Stock') / COUNT(*), 2) AS stock_out_rate_pct
FROM order_items i
JOIN orders o ON o.order_id = i.order_id
JOIN dark_stores s ON s.store_id = o.store_id
WHERE o.order_status = 'Delivered'
GROUP BY s.store_id, s.store_name, s.city, s.city_tier
HAVING stock_out_rate_pct > 5
ORDER BY stock_out_rate_pct DESC;;
-- RESULT: TESTS THE CATEGORY VIEW. Exactly the same five Tier-2 stores breach 5% (8.9% to 14.0%); no Tier-1 store or Coimbatore does; Lucknow is worst at 14.0%.


-- Q12. Average rating and % of delivered orders rated, by store
SELECT s.store_id, s.store_name, s.city_tier,
       ROUND(AVG(o.customer_rating), 2) AS avg_rating,
       ROUND(100 * COUNT(o.customer_rating) / COUNT(*), 1) AS pct_orders_rated
FROM orders o
JOIN dark_stores s ON s.store_id = o.store_id
WHERE o.order_status = 'Delivered'
GROUP BY s.store_id, s.store_name, s.city_tier
ORDER BY avg_rating;;
-- RESULT: Customers feel the problem: five Tier-2 stores rate 2.8 to 3.6 vs 4.2 to 4.4 for Tier-1 (Lucknow 2.8); rating participation is similar (~59% to 66%) so the gap is real.


-- Q13. Customers who never received a delivered order (first 10 shown)
SELECT c.customer_id, c.customer_name, c.city, c.signup_date, c.acquisition_channel
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id AND o.order_status = 'Delivered'
WHERE o.order_id IS NULL
ORDER BY c.customer_id
LIMIT 10;;
-- RESULT: These customers signed up and ordered, but every order was cancelled.


-- Q13 (count)
SELECT COUNT(*) AS customers_never_delivered
FROM customers c
WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.customer_id AND o.order_status = 'Delivered');;
-- RESULT: 221 customers (4.3%) never received an order.


-- Q14. Coupon performance (delivered orders)
SELECT COALESCE(coupon_code, 'No coupon') AS coupon_code,
       COUNT(*) AS delivered_orders,
       SUM(discount_amount) AS total_discount,
       ROUND(AVG(discount_amount), 2) AS avg_discount,
       SUM(discount_amount > 0) AS orders_discount_applied
FROM orders
WHERE order_status = 'Delivered'
GROUP BY COALESCE(coupon_code, 'No coupon')
ORDER BY total_discount DESC;;
-- RESULT: WELCOME100 was applied on only 696 of 1,450 delivered orders (the rest missed the minimum order value); average discount is Rs 48 vs Rs 30 for WELCOME50. SAVE20 costs the most in total (Rs 80,709).



-- #####################################################################
-- LEVEL 3: SUBQUERIES AND CTEs
-- #####################################################################


-- Q15. Customer segments by delivered orders, Tier-1 vs Tier-2
WITH cust AS (
    SELECT c.customer_id, t.city_tier,
           (SELECT COUNT(*) FROM orders o WHERE o.customer_id = c.customer_id AND o.order_status = 'Delivered') AS delivered_orders
    FROM customers c
    JOIN (SELECT DISTINCT city, city_tier FROM dark_stores) t ON t.city = c.city
),
seg AS (
    SELECT city_tier,
           CASE WHEN delivered_orders = 0 THEN '1. Never delivered'
                WHEN delivered_orders = 1 THEN '2. One-time'
                WHEN delivered_orders BETWEEN 2 AND 4 THEN '3. Regular'
                ELSE '4. Loyal' END AS segment
    FROM cust
)
SELECT segment,
       SUM(city_tier = 'Tier-1') AS tier1_customers,
       SUM(city_tier = 'Tier-2') AS tier2_customers,
       ROUND(100 * SUM(city_tier = 'Tier-1') / (SELECT COUNT(*) FROM seg WHERE city_tier='Tier-1'), 1) AS tier1_pct,
       ROUND(100 * SUM(city_tier = 'Tier-2') / (SELECT COUNT(*) FROM seg WHERE city_tier='Tier-2'), 1) AS tier2_pct
FROM seg
GROUP BY segment
ORDER BY segment;;
-- RESULT: Tier-1 is 37% Loyal (5+ orders) vs 13% in Tier-2; Tier-2 is 55% One-time vs 35% in Tier-1, and 7% never received an order vs 2%.


-- Q16. Repeat rate by tier (signups up to 31 Oct 2026)
WITH cust AS (
    SELECT c.customer_id, t.city_tier,
           (SELECT COUNT(*) FROM orders o WHERE o.customer_id = c.customer_id AND o.order_status = 'Delivered') AS delivered_orders
    FROM customers c
    JOIN (SELECT DISTINCT city, city_tier FROM dark_stores) t ON t.city = c.city
    WHERE c.signup_date <= '2026-10-31'
)
SELECT city_tier,
       COUNT(*) AS customers,
       SUM(delivered_orders >= 2) AS repeat_customers,
       ROUND(100 * SUM(delivered_orders >= 2) / COUNT(*), 2) AS repeat_rate_pct
FROM cust
GROUP BY city_tier
ORDER BY city_tier;;
-- RESULT: THE HEADLINE GAP: Tier-1 repeat rate is 63.9% and Tier-2 is 38.7%, a 25.3 percentage-point gap.


-- Q17. Repeat rate by city
WITH cust AS (
    SELECT c.customer_id, c.city, t.city_tier,
           (SELECT COUNT(*) FROM orders o WHERE o.customer_id = c.customer_id AND o.order_status = 'Delivered') AS delivered_orders
    FROM customers c
    JOIN (SELECT DISTINCT city, city_tier FROM dark_stores) t ON t.city = c.city
    WHERE c.signup_date <= '2026-10-31'
)
SELECT city, city_tier,
       COUNT(*) AS customers,
       SUM(delivered_orders >= 2) AS repeat_customers,
       ROUND(100 * SUM(delivered_orders >= 2) / COUNT(*), 2) AS repeat_rate_pct
FROM cust
GROUP BY city, city_tier
ORDER BY repeat_rate_pct DESC;;
-- RESULT: Coimbatore (50.6%) is the Tier-2 city closest to Tier-1, and it is also the only Tier-2 city with Tier-1-like delivery and stock; Lucknow is lowest at 31.6%. Delhi (55.5%) is the weakest Tier-1 city.


-- Q18. Stores with average delivery time above the company average
SELECT s.store_id, s.store_name, s.city, s.city_tier,
       ROUND(AVG(o.delivery_minutes), 2) AS avg_delivery_min,
       (SELECT ROUND(AVG(delivery_minutes), 2) FROM orders WHERE order_status = 'Delivered') AS company_avg_min
FROM orders o
JOIN dark_stores s ON s.store_id = o.store_id
WHERE o.order_status = 'Delivered'
GROUP BY s.store_id, s.store_name, s.city, s.city_tier
HAVING AVG(o.delivery_minutes) > (SELECT AVG(delivery_minutes) FROM orders WHERE order_status = 'Delivered')
ORDER BY avg_delivery_min DESC;;
-- RESULT: Exactly five stores, all Tier-2, are slower than the 12.6-minute company average; no Tier-1 store and not Coimbatore.


-- Q19. Top 10 most out-of-stock products in Tier-2 stores
SELECT p.product_id, p.product_name, p.category,
       COUNT(*) AS tier2_items_ordered,
       SUM(i.item_status = 'Out of Stock') AS out_of_stock_items,
       ROUND(100 * SUM(i.item_status = 'Out of Stock') / COUNT(*), 1) AS stock_out_rate_pct
FROM order_items i
JOIN orders o ON o.order_id = i.order_id
JOIN dark_stores s ON s.store_id = o.store_id
JOIN products p ON p.product_id = i.product_id
WHERE o.order_status = 'Delivered' AND s.city_tier = 'Tier-2'
GROUP BY p.product_id, p.product_name, p.category
ORDER BY out_of_stock_items DESC, stock_out_rate_pct DESC
LIMIT 10;;
-- RESULT: Eight of the top 10 are Dairy & Bread, two are Fruits & Vegetables: the daily-fresh items customers need most.


-- Q19 (category view). Stock-out rate by category in Tier-2
SELECT p.category,
       COUNT(*) AS tier2_items,
       SUM(i.item_status = 'Out of Stock') AS out_of_stock_items,
       ROUND(100 * SUM(i.item_status = 'Out of Stock') / COUNT(*), 2) AS stock_out_rate_pct
FROM order_items i
JOIN orders o ON o.order_id = i.order_id
JOIN dark_stores s ON s.store_id = o.store_id
JOIN products p ON p.product_id = i.product_id
WHERE o.order_status = 'Delivered' AND s.city_tier = 'Tier-2'
GROUP BY p.category
ORDER BY stock_out_rate_pct DESC;;
-- RESULT: Dairy & Bread (12.2%) and Fruits & Vegetables (11.7%) are about twice any other category; these are exactly the items bought on a first order.



-- #####################################################################
-- LEVEL 4: WINDOW FUNCTIONS AND ROOT CAUSE
-- #####################################################################


-- Q21 (setup). View with every customer's first order and its experience label
CREATE OR REPLACE VIEW vw_first_order_experience AS
WITH ranked AS (
    SELECT o.*, ROW_NUMBER() OVER (PARTITION BY o.customer_id ORDER BY o.order_datetime) AS rn
    FROM orders o
),
first_order AS (SELECT * FROM ranked WHERE rn = 1),
stockout AS (
    SELECT order_id, MAX(item_status = 'Out of Stock') AS had_stock_out
    FROM order_items GROUP BY order_id
)
SELECT c.customer_id, t.city_tier, c.city, c.signup_date, c.acquisition_channel,
       f.order_id AS first_order_id, f.order_datetime AS first_order_time,
       f.order_status AS first_order_status, f.delivery_minutes AS first_delivery_min,
       f.coupon_code AS first_coupon,
       (f.order_status = 'Delivered' AND f.delivery_minutes > 15) AS was_late,
       COALESCE(s.had_stock_out, 0) AS had_stock_out,
       CASE
         WHEN f.order_status = 'Cancelled' THEN 'Bad - Cancelled'
         WHEN f.delivery_minutes > 15 AND s.had_stock_out = 1 THEN 'Bad - Late + Stock-out'
         WHEN f.delivery_minutes > 15 THEN 'Bad - Late'
         WHEN s.had_stock_out = 1 THEN 'Bad - Stock-out'
         ELSE 'Good'
       END AS first_order_experience,
       CASE WHEN f.order_status = 'Delivered' AND f.delivery_minutes <= 15 AND COALESCE(s.had_stock_out,0) = 0
            THEN 'Good' ELSE 'Bad' END AS experience_flag,
       (SELECT COUNT(*) FROM orders d WHERE d.customer_id = c.customer_id AND d.order_status = 'Delivered') AS delivered_orders
FROM customers c
JOIN (SELECT DISTINCT city, city_tier FROM dark_stores) t ON t.city = c.city
JOIN first_order f ON f.customer_id = c.customer_id
LEFT JOIN stockout s ON s.order_id = f.order_id;;
-- RESULT: Helper view reused by Q20b, Q21, Q22, Q28 and the tests; one row per customer, first order = earliest order_datetime, delivered or cancelled.


-- Q20. Repeat rate by the coupon used on the first order (ROW_NUMBER)
WITH ranked AS (
    SELECT o.customer_id, o.coupon_code, o.order_datetime,
           ROW_NUMBER() OVER (PARTITION BY o.customer_id ORDER BY o.order_datetime) AS rn
    FROM orders o
),
first_coupon AS (
    SELECT customer_id, COALESCE(coupon_code, 'No coupon') AS first_order_coupon
    FROM ranked WHERE rn = 1
),
cust AS (
    SELECT c.customer_id, fc.first_order_coupon,
           (SELECT COUNT(*) FROM orders o WHERE o.customer_id = c.customer_id AND o.order_status = 'Delivered') AS delivered_orders
    FROM customers c
    JOIN first_coupon fc ON fc.customer_id = c.customer_id
    WHERE c.signup_date <= '2026-10-31'
)
SELECT first_order_coupon,
       COUNT(*) AS customers,
       SUM(delivered_orders >= 2) AS repeat_customers,
       ROUND(100 * SUM(delivered_orders >= 2) / COUNT(*), 2) AS repeat_rate_pct
FROM cust
GROUP BY first_order_coupon
ORDER BY repeat_rate_pct DESC;;
-- RESULT: TESTS THE MARKETING VIEW, step 1: WELCOME100 first-order customers repeat at only 35.7% vs 55.6% for WELCOME50 and 63.4% for no coupon. This mixes tiers, so see Q20b/Q20c.


-- Q20 [extra]. Repeat rate by tier and first-order coupon
SELECT city_tier, COALESCE(first_coupon,'No coupon') AS first_order_coupon,
       COUNT(*) AS customers,
       ROUND(100*AVG(delivered_orders>=2),2) AS repeat_rate_pct
FROM vw_first_order_experience
WHERE signup_date <= '2026-10-31'
GROUP BY city_tier, COALESCE(first_coupon,'No coupon')
ORDER BY city_tier, repeat_rate_pct DESC;;
-- RESULT: Like for like, Tier-2 WELCOME100 users repeat at 35.7% vs 46.1% for Tier-2 no-coupon: coupons do cost about 10 points (also true in Tier-1: 55.6% vs 69.4%), but Tier-2 customers with no coupon at all (46.1%) are still far below Tier-1 (69.4%).


-- Q20 [extra]. Repeat rate by tier, coupon AND first-order experience
SELECT city_tier, COALESCE(first_coupon,'No coupon') AS first_order_coupon, experience_flag,
       COUNT(*) AS customers,
       ROUND(100*AVG(delivered_orders>=2),2) AS repeat_rate_pct
FROM vw_first_order_experience
WHERE signup_date <= '2026-10-31'
GROUP BY city_tier, COALESCE(first_coupon,'No coupon'), experience_flag
ORDER BY city_tier, first_order_coupon, experience_flag;;
-- RESULT: Coupon is a secondary factor: with a good first order WELCOME100 customers still repeat at 60.3%, with a bad one only 23.3%. Experience moves repeat rate ~37 points, coupon ~9 to 13.


-- Q21. First-order experience per customer (first 10 shown)
SELECT customer_id, city, city_tier, first_order_status, first_delivery_min, had_stock_out, first_order_experience
FROM vw_first_order_experience
ORDER BY customer_id
LIMIT 10;;
-- RESULT: Label is Good, or Bad - Cancelled / Late / Stock-out / Late + Stock-out.


-- Q21 (summary). First-order experience mix by tier
SELECT first_order_experience, city_tier, COUNT(*) AS customers,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY city_tier), 1) AS pct_of_tier
FROM vw_first_order_experience
GROUP BY first_order_experience, city_tier
ORDER BY city_tier, customers DESC;;
-- RESULT: Only 33.8% of Tier-2 customers get a good first order vs 79.8% in Tier-1; 38.5% of Tier-2 first orders are simply late.


-- Q22. Repeat rate by tier x first-order experience (2 x 2)
SELECT city_tier,
       SUM(experience_flag = 'Good') AS good_customers,
       ROUND(100 * AVG(CASE WHEN experience_flag = 'Good' THEN delivered_orders >= 2 END), 2) AS good_repeat_rate_pct,
       SUM(experience_flag = 'Bad') AS bad_customers,
       ROUND(100 * AVG(CASE WHEN experience_flag = 'Bad' THEN delivered_orders >= 2 END), 2) AS bad_repeat_rate_pct
FROM vw_first_order_experience
WHERE signup_date <= '2026-10-31'
GROUP BY city_tier
ORDER BY city_tier;;
-- RESULT: A Tier-2 customer with a good first order repeats at 64.1%, close to Tier-1's 70.9%; a bad first order drops it to 25.8% (Tier-1: 36.1%). The customer is not the problem, the first delivery is.


-- Q22 [extra]. Which kind of bad experience hurts most
SELECT city_tier, first_order_experience, COUNT(*) AS customers,
       ROUND(100 * AVG(delivered_orders >= 2), 2) AS repeat_rate_pct
FROM vw_first_order_experience
WHERE signup_date <= '2026-10-31'
GROUP BY city_tier, first_order_experience
ORDER BY city_tier, repeat_rate_pct DESC;;
-- RESULT: In Tier-2, cancelled (15.3%) and late + stock-out (15.1%) first orders almost kill repeat; late alone gives 28.5%, stock-out alone 41.9%.


-- Q23. Average days between 1st and 2nd delivered order (LEAD)
WITH d AS (
    SELECT o.customer_id, o.order_datetime,
           ROW_NUMBER() OVER (PARTITION BY o.customer_id ORDER BY o.order_datetime) AS rn,
           LEAD(o.order_datetime) OVER (PARTITION BY o.customer_id ORDER BY o.order_datetime) AS next_order_time
    FROM orders o
    WHERE o.order_status = 'Delivered'
)
SELECT t.city_tier,
       COUNT(*) AS customers_with_2nd_order,
       ROUND(AVG(DATEDIFF(d.next_order_time, d.order_datetime)), 1) AS avg_days_1st_to_2nd
FROM d
JOIN customers c ON c.customer_id = d.customer_id
JOIN (SELECT DISTINCT city, city_tier FROM dark_stores) t ON t.city = c.city
WHERE d.rn = 1 AND d.next_order_time IS NOT NULL
  AND c.signup_date <= '2026-10-31'
GROUP BY t.city_tier
ORDER BY t.city_tier;;
-- RESULT: Returning customers return at the same pace in both tiers (11.8 vs 11.2 days), so the issue is whether they return, not how quickly.


-- Q24. Cohort view: % placing a 2nd delivered order within 30 days of the 1st
WITH d AS (
    SELECT o.customer_id, o.order_datetime,
           ROW_NUMBER() OVER (PARTITION BY o.customer_id ORDER BY o.order_datetime) AS rn,
           LEAD(o.order_datetime) OVER (PARTITION BY o.customer_id ORDER BY o.order_datetime) AS next_order_time
    FROM orders o
    WHERE o.order_status = 'Delivered'
),
first_to_second AS (
    SELECT customer_id,
           CASE WHEN next_order_time IS NOT NULL
                 AND next_order_time <= DATE_ADD(order_datetime, INTERVAL 30 DAY) THEN 1 ELSE 0 END AS repeated_in_30d
    FROM d WHERE rn = 1
)
SELECT DATE_FORMAT(c.signup_date, '%Y-%m') AS signup_month,
       t.city_tier,
       COUNT(*) AS customers,
       COALESCE(SUM(f.repeated_in_30d), 0) AS repeated_within_30d,
       ROUND(100 * COALESCE(SUM(f.repeated_in_30d), 0) / COUNT(*), 1) AS pct_repeat_30d
FROM customers c
JOIN (SELECT DISTINCT city, city_tier FROM dark_stores) t ON t.city = c.city
LEFT JOIN first_to_second f ON f.customer_id = c.customer_id
WHERE c.signup_date <= '2026-10-31'
GROUP BY signup_month, t.city_tier
ORDER BY signup_month, t.city_tier;;
-- RESULT: Tier-1 cohorts are stable at 57% to 61%; Tier-2 cohorts sit at 33% to 40% in every signup month: it is a steady structural gap, not a one-month event, and it has not improved since launch.


-- Q25. Store ranking by repeat rate within tier (RANK)
WITH cust_store AS (
    SELECT o.customer_id, MIN(o.store_id) AS store_id,
           SUM(o.order_status = 'Delivered') AS delivered_orders
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE c.signup_date <= '2026-10-31'
    GROUP BY o.customer_id
),
store_rate AS (
    SELECT s.store_id, s.store_name, s.city, s.city_tier,
           COUNT(*) AS customers,
           SUM(cs.delivered_orders >= 2) AS repeat_customers,
           ROUND(100 * SUM(cs.delivered_orders >= 2) / COUNT(*), 2) AS repeat_rate_pct
    FROM cust_store cs
    JOIN dark_stores s ON s.store_id = cs.store_id
    GROUP BY s.store_id, s.store_name, s.city, s.city_tier
)
SELECT city_tier,
       RANK() OVER (PARTITION BY city_tier ORDER BY repeat_rate_pct DESC) AS rank_in_tier,
       store_id, store_name, city, customers, repeat_customers, repeat_rate_pct
FROM store_rate
ORDER BY city_tier, rank_in_tier;;
-- RESULT: Coimbatore ranks first in Tier-2 (50.6%) and Lucknow last (31.6%); in Tier-1 Delhi's Saket (53.4%) and Rohini (57.5%) are weakest.


-- Q26. Monthly net sales with running total by tier
WITH order_giv AS (
    SELECT order_id, SUM(quantity * unit_price) AS giv
    FROM order_items WHERE item_status = 'Delivered' GROUP BY order_id
),
monthly AS (
    SELECT s.city_tier, DATE_FORMAT(o.order_datetime, '%Y-%m') AS order_month,
           SUM(g.giv - o.discount_amount) AS net_sales
    FROM orders o
    JOIN dark_stores s ON s.store_id = o.store_id
    JOIN order_giv g ON g.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY s.city_tier, order_month
)
SELECT city_tier, order_month, net_sales,
       SUM(net_sales) OVER (PARTITION BY city_tier ORDER BY order_month) AS running_net_sales,
       ROUND(SUM(net_sales) OVER (PARTITION BY city_tier ORDER BY order_month) / 100000, 2) AS running_net_sales_lakh
FROM monthly
ORDER BY city_tier, order_month;;
-- RESULT: Tier-2 has earned Rs 12.5 lakh cumulative vs Rs 38.9 lakh for Tier-1; Tier-2 monthly sales have slipped for two months (Rs 2.23 lakh in Sep to 1.97 lakh in Nov).


-- Q27 (setup). View vw_customer_summary, one row per customer
CREATE OR REPLACE VIEW vw_customer_summary AS
SELECT c.customer_id, c.city, t.city_tier, c.signup_date, c.acquisition_channel,
       COUNT(o.order_id) AS total_orders,
       COALESCE(SUM(o.order_status = 'Delivered'), 0) AS delivered_orders,
       MIN(o.order_datetime) AS first_order_time,
       MAX(o.order_datetime) AS last_order_time,
       ROUND(AVG(o.delivery_minutes), 2) AS avg_delivery_min,
       ROUND(AVG(o.customer_rating), 2) AS avg_rating
FROM customers c
JOIN (SELECT DISTINCT city, city_tier FROM dark_stores) t ON t.city = c.city
LEFT JOIN orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.city, t.city_tier, c.signup_date, c.acquisition_channel;;
-- RESULT: Created view with total/delivered orders, first and last order time, average delivery minutes and rating.


-- Q27 (check). Sample rows from the view
SELECT * FROM vw_customer_summary ORDER BY customer_id LIMIT 5;;
-- RESULT: Quick look at the view output.


-- Q27. Repeat rate by tier and acquisition channel (from the view)
SELECT city_tier, acquisition_channel,
       COUNT(*) AS customers,
       SUM(delivered_orders >= 2) AS repeat_customers,
       ROUND(100 * SUM(delivered_orders >= 2) / COUNT(*), 2) AS repeat_rate_pct
FROM vw_customer_summary
WHERE signup_date <= '2026-10-31'
GROUP BY city_tier, acquisition_channel
ORDER BY city_tier, repeat_rate_pct DESC;;
-- RESULT: Instagram Ads is the weakest channel in both tiers (57.7% Tier-1, 35.8% Tier-2); Offline Pamphlet customers repeat best; channel gaps among the larger channels (about 7 to 10 points) are smaller than the tier gap (25 points).


-- Q28. Sizing the opportunity
WITH r AS (
    SELECT experience_flag, COUNT(*) AS customers,
           SUM(delivered_orders >= 2) AS repeaters,
           SUM(delivered_orders >= 2) / COUNT(*) AS rate
    FROM vw_first_order_experience
    WHERE city_tier = 'Tier-2' AND signup_date <= '2026-10-31'
    GROUP BY experience_flag
)
SELECT b.customers AS tier2_bad_first_order_customers,
       b.repeaters AS actual_repeaters_bad,
       ROUND(100 * b.rate, 2) AS bad_repeat_rate_pct,
       ROUND(100 * g.rate, 2) AS good_repeat_rate_pct,
       ROUND(b.customers * g.rate, 0) AS expected_repeaters_if_good_rate,
       ROUND(b.customers * g.rate - b.repeaters, 0) AS extra_repeat_customers,
       (SELECT COUNT(*) FROM vw_first_order_experience WHERE city_tier='Tier-2' AND signup_date <= '2026-10-31') AS tier2_customers_total,
       ROUND(100 * (b.customers * g.rate - b.repeaters) / (SELECT COUNT(*) FROM vw_first_order_experience WHERE city_tier='Tier-2' AND signup_date <= '2026-10-31'), 1) AS repeat_rate_uplift_pts
FROM r b JOIN r g ON b.experience_flag = 'Bad' AND g.experience_flag = 'Good';;
-- RESULT: If the 1,335 Tier-2 customers with a bad first order had repeated at the good-order rate (64.1% instead of 25.8%), QuickKart would have about 511 extra repeat customers, lifting Tier-2 repeat rate from 38.7% to about 64.1%.


-- Q28 [extra]. How much of the tier gap is explained by first-order experience
WITH t AS (
    SELECT city_tier,
           AVG(experience_flag='Good') AS good_share,
           AVG(CASE WHEN experience_flag='Good' THEN delivered_orders>=2 END) AS good_rate,
           AVG(CASE WHEN experience_flag='Bad'  THEN delivered_orders>=2 END) AS bad_rate,
           AVG(delivered_orders>=2) AS overall_rate,
           COUNT(*) AS n
    FROM vw_first_order_experience
    WHERE signup_date <= '2026-10-31'
    GROUP BY city_tier
)
SELECT ROUND(100*t1.overall_rate,2) AS tier1_repeat_pct,
       ROUND(100*t2.overall_rate,2) AS tier2_repeat_pct,
       ROUND(100*(t1.overall_rate-t2.overall_rate),2) AS total_gap_pts,
       ROUND(100*(t1.good_share*t2.good_rate+(1-t1.good_share)*t2.bad_rate),2) AS tier2_repeat_at_tier1_experience_mix,
       ROUND(100*((t1.good_share*t2.good_rate+(1-t1.good_share)*t2.bad_rate)-t2.overall_rate),2) AS gap_closed_by_experience_pts,
       ROUND(100*((t1.good_share*t2.good_rate+(1-t1.good_share)*t2.bad_rate)-t2.overall_rate)/(t1.overall_rate-t2.overall_rate),0) AS pct_of_gap_explained
FROM t t1 JOIN t t2 ON t1.city_tier='Tier-1' AND t2.city_tier='Tier-2';;
-- RESULT: If Tier-2 had Tier-1's mix of good first orders its repeat rate would be 56.4%, which closes 17.8 of the 25.3-point gap (70%).



-- #####################################################################
-- TESTING THE FOUR LEADERSHIP VIEWS [extra evidence queries]
-- #####################################################################


-- View 1 - Head of Operations: delivery speed by tier
SELECT s.city_tier,
       COUNT(*) AS delivered_orders,
       ROUND(AVG(o.delivery_minutes),2) AS avg_delivery_min,
       ROUND(100*AVG(o.delivery_minutes<=10),1) AS pct_within_10,
       ROUND(100*AVG(o.delivery_minutes>15),1) AS pct_late
FROM orders o JOIN dark_stores s ON s.store_id=o.store_id
WHERE o.order_status='Delivered'
GROUP BY s.city_tier;;
-- RESULT: SUPPORTED: Tier-2 averages 16.0 min vs 11.4 and 53.1% of orders are late vs 12.2%, but only in 5 of 6 stores (see Q9).


-- View 2 - Head of Category: stock-outs by tier
SELECT s.city_tier, COUNT(*) AS items,
       SUM(i.item_status='Out of Stock') AS oos_items,
       ROUND(100*SUM(i.item_status='Out of Stock')/COUNT(*),2) AS stock_out_rate_pct
FROM order_items i JOIN orders o ON o.order_id=i.order_id JOIN dark_stores s ON s.store_id=o.store_id
WHERE o.order_status='Delivered' GROUP BY s.city_tier;;
-- RESULT: SUPPORTED: stock-out rate is 8.85% in Tier-2 vs 2.62% in Tier-1, concentrated in Dairy & Bread and Fruits & Vegetables (Q19).


-- Views 1 and 2 - Tier-2 store comparison: good first orders vs repeat rate
SELECT s.city, s.store_name,
       ROUND(100*AVG(v.experience_flag='Good'),1) AS pct_good_first_order,
       ROUND(100*AVG(v.delivered_orders>=2),1) AS repeat_rate
FROM vw_first_order_experience v JOIN orders o ON o.order_id=v.first_order_id JOIN dark_stores s ON s.store_id=o.store_id
WHERE v.signup_date<='2026-10-31' AND v.city_tier='Tier-2'
GROUP BY s.city, s.store_name ORDER BY pct_good_first_order;;
-- RESULT: The store-level pattern is a dose-response: the share of good first orders (7.7% Lucknow ... 64.6% Coimbatore) lines up with repeat rate (31.6% ... 50.6%).


-- View 4 - CFO: do Tier-2 customers simply order less? (order value and frequency)
WITH og AS (SELECT order_id, SUM(quantity*unit_price) giv FROM order_items WHERE item_status='Delivered' GROUP BY order_id)
SELECT s.city_tier,
       COUNT(DISTINCT o.customer_id) AS active_customers,
       COUNT(*) AS delivered_orders,
       ROUND(AVG(g.giv),1) AS avg_giv_per_order,
       ROUND(AVG(g.giv-o.discount_amount),1) AS avg_net_per_order,
       ROUND(COUNT(*)/COUNT(DISTINCT o.customer_id),2) AS orders_per_customer
FROM orders o JOIN dark_stores s ON s.store_id=o.store_id JOIN og g ON g.order_id=o.order_id
WHERE o.order_status='Delivered' GROUP BY s.city_tier;;
-- RESULT: NOT SUPPORTED AS A CAUSE: basket size is only 5% lower (Rs 270 vs 285 GIV); the lower orders-per-customer (2.4 vs 4.8) is a result of lower repeat, and Tier-2 repeaters still order 4.6 times (H3b); a good first order brings Tier-2 to within 7 points of Tier-1 (Q22).


-- View 4 - CFO: orders per repeat customer
SELECT v.city_tier, COUNT(*) customers, ROUND(AVG(delivered_orders),2) avg_delivered_orders_if_repeat
FROM vw_first_order_experience v WHERE signup_date<='2026-10-31' AND delivered_orders>=2 GROUP BY v.city_tier;;
-- RESULT: Tier-2 customers who do come back are active (avg 4.55 delivered orders vs 7.18 in Tier-1).


-- View 3 - Marketing: how often was the welcome discount actually applied on first orders?
SELECT s.city_tier, COALESCE(o.coupon_code,'none') cc, COUNT(*) first_orders, ROUND(AVG(o.discount_amount>0)*100,1) pct_discount_applied
FROM orders o JOIN dark_stores s USING(store_id)
JOIN (SELECT customer_id, MIN(order_datetime) mt FROM orders GROUP BY customer_id) f ON f.customer_id=o.customer_id AND f.mt=o.order_datetime
GROUP BY 1,2;;
-- RESULT: Only 43.7% of Tier-2 first orders with WELCOME100 actually received the discount (orders below the minimum value get Rs 0), vs 58.6% for WELCOME50 in Tier-1.


-- View 3 - Marketing: did the coupon attract customers with worse first orders?
SELECT v.city_tier, v.first_coupon, ROUND(100*AVG(v.experience_flag='Good'),1) pct_good, COUNT(*) n
FROM vw_first_order_experience v WHERE signup_date<='2026-10-31' GROUP BY 1,2;;
-- RESULT: WELCOME100 users got a good first order only 33.4% of the time, the same as Tier-2 no-coupon customers (33.6%): the coupon did not cause the bad experience.
