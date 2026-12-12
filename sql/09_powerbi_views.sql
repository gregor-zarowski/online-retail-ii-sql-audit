USE retail_audit;

-- Tabela faktów: pełny zbiór transakcji z oczyszczeniem invoice_date ze znacznika czasu (DATE), kwotą pozycji (line_amount) i zbiorczą flagą filtru bazowego (in_base)
CREATE OR REPLACE VIEW v_fact_sales AS
    SELECT 
        invoice,
        DATE(invoice_date) AS invoice_date,
        customer_id,
        country,
        quantity,
        price,
        stock_code,
        quantity * price AS line_amount,
        cancel,
        guest,
        badprice,
        badqty,
        nonprod,
        dupli,
        overlap,
        matched,
        CASE
            WHEN
                dupli = 0 AND overlap = 0
                    AND badprice = 0
                    AND badqty = 0
                    AND nonprod = 0
            THEN
                1
            ELSE 0
        END AS in_base
    FROM
        retail_clean;

-- Tabela wymiaru produktów: unikalny stock_code z jedną ujednoliconą nazwą (MAX) pod relację 1-do-wielu w Power BI
CREATE OR REPLACE VIEW v_dim_product AS
    SELECT 
        stock_code, MAX(description) AS product_name
    FROM
        retail_clean
	WHERE dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
    GROUP BY stock_code;

-- Podsumowanie oflagowanych wierszy do wykresu audytu jakości danych
CREATE OR REPLACE VIEW v_flag_summary AS
    SELECT 
        'guest' AS flag,
        SUM(guest) AS rows_flagged,
        'Included' AS treatment
    FROM
        retail_clean 
    UNION ALL SELECT 
        'overlap', SUM(overlap), 'Excluded'
    FROM
        retail_clean 
    UNION ALL SELECT 
        'cancel', SUM(cancel), 'Included'
    FROM
        retail_clean 
    UNION ALL SELECT 
        'dupli', SUM(dupli), 'Excluded'
    FROM
        retail_clean 
    UNION ALL SELECT 
        'badprice', SUM(badprice), 'Excluded'
    FROM
        retail_clean 
    UNION ALL SELECT 
        'nonprod', SUM(nonprod), 'Excluded'
    FROM
        retail_clean 
    UNION ALL SELECT 
        'badqty', SUM(badqty), 'Excluded'
    FROM
        retail_clean;