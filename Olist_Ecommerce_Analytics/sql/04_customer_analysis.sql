
USE olist_analytics;

-- =====================================================
-- 01 用户整体数量
-- =====================================================

SELECT
    COUNT(*) AS 客户记录数,
    COUNT(DISTINCT customer_unique_id) AS 独立客户数,
    COUNT(DISTINCT customer_id) AS 客户ID数量
FROM olist_customers_dataset;


-- =====================================================
-- 02 每个真实客户的订单数量
-- 使用 customer_unique_id 识别真实客户
-- =====================================================

WITH customer_orders AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o
        ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
)
SELECT
    order_count AS 购买订单数,
    COUNT(*) AS 客户数量
FROM customer_orders
GROUP BY order_count
ORDER BY order_count;


-- =====================================================
-- 03 一次购买客户与重复购买客户
-- =====================================================

WITH customer_orders AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o
        ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
)
SELECT
    COUNT(*) AS 客户总数,
    SUM(order_count = 1) AS 一次购买客户数,
    SUM(order_count > 1) AS 重复购买客户数,
    ROUND(
        SUM(order_count > 1) * 100.0 / COUNT(*),
        2
    ) AS 复购客户占比百分比
FROM customer_orders;


-- =====================================================
-- 04 客户订单购买频次
-- =====================================================

WITH customer_orders AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o
        ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
)
SELECT
    COUNT(*) AS 客户数量,
    ROUND(AVG(order_count), 2) AS 平均购买订单数,
    MAX(order_count) AS 单个客户最高购买次数
FROM customer_orders;


-- =====================================================
-- 05 一次性客户与复购客户的交易贡献
-- 仅统计已送达订单
-- =====================================================

WITH customer_order_summary AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o
        ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),

customer_gmv AS (
    SELECT
        c.customer_unique_id,
        SUM(oi.price) AS customer_gmv
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o
        ON c.customer_id = o.customer_id
    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),

customer_segments AS (
    SELECT
        s.customer_unique_id,
        s.order_count,
        COALESCE(g.customer_gmv, 0) AS customer_gmv,
        CASE
            WHEN s.order_count = 1 THEN '一次购买客户'
            ELSE '重复购买客户'
        END AS customer_type
    FROM customer_order_summary s
    LEFT JOIN customer_gmv g
        ON s.customer_unique_id = g.customer_unique_id
)

SELECT
    customer_type AS 客户类型,
    COUNT(*) AS 客户数量,
    ROUND(AVG(order_count), 2) AS 平均订单数,
    ROUND(SUM(customer_gmv), 2) AS GMV,
    ROUND(AVG(customer_gmv), 2) AS 人均GMV
FROM customer_segments
GROUP BY customer_type;


-- =====================================================
-- 06 月度新客户与老客户分析
-- 统计口径：仅统计已送达订单
-- =====================================================

-- 第一步：提取已送达订单
WITH delivered_orders AS (
    SELECT
        c.customer_unique_id,
        o.order_id,
        o.order_purchase_timestamp,
        DATE_FORMAT(
            o.order_purchase_timestamp,
            '%Y-%m'
        ) AS order_month
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp IS NOT NULL
),

-- 第二步：计算每位客户的首次购买时间
first_purchase AS (
    SELECT
        customer_unique_id,
        MIN(order_purchase_timestamp) AS first_purchase_time
    FROM delivered_orders
    GROUP BY customer_unique_id
),

-- 第三步：计算每笔订单的商品交易金额
order_gmv AS (
    SELECT
        order_id,
        SUM(price) AS gmv
    FROM olist_order_items_dataset
    GROUP BY order_id
),

-- 第四步：判断每笔订单属于新客户还是老客户
customer_activity AS (
    SELECT
        d.customer_unique_id,
        d.order_id,
        d.order_month,
        CASE
            WHEN DATE_FORMAT(
                d.order_purchase_timestamp,
                '%Y-%m'
            ) = DATE_FORMAT(
                f.first_purchase_time,
                '%Y-%m'
            )
            THEN '新客户'
            ELSE '老客户'
        END AS customer_type,
        COALESCE(g.gmv, 0) AS gmv
    FROM delivered_orders d
    JOIN first_purchase f
        ON d.customer_unique_id = f.customer_unique_id
    LEFT JOIN order_gmv g
        ON d.order_id = g.order_id
)

