CREATE TABLE retail_raw (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    invoice VARCHAR(20),
    stock_code VARCHAR(30),
    description VARCHAR(255),
    quantity VARCHAR(20),
    invoice_date VARCHAR(30),
    price VARCHAR(20),
    customer_id VARCHAR(20),
    country VARCHAR(60),
    source_sheet VARCHAR(20)
) CHARACTER SET utf8mb4;

LOAD DATA LOCAL INFILE 'D:/Projekt Github/dane/retail_2009_2010.csv'  -- ścieżki lokalne należy je podmienić na własne
INTO TABLE retail_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES
(invoice, stock_code, description, quantity, invoice_date, price, customer_id, country)
SET source_sheet = '2009-2010';

LOAD DATA LOCAL INFILE 'D:/Projekt Github/dane/retail_2010_2011.csv'
INTO TABLE retail_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES
(invoice, stock_code, description, quantity, invoice_date, price, customer_id, country)
SET source_sheet = '2010-2011';

-- Kontrola po imporcie

SELECT 
    source_sheet, COUNT(*)
FROM
    retail_raw
GROUP BY source_sheet;

SELECT 
    COUNT(*)
FROM
    retail_raw;
    
SELECT 
    country, LENGTH(country)
FROM
    retail_raw
LIMIT 5;

SELECT 
    *
FROM
    retail_raw
LIMIT 20;

-- Weryfikacja formatu daty. Wycinamy dwa pierwsze znaki i sprawdzamy czy występują wartości większe niż 12
-- W amerykańskim formacie dat by nie występowały bo tam miesiąc jest zapisywany na początku MM/DD/RRRR
SELECT 
    invoice_date
FROM
    retail_raw
WHERE
    SUBSTRING(invoice_date, 1, 2) > '12'
LIMIT 100;
