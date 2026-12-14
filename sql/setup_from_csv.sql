-- OPTIONAL: builds the quickkart database from the five CSV files (use this if you do not have quickkart_setup.sql).
-- Edit /path/to/csv/ to the folder holding the CSVs (MySQL must allow it: SHOW VARIABLES LIKE "secure_file_priv";).
-- If your CSVs use \n line endings instead of \r\n, change LINES TERMINATED BY accordingly.
DROP DATABASE IF EXISTS quickkart;
CREATE DATABASE quickkart;
USE quickkart;
CREATE TABLE dark_stores (store_id INT PRIMARY KEY, store_name VARCHAR(60), city VARCHAR(40), city_tier VARCHAR(10), opening_date DATE, sku_capacity INT);
CREATE TABLE customers (customer_id INT PRIMARY KEY, customer_name VARCHAR(80), city VARCHAR(40), signup_date DATE, acquisition_channel VARCHAR(40));
CREATE TABLE products (product_id INT PRIMARY KEY, product_name VARCHAR(100), category VARCHAR(50), mrp DECIMAL(10,2), selling_price DECIMAL(10,2), unit_cost DECIMAL(10,2));
CREATE TABLE orders (order_id INT PRIMARY KEY, customer_id INT, store_id INT, order_datetime DATETIME, order_status VARCHAR(15), delivery_minutes INT NULL, coupon_code VARCHAR(20) NULL, discount_amount DECIMAL(10,2), delivery_fee DECIMAL(10,2), customer_rating INT NULL,
 FOREIGN KEY (customer_id) REFERENCES customers(customer_id), FOREIGN KEY (store_id) REFERENCES dark_stores(store_id));
CREATE TABLE order_items (order_item_id INT PRIMARY KEY, order_id INT, product_id INT, quantity INT, unit_price DECIMAL(10,2), item_status VARCHAR(20),
 FOREIGN KEY (order_id) REFERENCES orders(order_id), FOREIGN KEY (product_id) REFERENCES products(product_id));
LOAD DATA INFILE '/path/to/csv/dark_stores.csv' INTO TABLE dark_stores FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\r\n' IGNORE 1 LINES;
LOAD DATA INFILE '/path/to/csv/customers.csv' INTO TABLE customers FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\r\n' IGNORE 1 LINES;
LOAD DATA INFILE '/path/to/csv/products.csv' INTO TABLE products FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\r\n' IGNORE 1 LINES;
LOAD DATA INFILE '/path/to/csv/orders.csv' INTO TABLE orders FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\r\n' IGNORE 1 LINES
 (order_id,customer_id,store_id,order_datetime,order_status,@dm,@cc,discount_amount,delivery_fee,@cr)
 SET delivery_minutes=NULLIF(@dm,''), coupon_code=NULLIF(@cc,''), customer_rating=NULLIF(@cr,'');
LOAD DATA INFILE '/path/to/csv/order_items.csv' INTO TABLE order_items FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\r\n' IGNORE 1 LINES;