-- 第五步：按月份汇总新老客户情况
SELECT
    order_month AS 订单月份,

    COUNT(DISTINCT CASE
        WHEN customer_type = '新客户'
        THEN customer_unique_id
    END) AS 新客户数量,

    COUNT(DISTINCT CASE
        WHEN customer_type = '老客户'
        THEN customer_unique_id
    END) AS 老客户数量,

    COUNT(DISTINCT CASE
        WHEN customer_type = '新客户'
        THEN order_id
    END) AS 新客户订单数,

    COUNT(DISTINCT CASE
        WHEN customer_type = '老客户'
        THEN order_id
    END) AS 老客户订单数,

    ROUND(SUM(CASE
        WHEN customer_type = '新客户'
        THEN gmv ELSE 0
    END), 2) AS 新客户GMV,

    ROUND(SUM(CASE
        WHEN customer_type = '老客户'
        THEN gmv ELSE 0
    END), 2) AS 老客户GMV

FROM customer_activity
GROUP BY order_month
ORDER BY order_month;


-- =====================================================
-- 06 月度新客户与老客户分析
-- 统计口径：仅统计已送达订单
-- =====================================================

-- 第一步：提取已送达订单
WITH delivered_orders AS (
    SELECT
        c.customer_unique_id,
        o.order_id,
        o.order_purchase_timestamp,
        DATE_FORMAT(
            o.order_purchase_timestamp,
            '%Y-%m'
        ) AS order_month
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp IS NOT NULL
),

-- 第二步：计算每位客户的首次购买时间
first_purchase AS (
    SELECT
        customer_unique_id,
        MIN(order_purchase_timestamp) AS first_purchase_time
    FROM delivered_orders
    GROUP BY customer_unique_id
),

-- 第三步：计算每笔订单的商品交易金额
order_gmv AS (
    SELECT
        order_id,
        SUM(price) AS gmv
    FROM olist_order_items_dataset
    GROUP BY order_id
),

-- 第四步：判断每笔订单属于新客户还是老客户
customer_activity AS (
    SELECT
        d.customer_unique_id,
        d.order_id,
        d.order_month,
        CASE
            WHEN DATE_FORMAT(
                d.order_purchase_timestamp,
                '%Y-%m'
            ) = DATE_FORMAT(
                f.first_purchase_time,
                '%Y-%m'
            )
            THEN '新客户'
            ELSE '老客户'
        END AS customer_type,
        COALESCE(g.gmv, 0) AS gmv
    FROM delivered_orders d
    JOIN first_purchase f
        ON d.customer_unique_id = f.customer_unique_id
    LEFT JOIN order_gmv g
        ON d.order_id = g.order_id
)

-- 第五步：按月份汇总新老客户情况
SELECT
    order_month AS 订单月份,

    COUNT(DISTINCT CASE
        WHEN customer_type = '新客户'
        THEN customer_unique_id
    END) AS 新客户数量,

    COUNT(DISTINCT CASE
        WHEN customer_type = '老客户'
        THEN customer_unique_id
    END) AS 老客户数量,

    COUNT(DISTINCT CASE
        WHEN customer_type = '新客户'
        THEN order_id
    END) AS 新客户订单数,

    COUNT(DISTINCT CASE
        WHEN customer_type = '老客户'
        THEN order_id
    END) AS 老客户订单数,

    ROUND(SUM(CASE
        WHEN customer_type = '新客户'
        THEN gmv ELSE 0
    END), 2) AS 新客户GMV,

    ROUND(SUM(CASE
        WHEN customer_type = '老客户'
        THEN gmv ELSE 0
    END), 2) AS 老客户GMV

FROM customer_activity
GROUP BY order_month
ORDER BY order_month;



-- =====================================================
-- 07 客户 Cohort 留存分析
-- 统计口径：仅统计已送达订单
-- =====================================================

-- 第一步：提取每位客户首次购买月份
WITH customer_first_month AS (
    SELECT
        c.customer_unique_id,
        MIN(
            DATE_SUB(
                DATE(o.order_purchase_timestamp),
                INTERVAL DAYOFMONTH(o.order_purchase_timestamp) - 1 DAY
            )
        ) AS cohort_month
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp IS NOT NULL
    GROUP BY c.customer_unique_id
),

-- 第二步：提取每位客户每个月的购买活动
customer_active_months AS (
    SELECT DISTINCT
        c.customer_unique_id,
        DATE_SUB(
            DATE(o.order_purchase_timestamp),
            INTERVAL DAYOFMONTH(o.order_purchase_timestamp) - 1 DAY
        ) AS activity_month
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp IS NOT NULL
),

-- 第三步：计算每个客户距离首次购买经过了几个月
cohort_activity AS (
    SELECT
        f.cohort_month,
        a.activity_month,
        f.customer_unique_id,
        TIMESTAMPDIFF(
            MONTH,
            f.cohort_month,
            a.activity_month
        ) AS month_number
    FROM customer_first_month f
    JOIN customer_active_months a
        ON f.customer_unique_id = a.customer_unique_id
),

