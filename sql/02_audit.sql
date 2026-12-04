-- Sprawdzenie poprawności konwersji tekstu na datę
SELECT 
    invoice_date AS Orginal,
    STR_TO_DATE(invoice_date, '%d/%m/%Y %H:%i') AS Modyfikacja
FROM
    retail_raw
LIMIT 10;

-- Sprawdzenie czy nie ma pustych wierszy
SELECT 
    count(*)
FROM
    retail_raw
WHERE
    TRIM(invoice_date) = '';

-- Sprawdzenie czy nie ma pól z wartością NULL
SELECT 
    source_sheet,
    COUNT(*) - COUNT(STR_TO_DATE(invoice_date, '%d/%m/%Y %H:%i')) AS Ile_Null
FROM
    retail_raw
GROUP BY source_sheet;

-- Sprawdzenie czy faktury w obu arkuszach się nie nakładają
SELECT 
    source_sheet,
    MIN(STR_TO_DATE(invoice_date, '%d/%m/%Y %H:%i')) AS Minimum,
    MAX(STR_TO_DATE(invoice_date, '%d/%m/%Y %H:%i')) AS Maks
FROM
    retail_raw
GROUP BY source_sheet;

-- Weryfikacja zduplikowanych faktur (wystepujących w obydwu arkuszach)
SELECT 
    invoice, COUNT(*)
FROM
    retail_raw
GROUP BY invoice
HAVING COUNT(DISTINCT source_sheet) > 1;

SELECT 
    *
FROM
    retail_raw
WHERE
    invoice = '536365'
ORDER BY source_sheet , stock_code;

-- Weryfikacja czy konkretna faktura zawiera w obu arkuszach taką samą liczbę pozycji czyli jest duplikatem
SELECT 
    invoice,
    SUM(CASE
        WHEN source_sheet = '2009-2010' THEN 1
        ELSE 0
    END) AS Stare,
    SUM(CASE
        WHEN source_sheet = '2010-2011' THEN 1
        ELSE 0
    END) AS Nowe
FROM
    retail_raw
GROUP BY invoice
HAVING stare <> nowe
    AND (stare > 0 AND nowe > 0);


-- Liczba i odsetek wierszy z faktur anulowanych (prefiks 'C') w podziale na arkusze
SELECT 
    source_sheet,
    COUNT(*) AS wszystkie_wiersze,
    SUM(CASE
        WHEN invoice LIKE 'C%' THEN 1
        ELSE 0
    END) AS anulowania,
    ROUND(SUM(CASE
                WHEN invoice LIKE 'C%' THEN 1
                ELSE 0
            END) / COUNT(*) * 100,
            2) AS procent_anulowan
FROM
    retail_raw
GROUP BY source_sheet;

-- Weryfikacja ujemnej wartości faktur korygujących
SELECT 
    invoice, quantity, price
FROM
    retail_raw
WHERE
    invoice LIKE 'C%'
LIMIT 50;

-- Wykrycie anomalii w numerach faktur
SELECT 
    LEFT(invoice, 1) AS Numer, COUNT(*)
FROM
    retail_raw
GROUP BY LEFT(invoice, 1);

-- Wykrycie anomalii w kodach produktów
SELECT 
    LEFT(stock_code, 1) AS Numer, COUNT(*)
FROM
    retail_raw
GROUP BY LEFT(stock_code, 1);

-- Sprawdzenie wartości NULL na kolumnie customer_id
SELECT 
    customer_id, COUNT(*)
FROM
    retail_raw
WHERE
    customer_id IS NULL
GROUP BY customer_id;

-- Sprawdzenie występowania pustego pola na kolumnie customer_id
SELECT 
    customer_id, COUNT(*)
FROM
    retail_raw
WHERE
    trim(customer_id) = ''
GROUP BY customer_id;

-- Obliczanie procentu faktur z pustym customer_id w zbiorze
SELECT 
    source_sheet,
    COUNT(*) AS wszystkie_wiersze,
    SUM(CASE
        WHEN customer_id = '' THEN 1
        ELSE 0
    END) AS Puste,
    ROUND(SUM(CASE
                WHEN customer_id = '' THEN 1
                ELSE 0
            END) / COUNT(*) * 100,
            2) AS procent_pustych,
    SUM(CASE
        WHEN customer_id = '' AND invoice LIKE 'C%' THEN 1
        ELSE 0
    END) AS osierocone_korekty
