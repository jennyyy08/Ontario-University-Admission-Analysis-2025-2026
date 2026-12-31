-- 1.
-- Prepare reported Ontario university application records.
-- Filter records by OUAC code length, supplementary application
-- responses, and valid numeric admission averages
-- Aggregate records by program, grade, decision, and date

SELECT D AS code,
    TRY_CAST(G AS DECIMAL(5, 2)) AS top6,
    F AS decision,
    CAST(I AS DATE) AS date,
    COUNT(*) AS total
INTO cleandata
FROM uni_data
WHERE LEN(D) BETWEEN 2 AND 3 
    AND (M IS NULL OR M LIKE '%didn%' OR M LIKE '%did not%' OR M LIKE 'no' OR M LIKE 'No')
    AND TRY_CAST(G AS DECIMAL(5, 2)) IS NOT NULL
GROUP BY D, F, I, G;


-- 2.
-- program admission outcomes
-- Analyze reported admission outcomes for each OUAC program.
-- Calculate decision counts and rates to help applicants
-- understand historical admission outcomes


-- Calculate the total number of reported applications per program
WITH total_CTE AS (
    SELECT code,
        SUM(total) AS total_application
    FROM cleandata
    GROUP BY code
),

-- Calculate the total number of reported offers per program
offer_CTE AS (
    SELECT code,
        SUM(total) AS total_offer
    FROM cleandata
    WHERE decision = 'Offer'
    GROUP BY code
),

-- Calculate the total number of reported rejections per program
reject_CTE AS (
    SELECT code,
        SUM(total) AS total_reject
    FROM cleandata
    WHERE decision = 'Rejected'
    GROUP BY code
),

-- Calculate the total number of reported waitlisted applications
waitlist_CTE AS (
    SELECT code,
        SUM(total) AS total_waitlist
    FROM cleandata
    WHERE decision = 'Waitlisted'
    GROUP BY code
),

-- Calculate the total number of reported deferred applications
defer_CTE AS (
    SELECT code,
        SUM(total) AS total_defer
    FROM cleandata
    WHERE decision = 'Deferred'
    GROUP BY code
),

-- Combine all admission outcomes into one record per program
-- Preserve all programs and replace missing decision counts with zero
amount_detail_CTE AS (
    SELECT total.code,
        total.total_application,
    CASE 
      WHEN offer.total_offer IS NULL THEN 0
      ELSE total_offer END  
    AS offer_amount,
    CASE 
      WHEN reject.total_reject IS NULL THEN 0
      ELSE total_reject END  
    AS reject_amount,
    CASE 
      WHEN waitlist.total_waitlist IS NULL THEN 0
      ELSE total_waitlist END  
    AS waitlist_amount,
    CASE
      WHEN defer.total_defer IS NULL THEN 0
      ELSE total_defer END  
    AS defer_amount
FROM total_CTE AS total

LEFT JOIN offer_CTE AS offer
ON total.code = offer.code

LEFT JOIN reject_CTE AS reject
ON total.code = reject.code

LEFT JOIN waitlist_CTE AS waitlist
ON total.code = waitlist.code

LEFT JOIN defer_CTE AS defer
ON total.code = defer.code
),

-- Calculate the percentage of each reported admission outcome
-- Flag programs with fewer than 20 records as small samples
-- to highlight potential limitations in interpreting the results
SELECT *,
    CAST(100.0 * offer_amount / total_application AS DECIMAL(5,2)) AS offer_rate,
    CAST(100.0 * reject_amount / total_application AS DECIMAL(5,2)) AS reject_rate,
    CAST(100.0 * waitlist_amount / total_application AS DECIMAL(5,2)) AS waitlist_rate,
    CAST(100.0 * defer_amount / total_application AS DECIMAL(5,2)) AS defer_rate,
    CASE
            WHEN total_application < 20 THEN 'Small Sample'
            ELSE 'Sufficient Sample' END 
    AS sample_size_flag
FROM amount_detail_CTE



-- 3.
-- Analyze how reported admission outcomes vary by admission average
-- Allow applicants to explore historical outcomes for their
-- selected program and corresponding grade range

-- Classify admission averages into five grade ranges
WITH overall_range_CTE AS (
    SELECT code,
        CASE 
        WHEN top6 >= 95 THEN '95-100'
        WHEN top6 >= 90 THEN '90-94'
        WHEN top6 >= 85 THEN '85-89'
        WHEN top6 >= 80 THEN '80-84'
        ELSE 'Below 80' END
        AS grade_range,
        decision,
        total
    FROM cleandata
),

-- Define standardized grade ranges for consistent program comparisons
range_CTE AS (
    SELECT grade_range
    FROM (VALUES
        ('95-100'),
        ('90-94'),
        ('85-89'),
        ('80-84'),
        ('Below 80')) AS range(grade_range)
),