-- 第四步：统计每个批次的初始客户数量
cohort_size AS (
    SELECT
        cohort_month,
        COUNT(*) AS total_customers
    FROM customer_first_month
    GROUP BY cohort_month
),

-- 第五步：统计各批次每个月的活跃客户数量
cohort_retention AS (
    SELECT
        cohort_month,
        month_number,
        COUNT(DISTINCT customer_unique_id) AS active_customers
    FROM cohort_activity
    GROUP BY
        cohort_month,
        month_number
)

-- 第六步：计算留存率
SELECT
    DATE_FORMAT(r.cohort_month, '%Y-%m') AS 客户批次,
    r.month_number AS 首购后第几个月,
    s.total_customers AS 首购客户数,
    r.active_customers AS 当月活跃客户数,
    ROUND(
        r.active_customers * 100.0 / s.total_customers,
        2
    ) AS 留存率百分比
FROM cohort_retention r
JOIN cohort_size s
    ON r.cohort_month = s.cohort_month
ORDER BY
    r.cohort_month,
    r.month_number;




-- =====================================================
-- 08 Cohort 留存矩阵（M0-M12）
-- 仅统计已送达订单
-- =====================================================

WITH RECURSIVE

-- 1. 每位客户的首次购买月份
customer_first_month AS (
    SELECT
        c.customer_unique_id,
        CAST(
            DATE_FORMAT(
                MIN(o.order_purchase_timestamp),
                '%Y-%m-01'
            ) AS DATE
        ) AS cohort_month
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp IS NOT NULL
    GROUP BY c.customer_unique_id
),

-- 2. 每位客户每个月的购买活动
customer_active_months AS (
    SELECT DISTINCT
        c.customer_unique_id,
        CAST(
            DATE_FORMAT(
                o.order_purchase_timestamp,
                '%Y-%m-01'
            ) AS DATE
        ) AS activity_month
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp IS NOT NULL
),

-- 3. 计算客户首购后经过的月份
cohort_activity AS (
    SELECT
        f.cohort_month,
        a.customer_unique_id,
        TIMESTAMPDIFF(
            MONTH,
            f.cohort_month,
            a.activity_month
        ) AS month_number
    FROM customer_first_month f
    JOIN customer_active_months a
        ON f.customer_unique_id = a.customer_unique_id
),

-- 4. 每个批次的初始客户数
cohort_size AS (
    SELECT
        cohort_month,
        COUNT(*) AS total_customers
    FROM customer_first_month
    GROUP BY cohort_month
),

-- 5. 每个批次每个月的活跃客户数
cohort_retention AS (
    SELECT
        cohort_month,
        month_number,
        COUNT(DISTINCT customer_unique_id) AS active_customers
    FROM cohort_activity
    GROUP BY cohort_month, month_number
),

-- 6. 获取最后一个有购买活动的月份
observation_end AS (
    SELECT MAX(activity_month) AS max_month
    FROM customer_active_months
),

-- 7. 生成0到12个月的月份序列
month_numbers AS (
    SELECT 0 AS month_number
    UNION ALL
    SELECT month_number + 1
    FROM month_numbers
    WHERE month_number < 12
),

-- 8. 生成留存矩阵网格
retention_grid AS (
    SELECT
        s.cohort_month,
        s.total_customers,
        m.month_number,
        CASE
            WHEN DATE_ADD(
                s.cohort_month,
                INTERVAL m.month_number MONTH
            ) <= e.max_month
            THEN COALESCE(r.active_customers, 0)
            ELSE NULL
        END AS active_customers
    FROM cohort_size s
    CROSS JOIN month_numbers m
    CROSS JOIN observation_end e
    LEFT JOIN cohort_retention r
        ON s.cohort_month = r.cohort_month
       AND m.month_number = r.month_number
)

