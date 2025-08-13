
select * from stg_pan_numbers_dataset
-- 2. Identify missing data
SELECT * 
FROM dbo.stg_pan_numbers_dataset
WHERE pan_number IS NULL;


-- 3. Check duplicates
SELECT pan_number, COUNT(*) AS duplicate_count
FROM dbo.stg_pan_numbers_dataset
WHERE pan_number IS NOT NULL
GROUP BY pan_number
HAVING COUNT(*) > 1;

-- 4. Remove duplicates (distinct)
SELECT DISTINCT * 
FROM dbo.stg_pan_numbers_dataset;

-- 5. Leading/trailing spaces
SELECT *
FROM dbo.stg_pan_numbers_dataset
WHERE pan_number <> LTRIM(RTRIM(pan_number));

-- 6. Incorrect letter case (not uppercase)
SELECT *
FROM stg_pan_numbers_dataset
WHERE pan_number <> UPPER(pan_number);

-- 7. Create cleaned table
IF OBJECT_ID('dbo.pan_numbers_dataset_cleaned', 'U') IS NOT NULL
    DROP TABLE dbo.pan_numbers_dataset_cleaned;
SELECT DISTINCT UPPER(LTRIM(RTRIM(pan_number))) AS pan_number
INTO dbo.pan_numbers_dataset_cleaned
FROM dbo.stg_pan_numbers_dataset
WHERE pan_number IS NOT NULL
  AND LTRIM(RTRIM(pan_number)) <> ' ';

  select * from pan_numbers_dataset_cleaned

  -- 8. Function: Check adjacent repetition
CREATE OR ALTER FUNCTION dbo.fn_check_adjacent_repetition (@p_str NVARCHAR(20))
RETURNS BIT
AS
BEGIN
    DECLARE @i INT = 1, @len INT, @char1 NCHAR(1), @char2 NCHAR(1);
    SET @len = LEN(@p_str);
    WHILE @i < @len
    BEGIN
        SET @char1 = SUBSTRING(@p_str, @i, 1);
        SET @char2 = SUBSTRING(@p_str, @i + 1, 1);
        IF @char1 = @char2
            RETURN 1;
        SET @i += 1;
    END
    RETURN 0;
END;
GO

-- 9. Function: Check sequential characters (A→B→C etc.)
CREATE OR ALTER FUNCTION dbo.fn_check_sequence (@p_str NVARCHAR(20))
RETURNS BIT
AS
BEGIN
    DECLARE @i INT = 1, @len INT, @ascii1 INT, @ascii2 INT;
    SET @len = LEN(@p_str);
    WHILE @i < @len
    BEGIN
        SET @ascii1 = UNICODE(SUBSTRING(@p_str, @i, 1));
        SET @ascii2 = UNICODE(SUBSTRING(@p_str, @i + 1, 1));
        IF @ascii2 - @ascii1 <> 1
            RETURN 0;
        SET @i += 1;
    END
    RETURN 1;
END;
GO

-- 10. View: Valid/Invalid PANs
CREATE OR ALTER VIEW dbo.vw_valid_invalid_pans
AS
WITH cte_cleaned_pan AS (
    SELECT DISTINCT UPPER(LTRIM(RTRIM(pan_number))) AS pan_number
    FROM dbo.stg_pan_numbers_dataset
    WHERE pan_number IS NOT NULL
      AND LTRIM(RTRIM(pan_number)) <> ''
)
--select * from cte_cleaned_pan
,
cte_valid_pan AS (
    SELECT *
    FROM cte_cleaned_pan
    WHERE dbo.fn_check_adjacent_repetition(pan_number) = 0
      AND dbo.fn_check_sequence(SUBSTRING(pan_number, 1, 5)) = 0
      AND dbo.fn_check_sequence(SUBSTRING(pan_number, 6, 4)) = 0
      AND pan_number LIKE '[A-Z][A-Z][A-Z][A-Z][A-Z][0-9][0-9][0-9][0-9][A-Z]'
)
SELECT cln.pan_number,
       CASE WHEN vld.pan_number IS NULL THEN 'Invalid PAN'
            ELSE 'Valid PAN' END AS status
FROM cte_cleaned_pan cln
LEFT JOIN cte_valid_pan vld
    ON vld.pan_number = cln.pan_number;
GO


-- 11. Summary report
SELECT 
    (SELECT COUNT(*) FROM stg_pan_numbers_dataset) AS total_processed_records,
    SUM(CASE WHEN status = 'Valid PAN' THEN 1 ELSE 0 END) AS total_valid_pans,
    SUM(CASE WHEN status = 'Invalid PAN' THEN 1 ELSE 0 END) AS total_invalid_pans,
    (SELECT COUNT(*) FROM stg_pan_numbers_dataset) -
    (SUM(CASE WHEN status = 'Valid PAN' THEN 1 ELSE 0 END) + 
     SUM(CASE WHEN status = 'Invalid PAN' THEN 1 ELSE 0 END)) AS missing_incomplete_PANS
FROM vw_valid_invalid_pans;