-- Generate every possible program and grade range combination,
-- including combinations with no reported applications
all_range_CTE AS (
    SELECT DISTINCT overall.code,
        range.grade_range
    FROM cleandata AS overall
    CROSS JOIN range_CTE AS range
),

-- Calculate reported offers by program and grade range
offer_range_CTE AS (
    SELECT code,
        grade_range,
        SUM(total) AS total_offer_in_range
    FROM overall_range_CTE
    WHERE decision = 'Offer'
    GROUP BY code, grade_range
),

-- Calculate reported rejections by program and grade range
reject_range_CTE AS (
    SELECT code,
        grade_range,
        SUM(total) AS total_reject_in_range
    FROM overall_range_CTE
    WHERE decision = 'Rejected'
    GROUP BY code, grade_range
),

-- Calculate reported waitlisted applications by program and grade range
waitlist_range_CTE AS (
    SELECT code,
        grade_range,
        SUM(total) AS total_waitlist_in_range
    FROM overall_range_CTE
    WHERE decision = 'Waitlisted'
    GROUP BY code, grade_range
),

-- Calculate reported deferred applications by program and grade range
defer_range_CTE AS (
    SELECT code,
        grade_range,
        SUM(total) AS total_defer_in_range
    FROM overall_range_CTE
    WHERE decision = 'Deferred'
    GROUP BY code, grade_range
),

-- Combine admission outcomes for each program and grade range
-- Replace missing decision counts with zero while preserving
-- all program and grade range combinations
amount_summary_CTE AS (
    SELECT a.code,
        a.grade_range,
    CASE 
        WHEN total_offer_in_range IS NULL THEN 0
        ELSE total_offer_in_range END
        AS range_total_offer,
    CASE 
        WHEN total_reject_in_range IS NULL THEN 0
        ELSE total_reject_in_range END
        AS range_total_reject,   
    CASE 
        WHEN total_waitlist_in_range IS NULL THEN 0
        ELSE total_waitlist_in_range END
        AS range_total_waitlist, 
    CASE 
        WHEN total_defer_in_range IS NULL THEN 0
        ELSE total_defer_in_range END
        AS range_total_defer
    
    FROM all_range_CTE AS a

    LEFT JOIN offer_range_CTE AS offer
    ON a.code = offer.code
    AND a.grade_range = offer.grade_range

    LEFT JOIN reject_range_CTE AS reject
    ON a.code = reject.code
    AND a.grade_range = reject.grade_range

    LEFT JOIN waitlist_range_CTE AS waitlist
    ON a.code = waitlist.code
    AND a.grade_range = waitlist.grade_range

    LEFT JOIN defer_range_CTE AS defer
    ON a.code = defer.code
    AND a.grade_range = defer.grade_range
),

-- Calculate the total number of reported applications within
-- each program and grade range across the four decision categories
final_amount_in_range_CTE AS (
    SELECT *,
    range_total_offer + range_total_reject + range_total_defer + range_total_waitlist AS total_in_range
    FROM amount_summary_CTE
)

-- Calculate admission outcome rates within each grade range
-- Return NULL when no applications are reported to avoid
-- division by zero and misleading percentage values
-- Flag grade ranges with fewer than 10 records as small samples
SELECT code,
    grade_range,
    total_in_range AS total,
    CASE 
        WHEN total_in_range != 0 THEN CAST(100.0 * range_total_offer / total_in_range AS DECIMAL(5,2))
        ELSE NULL END
        AS range_offer_rate,
    CASE 
        WHEN total_in_range != 0 THEN CAST(100.0 * range_total_reject / total_in_range AS DECIMAL(5,2))
        ELSE NULL END
        AS range_reject_rate,
    CASE 
        WHEN total_in_range != 0 THEN CAST(100.0 * range_total_waitlist / total_in_range AS DECIMAL(5,2))
        ELSE NULL END
        AS range_waitlist_rate,
    CASE 
        WHEN total_in_range != 0 THEN CAST(100.0 * range_total_defer / total_in_range AS DECIMAL(5,2))
        ELSE NULL END
        AS range_defer_rate,
    CASE
     WHEN total_in_range = 0 THEN 'No Data'
        WHEN total_in_range < 10 THEN 'Small Sample'
        ELSE 'Meets Threshold' END 
        AS sample_size_flag,
    range_total_offer,
    range_total_reject,
    range_total_defer,
    range_total_waitlist
FROM final_amount_in_range_CTE
ORDER BY code ASC;


--- 4.
-- Compare the admission averages of applicants who received
-- offers and those who were rejected for each program
-- Help applicants understand historical grade profiles
-- rather than official admission cutoffs