FROM
    retail_raw
GROUP BY source_sheet;

-- Wykrywanie zerowych lub ujemnych ilości które nie są korektą oraz zerowych i ujemnych cen
SELECT 
    COUNT(*),
    SUM(CASE
        WHEN
            (CAST(quantity AS SIGNED) <= 0
                AND invoice NOT LIKE 'C%')
        THEN
            1
        ELSE 0
    END) AS lewe_ilosci,
    SUM(CASE
        WHEN (CAST(price AS DECIMAL (10 , 2 )) <= 0) THEN 1
        ELSE 0
    END) AS Ceny
FROM
    retail_raw;

-- Weryfikacja cen zerowych
SELECT 
    invoice, stock_code, description, quantity, price
FROM
    retail_raw
WHERE
    CAST(price AS DECIMAL (10 , 2 )) <= 0
LIMIT 50;

-- Weryfikacja złych długów (bad debt)
SELECT * 
FROM retail_raw 
WHERE invoice LIKE 'A%';

-- Identyfikacja kodów nietowarowych (koszty wysyłki, opłaty bankowe, wpisy ręczne)
SELECT 
    stock_code, COUNT(*), MAX(description)
FROM
    retail_raw
WHERE
    LEFT(stock_code, 1) NOT BETWEEN '0' AND '9'
GROUP BY stock_code;

-- Wyszukiwanie zdublowanych faktur
SELECT 
    invoice,
    stock_code,
    description,
    quantity,
    price,
    invoice_date,
    customer_id,
    country,
    COUNT(*)
FROM
    retail_raw
GROUP BY invoice , stock_code , description , quantity , price , invoice_date , customer_id , country
HAVING COUNT(*) > 1;

-- Zliczanie duplikatów
With Duble AS (
SELECT invoice, stock_code, description, quantity, price, invoice_date, customer_id, country, source_sheet, count(*) as Liczba
FROM retail_raw
group by invoice, stock_code, description, quantity, price, invoice_date, customer_id, country, source_sheet
having count(*)>1)
Select count(*), sum(liczba-1), source_sheet
from Duble
group by source_sheet;

-- Kontrola niewidocznych spacji
SELECT 
    SUM(CASE
        WHEN LENGTH(description) <> LENGTH(TRIM(description)) THEN 1
        ELSE 0
    END) AS spacje_opis,
    SUM(CASE
        WHEN LENGTH(stock_code) <> LENGTH(TRIM(stock_code)) THEN 1
        ELSE 0
    END) AS spacje_kody
FROM
    retail_raw;

-- Test zgodności długości numerów faktur i kodów produktów z dokumentacją UCI
SELECT 
    SUM(CASE
        WHEN
            (invoice LIKE 'C%'
                AND LENGTH(invoice) <> 7)
                OR (invoice NOT LIKE 'C%'
                AND LENGTH(invoice) <> 6)
        THEN
            1
        ELSE 0
    END) AS dlugosc_faktur,
    SUM(CASE
        WHEN LENGTH(stock_code) <> 5 OR stock_code IS NULL THEN 1
        ELSE 0
    END) AS dlugosc_kod
FROM
    retail_raw;
    
-- Weryfikacja, czy wszystkie korekty (invoice LIKE 'C%') mają ujemną ilość.
SELECT COUNT(*) FROM retail_raw
WHERE invoice LIKE 'C%' AND CAST(quantity AS SIGNED) >= 0;

-- Weryfikacja korekty z dodatnią wartością
SELECT *
FROM retail_raw
WHERE invoice LIKE 'C%'
AND CAST(quantity AS SIGNED) >= 0;

-- Sprawdzenie czy kolumna quantity i price nie zawiera tekstu co zakłamałoby wyniki
SELECT 
    SUM(CASE
        WHEN quantity REGEXP '[a-zA-Z]' THEN 1
        ELSE 0
    END) AS litery_w_ilosci,
    SUM(CASE
        WHEN price REGEXP '[a-zA-Z]' THEN 1
        ELSE 0
    END) AS litery_w_cenie
FROM
    retail_raw;