-- 9. 横向展开留存率
SELECT
    DATE_FORMAT(cohort_month, '%Y-%m') AS 客户批次,

    MAX(CASE WHEN month_number = 0
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M0,

    MAX(CASE WHEN month_number = 1
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M1,

    MAX(CASE WHEN month_number = 2
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M2,

    MAX(CASE WHEN month_number = 3
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M3,

    MAX(CASE WHEN month_number = 4
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M4,

    MAX(CASE WHEN month_number = 5
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M5,

    MAX(CASE WHEN month_number = 6
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M6,

    MAX(CASE WHEN month_number = 7
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M7,

    MAX(CASE WHEN month_number = 8
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M8,

    MAX(CASE WHEN month_number = 9
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M9,

    MAX(CASE WHEN month_number = 10
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M10,

    MAX(CASE WHEN month_number = 11
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M11,

    MAX(CASE WHEN month_number = 12
        THEN ROUND(active_customers * 100.0 / total_customers, 2)
    END) AS M12

FROM retention_grid
GROUP BY cohort_month
ORDER BY cohort_month;


USE olist_analytics;

-- 查询已送达订单的最早和最晚购买时间
SELECT
    MIN(order_purchase_timestamp) AS 最早购买时间,
    MAX(order_purchase_timestamp) AS 最晚购买时间,
    DATE(MAX(order_purchase_timestamp)) AS RFM分析截止日期,
    COUNT(*) AS 已送达订单数
FROM olist_orders_dataset
WHERE order_status = 'delivered';



USE olist_analytics;

-- 如果之前创建过同名表，先删除
DROP TABLE IF EXISTS rfm_customer_base;

-- 创建RFM客户基础指标表
CREATE TABLE rfm_customer_base AS

SELECT
    c.customer_unique_id,

    -- R：最近一次购买距离分析截止日的天数
    DATEDIFF(
        '2018-08-29',
        DATE(MAX(o.order_purchase_timestamp))
    ) AS R,

    -- F：已送达订单数量
    COUNT(DISTINCT o.order_id) AS F,

    -- M：累计商品消费金额（不含运费）
    ROUND(SUM(COALESCE(oi.order_gmv, 0)), 2) AS M,

    -- 最近一次购买时间
    MAX(o.order_purchase_timestamp) AS last_purchase_time

FROM olist_orders_dataset o

JOIN olist_customers_dataset c
    ON o.customer_id = c.customer_id

LEFT JOIN (
    SELECT
        order_id,
        SUM(price) AS order_gmv
    FROM olist_order_items_dataset
    GROUP BY order_id
) oi
    ON o.order_id = oi.order_id

WHERE o.order_status = 'delivered'

GROUP BY c.customer_unique_id;





USE olist_analytics;

-- 删除旧评分表
DROP TABLE IF EXISTS rfm_customer_score;

-- 计算RFM百分位排名和评分
CREATE TABLE rfm_customer_score AS

WITH ranked AS (
    SELECT
        customer_unique_id,
        R,
        F,
        M,
        last_purchase_time,

        -- R越小越好，因此按R降序排名
        PERCENT_RANK() OVER (
            ORDER BY R DESC
        ) AS R_pct,

        -- F越大越好
        PERCENT_RANK() OVER (
            ORDER BY F ASC
        ) AS F_pct,

        -- M越大越好
        PERCENT_RANK() OVER (
            ORDER BY M ASC
        ) AS M_pct

    FROM rfm_customer_base
)

SELECT
    customer_unique_id,
    R,
    F,
    M,
    last_purchase_time,

    -- R评分
    CASE
        WHEN R_pct < 0.2 THEN 1
        WHEN R_pct < 0.4 THEN 2
        WHEN R_pct < 0.6 THEN 3
        WHEN R_pct < 0.8 THEN 4
        ELSE 5
    END AS R_score,

    -- F评分
    CASE
        WHEN F_pct < 0.2 THEN 1
        WHEN F_pct < 0.4 THEN 2
        WHEN F_pct < 0.6 THEN 3
        WHEN F_pct < 0.8 THEN 4
        ELSE 5
    END AS F_score,

    -- M评分
    CASE
        WHEN M_pct < 0.2 THEN 1
        WHEN M_pct < 0.4 THEN 2
        WHEN M_pct < 0.6 THEN 3
        WHEN M_pct < 0.8 THEN 4
        ELSE 5
    END AS M_score,

    -- RFM总分
    (
        CASE
            WHEN R_pct < 0.2 THEN 1
            WHEN R_pct < 0.4 THEN 2
            WHEN R_pct < 0.6 THEN 3
            WHEN R_pct < 0.8 THEN 4
            ELSE 5
        END
        +
        CASE
            WHEN F_pct < 0.2 THEN 1
            WHEN F_pct < 0.4 THEN 2
            WHEN F_pct < 0.6 THEN 3
            WHEN F_pct < 0.8 THEN 4
            ELSE 5
        END
        +
        CASE
            WHEN M_pct < 0.2 THEN 1
            WHEN M_pct < 0.4 THEN 2
            WHEN M_pct < 0.6 THEN 3
            WHEN M_pct < 0.8 THEN 4
            ELSE 5
        END
    ) AS RFM_total_score

FROM ranked;




USE olist_analytics;

DROP TABLE IF EXISTS rfm_customer_score;

CREATE TABLE rfm_customer_score AS

WITH ranked AS (
    SELECT
        customer_unique_id,
        R,
        F,
        M,
        last_purchase_time,

        -- R越小越好
        PERCENT_RANK() OVER (
            ORDER BY R DESC
        ) AS R_pct,

        -- M越大越好
        PERCENT_RANK() OVER (
            ORDER BY M ASC
        ) AS M_pct

    FROM rfm_customer_base
),

scored AS (
    SELECT
        customer_unique_id,
        R,
        F,
        M,
        last_purchase_time,

        -- R评分
        CASE
            WHEN R_pct < 0.2 THEN 1
            WHEN R_pct < 0.4 THEN 2
            WHEN R_pct < 0.6 THEN 3
            WHEN R_pct < 0.8 THEN 4
            ELSE 5
        END AS R_score,

        -- F评分：根据实际购买频次划分
        CASE
            WHEN F = 1 THEN 1
            WHEN F = 2 THEN 3
            ELSE 5
        END AS F_score,

        -- M评分
        CASE
            WHEN M_pct < 0.2 THEN 1
            WHEN M_pct < 0.4 THEN 2
            WHEN M_pct < 0.6 THEN 3
            WHEN M_pct < 0.8 THEN 4
            ELSE 5
        END AS M_score

    FROM ranked
)

SELECT
    *,
    R_score + F_score + M_score AS RFM_total_score

FROM scored;



USE olist_analytics;

DROP TABLE IF EXISTS rfm_customer_segment;

CREATE TABLE rfm_customer_segment AS

SELECT
    customer_unique_id,
    R,
    F,
    M,
    R_score,
    F_score,
    M_score,
    RFM_total_score,

    CASE
        WHEN R_score >= 4
             AND F_score >= 3
             AND M_score >= 4
            THEN '高价值客户'

        WHEN R_score <= 2
             AND F_score >= 3
            THEN '待挽留客户'

        WHEN R_score <= 2
             AND F_score = 1
            THEN '流失风险客户'

        WHEN R_score >= 4
             AND F_score = 1
             AND M_score >= 3
            THEN '潜力客户'

        WHEN R_score >= 3
             AND F_score >= 3
            THEN '重要保持客户'

        ELSE '一般客户'
    END AS customer_segment

FROM rfm_customer_score;



SELECT
    customer_segment AS 客户类型,
    COUNT(*) AS 客户数量,
    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM rfm_customer_segment),
        2
    ) AS 客户占比,
    ROUND(AVG(M), 2) AS 平均消费金额,
    ROUND(SUM(M), 2) AS 累计GMV
FROM rfm_customer_segment
GROUP BY customer_segment
ORDER BY 客户数量 DESC;



USE olist_analytics;

DROP TABLE IF EXISTS rfm_customer_segment;

CREATE TABLE rfm_customer_segment AS
SELECT
    customer_unique_id,
    R,
    F,
    M,
    R_score,
    F_score,
    M_score,
    RFM_total_score,

    CASE
        WHEN R_score >= 4
             AND F_score >= 3
             AND M_score >= 4
            THEN '高价值客户'

        WHEN R_score <= 2
             AND F_score >= 3
            THEN '待挽留客户'

        WHEN R_score <= 2
             AND F_score = 1
            THEN '流失风险客户'

        WHEN R_score >= 4
             AND F_score = 1
             AND M_score >= 3
            THEN '潜力客户'

        WHEN R_score >= 3
             AND F_score >= 3
            THEN '重要保持客户'

        ELSE '一般客户'
    END AS customer_segment

FROM rfm_customer_score;



SELECT
    customer_segment AS 客户类型,
    COUNT(*) AS 客户数量,
    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM rfm_customer_segment),
        2
    ) AS 客户占比,
    ROUND(AVG(M), 2) AS 平均消费金额,
    ROUND(SUM(M), 2) AS 累计GMV
FROM rfm_customer_segment
GROUP BY customer_segment
ORDER BY 客户数量 DESC;




SELECT
    customer_segment AS 客户类型,

    COUNT(*) AS 客户数量,

    ROUND(AVG(R), 2) AS 平均最近购买天数,

    ROUND(AVG(F), 2) AS 平均购买订单数,

    ROUND(AVG(M), 2) AS 人均累计GMV,

    ROUND(SUM(M), 2) AS 累计GMV

FROM rfm_customer_segment

GROUP BY customer_segment

ORDER BY AVG(M) DESC;