-- Identify all programs and their reported application counts
WITH total_CTE AS (
    SELECT code,
        SUM(total) AS total_application
    FROM cleandata
    GROUP BY code
),

-- Calculate the total number of reported offers per program
new_offer_CTE AS (
    SELECT code,
        SUM(total) AS total_offer
    FROM cleandata
    WHERE decision = 'Offer'
    GROUP BY code
),

-- Calculate the weighted average, highest, and lowest admission
-- grades among applicants who received offers
-- Weight each grade by its aggregated application count
offer_extrema_CTE AS (
    SELECT code,
        CAST(SUM(top6 * total) / SUM(total) AS DECIMAL(5,2)) AS avg_offer_grade,
        MAX(top6) AS max_offer_grade,
        MIN(top6) AS min_offer_grade
    FROM cleandata
    WHERE decision = 'Offer'
    GROUP BY code
),

-- Calculate the total number of reported rejections per program
new_reject_CTE AS (
    SELECT code,
        SUM(total) AS total_reject
    FROM cleandata
    WHERE decision = 'Rejected'
    GROUP BY code
),

-- Calculate the weighted average, highest, and lowest admission
-- grades among applicants who were rejected
reject_extrema_CTE AS (
    SELECT code,
        CAST(SUM(top6 * total) / SUM(total) AS DECIMAL(5,2)) AS avg_reject_grade,
        MAX(top6) AS max_reject_grade,
        MIN(top6) AS min_reject_grade
    FROM cleandata
    WHERE decision = 'Rejected'
    GROUP BY code
),

-- Combine the grade profiles of offer and rejection groups
-- Calculate the difference between their weighted average grades
-- Replace missing decision counts with zero but preserve NULL
-- for grade statistics when no corresponding records exist
profile_detail_CTE AS (
SELECT total.code,
    CASE 
        WHEN noffer.total_offer IS NULL THEN 0
        ELSE noffer.total_offer END 
    AS total_offer,
    offere.avg_offer_grade,
    offere.max_offer_grade,
    offere.min_offer_grade,
    CASE
        WHEN nreject.total_reject IS NULL THEN 0
        ELSE nreject.total_reject END
    AS total_reject,
    rejecte.avg_reject_grade,
    rejecte.max_reject_grade,
    rejecte.min_reject_grade,
    offere.avg_offer_grade - rejecte.avg_reject_grade AS grade_gap
FROM total_CTE AS total

LEFT JOIN new_offer_CTE AS noffer
ON total.code = noffer.code

LEFT JOIN new_reject_CTE AS nreject
ON total.code = nreject.code

LEFT JOIN offer_extrema_CTE AS offere
ON total.code = offere.code

LEFT JOIN reject_extrema_CTE AS rejecte
ON total.code = rejecte.code
)

-- Reshape grade profiles into three rows per program using UNION ALL
-- Assign a display order for highest, average, and lowest grades
-- to support grouped bar chart visualization in Power BI
SELECT
    code,
    'Highest' AS grade_type,
    1 AS grade_order,
    max_offer_grade AS offer_grade,
    max_reject_grade AS reject_grade
FROM profile_detail_CTE

UNION ALL

SELECT
    code,
    'Average' AS grade_type,
    2 AS grade_order,
    avg_offer_grade AS offer_grade,
    avg_reject_grade AS reject_grade
FROM profile_detail_CTE

UNION ALL

SELECT
    code,
    'Lowest' AS grade_type,
    3 AS grade_order,
    min_offer_grade AS offer_grade,
    min_reject_grade AS reject_grade
FROM profile_detail_CTE;


-- 5.
-- Analyze the timing of reported offers and rejections by
-- program and grade range
-- Help applicants understand when admission decisions were
-- historically reported for applicants with similar grades

-- Define the observation period from November 2025 to July 2026
WITH month_CTE AS (
    SELECT *
    FROM (VALUES
        ('2025-09'),
        ('2025-10'),
        ('2025-11'),
        ('2025-12'),
        ('2026-01'),
        ('2026-02'),
        ('2026-03'),
        ('2026-04'),
        ('2026-05'),
        ('2026-06'),
        ('2026-07')) AS decision_month(month)
),

-- Calculate monthly reported offers for each program and grade range
offer_in_month_cte AS (
    SELECT code,
        CASE 
            WHEN top6 >= 95 THEN '95-100'
            WHEN top6 >= 90 THEN '90-94'
            WHEN top6 >= 85 THEN '85-89'
            WHEN top6 >= 80 THEN '80-84'
            ELSE 'Below 80' END
        AS grade_range,
        FORMAT(DATE, 'yyyy-MM') AS month_range,
        SUM(total) AS monthly_offer
    FROM cleandata
    WHERE decision = 'Offer'
    GROUP BY code, FORMAT(DATE, 'yyyy-MM'), 
        CASE 
            WHEN top6 >= 95 THEN '95-100'
            WHEN top6 >= 90 THEN '90-94'
            WHEN top6 >= 85 THEN '85-89'
            WHEN top6 >= 80 THEN '80-84'
            ELSE 'Below 80' END
),

