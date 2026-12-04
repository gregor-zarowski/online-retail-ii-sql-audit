-- Zbadanie maksymalnej długości wartości użytej w konkretnej kolumnie aby dostosować odpowiednią liczbę znaków w CHAR
SELECT 
    MAX(CHAR_LENGTH(TRIM(invoice))),
    MAX(CHAR_LENGTH(TRIM(stock_code))),
    MAX(CHAR_LENGTH(TRIM(description))),
    MAX(CHAR_LENGTH(TRIM(customer_id))),
    MAX(CHAR_LENGTH(TRIM(country)))
FROM retail_raw;
    
CREATE TABLE retail_clean AS SELECT id,
    source_sheet,
    CAST(TRIM(invoice) AS CHAR (10)) AS invoice,
    CAST(TRIM(stock_code) AS CHAR (15)) AS stock_code,
    CAST(TRIM(description) AS CHAR (100)) AS description,
    CAST(quantity AS SIGNED) AS quantity,
    STR_TO_DATE(invoice_date, '%d/%m/%Y %H:%i') AS invoice_date,
    CAST(price AS DECIMAL (10 , 2 )) AS price,
    CAST(NULLIF(TRIM(customer_id), '') AS CHAR (10)) AS customer_id,
    CAST(TRIM(country) AS CHAR (30)) AS country FROM
    retail_raw;

-- Sprawdzenie poprawności przetworzonych danych
SELECT 
    COUNT(*)
FROM
    retail_clean;
    
SELECT 
    COUNT(*)
FROM
    retail_clean
WHERE
    customer_id IS NULL;

-- Tworzenie flag
SET SQL_SAFE_UPDATES = 0;

ALTER TABLE retail_clean
ADD COLUMN cancel TINYINT DEFAULT 0,
ADD COLUMN guest TINYINT DEFAULT 0,
ADD COLUMN badprice TINYINT DEFAULT 0,
ADD COLUMN badqty TINYINT DEFAULT 0,
ADD COLUMN nonprod TINYINT DEFAULT 0,
ADD COLUMN dupli TINYINT DEFAULT 0,
ADD COLUMN overlap TINYINT DEFAULT 0;

UPDATE retail_clean 
SET 
    cancel = 1
WHERE
    invoice LIKE 'C%';

UPDATE retail_clean 
SET 
    guest = 1
WHERE
    customer_id IS NULL;

UPDATE retail_clean 
SET 
    badprice = 1
WHERE
    price <= 0;

UPDATE retail_clean 
SET 
    badqty = 1
WHERE
    quantity <= 0 AND invoice NOT LIKE 'C%';

-- Sumy kontrolne
SELECT 
    SUM(cancel), SUM(guest), SUM(badprice), SUM(badqty)
FROM
    retail_clean;

UPDATE retail_clean 
SET 
    nonprod = 1
WHERE
    LEFT(stock_code, 1) NOT BETWEEN '0' AND '9';

SELECT 
    SUM(nonprod)
FROM
    retail_clean;

-- Duplikaty w arkuszach
WITH numeracja AS (
    SELECT 
        id,
        ROW_NUMBER() OVER (
            PARTITION BY source_sheet, invoice, stock_code, description, quantity, invoice_date, price, customer_id, country
            ORDER BY id                           
        ) AS nr_kopii
    FROM retail_clean
)
UPDATE retail_clean r
JOIN numeracja n ON r.id = n.id
SET r.dupli = 1
WHERE n.nr_kopii > 1;

SELECT 
    SUM(dupli)
FROM
    retail_clean;

-- Duplikaty w nakładających się wpisach
WITH numeracja AS (
    SELECT 
        id,
        ROW_NUMBER() OVER (
            PARTITION BY invoice, stock_code, description, quantity, invoice_date, price, customer_id, country
            ORDER BY id                           
        ) AS nr_kopii
    FROM retail_clean
)
UPDATE retail_clean r
JOIN numeracja n ON r.id = n.id
SET r.overlap = 1
WHERE n.nr_kopii > 1 and r.dupli = 0;

SELECT SUM(overlap) FROM retail_clean;

-- Sumy kontrole dla wszystkich flag
SELECT 
    SUM(cancel),
    SUM(guest),
    SUM(badprice),
    SUM(badqty),
    SUM(dupli),
    SUM(overlap),
    SUM(nonprod)
FROM
    retail_clean;

-- Procentowy udział w bazie wierszy oflagowanych
SELECT 
    ROUND(AVG(cancel) * 100, 2),
    ROUND(AVG(guest) * 100, 2),
    ROUND(AVG(badprice) * 100, 2),
    ROUND(AVG(badqty) * 100, 2),
    ROUND(AVG(dupli) * 100, 2),
    ROUND(AVG(overlap) * 100, 2),
    ROUND(AVG(nonprod) * 100, 2)
FROM
    retail_clean;   

-- Weryfikacja poprawności oflagowanych kodów (nonprod)
SELECT 
    stock_code, MAX(description), COUNT(*)
FROM
    retail_clean
WHERE
    nonprod = 1
GROUP BY stock_code
ORDER BY COUNT(*) DESC;

-- Aktualizacja nonprod
UPDATE retail_clean 
SET 
    nonprod = 0
WHERE
    stock_code LIKE 'DCGS%'
        OR stock_code IN ('SP1002', 'PADS');

SELECT SUM(nonprod) FROM retail_clean;

-- Liczba wierszy do analizy sprzedażowej
SELECT 
    COUNT(*)
FROM
    retail_clean
WHERE
    dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0;

-- Liczba unikalnych wierszy posiadających co najmniej jedną flagę
SELECT 
    COUNT(*)
FROM
    retail_clean
WHERE
    dupli = 1 OR overlap = 1 OR badprice = 1
        OR badqty = 1
        OR nonprod = 1
        OR cancel = 1
        OR guest = 1;
        
-- Liczba rekordów odrzuconych przez filtr
SELECT 
    COUNT(*)
FROM
    retail_clean
WHERE
    dupli = 1 OR overlap = 1 OR badprice = 1
        OR badqty = 1
        OR nonprod = 1;

-- Sprawdzenie, z którego arkusza pochodzą wiersze z flagą overlap        
SELECT source_sheet, COUNT(*)
FROM retail_clean
WHERE overlap = 1
GROUP BY source_sheet;

-- Wartość (w GBP) wierszy wykluczonych przez główne flagi
SELECT Count(*) as ilość,
SUM(CASE WHEN dupli=1 THEN quantity*price ELSE 0 END) AS dupli_gbp,
SUM(CASE WHEN nonprod=1 THEN quantity*price ELSE 0 END) AS nonprod_gbp,
SUM(CASE WHEN overlap=1 THEN quantity*price ELSE 0 END) AS overlap_gbp
FROM retail_clean;

SET SQL_SAFE_UPDATES = 1;