-- Calculate monthly reported rejections for each program and grade range
reject_in_month_cte AS (
    SELECT code,
        CASE 
            WHEN top6 >= 95 THEN '95-100'
            WHEN top6 >= 90 THEN '90-94'
            WHEN top6 >= 85 THEN '85-89'
            WHEN top6 >= 80 THEN '80-84'
            ELSE 'Below 80' END
        AS grade_range,
        FORMAT(DATE, 'yyyy-MM') AS month_range,
        SUM(total) AS monthly_reject
    FROM cleandata
    WHERE decision = 'Rejected'
    GROUP BY code, FORMAT(DATE, 'yyyy-MM'), 
        CASE 
            WHEN top6 >= 95 THEN '95-100'
            WHEN top6 >= 90 THEN '90-94'
            WHEN top6 >= 85 THEN '85-89'
            WHEN top6 >= 80 THEN '80-84'
            ELSE 'Below 80' END
),

-- Calculate total reported offers across all months for each
-- program and grade range
-- Use this total as the denominator for monthly and cumulative
-- offer percentages
offer_CTE AS (
    SELECT code,
        grade_range,
        SUM(monthly_offer) AS total_offer_in_grade_range
    FROM offer_in_month_CTE
    GROUP BY code, grade_range
),

-- Define standardized grade ranges for timeline analysis
range_CTE AS (
    SELECT grade_range
    FROM (VALUES
        ('95-100'),
        ('90-94'),
        ('85-89'),
        ('80-84'),
        ('Below 80')) AS range(grade_range)
),

-- Generate every possible program, grade range, and month combination
-- Preserve months without reported admission decisions to ensure
-- a continuous timeline for visualization
all_range_CTE AS (
    SELECT DISTINCT overall.code,
        range.grade_range,
        month.month
    FROM cleandata AS overall
    CROSS JOIN range_CTE AS range
    CROSS JOIN month_CTE AS month
),

-- Combine monthly offer and rejection counts for each combination
-- Replace missing monthly decision counts with zero
month_detail_CTE AS (
    SELECT 
    overall.code,
    overall.grade_range,
    overall.month,
    CASE 
        WHEN offer.monthly_offer IS NULL THEN 0
        ELSE offer.monthly_offer END 
    AS monthly_offer,
    CASE 
        WHEN reject.monthly_reject IS NULL THEN 0
        ELSE reject.monthly_reject END 
    AS monthly_reject
    FROM all_range_CTE AS overall

    LEFT JOIN offer_in_month_CTE AS offer
    ON overall.code = offer.code
    AND overall.grade_range = offer.grade_range
    AND overall.month = offer.month_range

    LEFT JOIN reject_in_month_CTE AS reject
    ON overall.code = reject.code
    AND overall.grade_range = reject.grade_range
    AND overall.month = reject.month_range
),

-- Attach the total reported offers across all months to each
-- corresponding program and grade range
total_detail_CTE AS (
    SELECT detail.*,
    CASE
        WHEN offer.total_offer_in_grade_range IS NULL THEN 0
        ELSE offer.total_offer_in_grade_range END 
    AS total_offer_in_grade_range
    FROM month_detail_CTE AS detail
    LEFT JOIN offer_CTE AS offer
    ON detail.code = offer.code
    AND detail.grade_range = offer.grade_range
)

-- Calculate the monthly share of total reported offers
-- Use a window function to calculate cumulative offers
-- in chronological order within each program and grade range
-- Calculate cumulative offer percentages to show how offers
-- are distributed throughout the admission cycle
-- Return NULL percentages when no offers are reported
SELECT *,
    CASE
        WHEN total_offer_in_grade_range = 0 THEN NULL
        ELSE CAST(100.0 * monthly_offer / total_offer_in_grade_range AS DECIMAL(5,2)) END
    AS monthly_offer_pct,
    SUM(monthly_offer) OVER (
        PARTITION BY code, grade_range
        ORDER BY month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW 
    ) AS cumulative_offer,
    CASE
        WHEN total_offer_in_grade_range = 0 THEN NULL
        ELSE CAST(100.0 * SUM(monthly_offer) OVER (
        PARTITION BY code, grade_range
        ORDER BY month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW ) / total_offer_in_grade_range AS DECIMAL(5,2)) END
    AS cumulative_offer_pct
FROM total_detail_CTE;