
USE olist_analytics;

/*
=========================================================
06_geographic_analysis.sql
Olist 巴西电商地域经营分析
数据库：olist_analytics
分析对象：客户地域、卖家地域、供需地域关系
主要口径：已送达订单
GMV：商品金额 price，不含运费
=========================================================
*/


/* =====================================================
01. 客户州级经营表现
分析：
- 各州客户数量
- 已送达订单数量
- 商品销售件数
- 商品GMV
- 运费总额
- 州级GMV贡献率
===================================================== */

WITH state_summary AS (
    SELECT
        c.customer_state AS customer_state,

        COUNT(DISTINCT c.customer_unique_id)
            AS customer_count,

        COUNT(DISTINCT o.order_id)
            AS order_count,

        COUNT(oi.order_item_id)
            AS item_count,

        SUM(oi.price)
            AS gmv,

        SUM(oi.freight_value)
            AS freight_total

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    LEFT JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY c.customer_state
)

SELECT
    customer_state AS 客户所在州,

    customer_count AS 客户数量,

    order_count AS 已送达订单数量,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        customer_count * 100.0 /
        SUM(customer_count) OVER (),
        2
    ) AS 客户数量占比,

    ROUND(
        order_count * 100.0 /
        SUM(order_count) OVER (),
        2
    ) AS 订单数量占比,

    ROUND(
        gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS GMV贡献占比,

    ROUND(freight_total, 2) AS 运费总额,

    ROUND(
        gmv / NULLIF(order_count, 0),
        2
    ) AS 平均订单商品金额

FROM state_summary

ORDER BY gmv DESC;


/* =====================================================
02. 巴西五大区域经营表现
区域划分：
North       北部
Northeast   东北部
Central-West 中西部
Southeast   东南部
South       南部
===================================================== */

WITH state_region AS (
    SELECT
        c.customer_state,

        CASE
            WHEN c.customer_state IN (
                'AC', 'AP', 'AM', 'PA',
                'RO', 'RR', 'TO'
            ) THEN 'North'

            WHEN c.customer_state IN (
                'AL', 'BA', 'CE', 'MA',
                'PB', 'PE', 'PI', 'RN', 'SE'
            ) THEN 'Northeast'

            WHEN c.customer_state IN (
                'DF', 'GO', 'MT', 'MS'
            ) THEN 'Central-West'

            WHEN c.customer_state IN (
                'ES', 'MG', 'RJ', 'SP'
            ) THEN 'Southeast'

            WHEN c.customer_state IN (
                'PR', 'RS', 'SC'
            ) THEN 'South'

            ELSE 'Unknown'
        END AS region_name,

        c.customer_unique_id,
        o.order_id,
        oi.order_item_id,
        oi.price,
        oi.freight_value

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    LEFT JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    WHERE o.order_status = 'delivered'
),

region_summary AS (
    SELECT
        region_name,

        COUNT(DISTINCT customer_unique_id)
            AS customer_count,

        COUNT(DISTINCT order_id)
            AS order_count,

        COUNT(order_item_id)
            AS item_count,

        SUM(price)
            AS gmv,

        SUM(freight_value)
            AS freight_total

    FROM state_region

    GROUP BY region_name
)

SELECT
    region_name AS 巴西区域,

    customer_count AS 客户数量,

    order_count AS 已送达订单数量,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS GMV贡献占比,

    ROUND(freight_total, 2) AS 运费总额,

    ROUND(
        gmv / NULLIF(order_count, 0),
        2
    ) AS 平均订单商品金额

FROM region_summary

ORDER BY gmv DESC;


/* =====================================================
03. 卖家州级分布与销售贡献
分析：
- 各州卖家数量
- 实际产生已送达订单的卖家数量
- 商品销售件数
- 商品GMV
- 卖家平均GMV
===================================================== */

WITH seller_summary AS (
    SELECT
        s.seller_state AS seller_state,

        COUNT(DISTINCT s.seller_id)
            AS active_seller_count,

        COUNT(DISTINCT oi.order_id)
            AS order_count,

        COUNT(oi.order_item_id)
            AS item_count,

        SUM(oi.price)
            AS gmv,

        SUM(oi.freight_value)
            AS freight_total

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    JOIN olist_sellers_dataset s
        ON oi.seller_id = s.seller_id

    WHERE o.order_status = 'delivered'

    GROUP BY s.seller_state
)

SELECT
    seller_state AS 卖家所在州,

    active_seller_count AS 产生已送达订单的卖家数量,

    order_count AS 已送达订单数量,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS GMV贡献占比,

    ROUND(
        gmv / NULLIF(active_seller_count, 0),
        2
    ) AS 平均每个活跃卖家GMV,

    ROUND(freight_total, 2) AS 运费总额

FROM seller_summary

ORDER BY gmv DESC;


/* =====================================================
04. 客户州与卖家州的交易关系
分析：
- 客户所在州
- 卖家所在州
- 交易订单数量
- 商品销售件数
- 商品GMV
- 同州交易和跨州交易
===================================================== */

WITH state_trade AS (
    SELECT
        c.customer_state AS customer_state,

        s.seller_state AS seller_state,

        COUNT(DISTINCT o.order_id)
            AS order_count,

        COUNT(oi.order_item_id)
            AS item_count,

        SUM(oi.price)
            AS gmv,

        CASE
            WHEN c.customer_state = s.seller_state
                THEN 'Same State'

            ELSE 'Cross State'
        END AS trade_type

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    JOIN olist_sellers_dataset s
        ON oi.seller_id = s.seller_id

    WHERE o.order_status = 'delivered'

    GROUP BY
        c.customer_state,
        s.seller_state
)

SELECT
    customer_state AS 客户所在州,

    seller_state AS 卖家所在州,

    trade_type AS 交易类型,

    order_count AS 订单数量,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV

FROM state_trade

ORDER BY gmv DESC;


/* =====================================================
05. 同州交易与跨州交易整体对比
以商品明细作为统计单位，避免订单重复归类
===================================================== */

WITH trade_summary AS (
    SELECT
        CASE
            WHEN c.customer_state = s.seller_state
                THEN 'Same State'
            ELSE 'Cross State'
        END AS trade_type,

        COUNT(DISTINCT o.order_id) AS order_count,

        COUNT(oi.order_item_id) AS item_count,

        SUM(oi.price) AS gmv,

        SUM(oi.freight_value) AS freight_total

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    JOIN olist_sellers_dataset s
        ON oi.seller_id = s.seller_id

    WHERE o.order_status = 'delivered'

    GROUP BY
        CASE
            WHEN c.customer_state = s.seller_state
                THEN 'Same State'
            ELSE 'Cross State'
        END
)

SELECT
    trade_type AS 交易类型,

    order_count AS 涉及订单数量,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        item_count * 100.0 /
        SUM(item_count) OVER (),
        2
    ) AS 商品件数占比,

    ROUND(
        gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS GMV贡献占比,

    ROUND(freight_total, 2) AS 运费总额

FROM trade_summary

ORDER BY gmv DESC;


/* =====================================================
06. 客户城市经营表现 TOP 20
分析：
- 客户城市
- 客户数量
- 已送达订单数量
- 商品GMV
===================================================== */

WITH city_summary AS (
    SELECT
        c.customer_city AS customer_city,

        c.customer_state AS customer_state,

        COUNT(DISTINCT c.customer_unique_id)
            AS customer_count,

        COUNT(DISTINCT o.order_id)
            AS order_count,

        COUNT(oi.order_item_id)
            AS item_count,

        SUM(oi.price)
            AS gmv

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    LEFT JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY
        c.customer_city,
        c.customer_state
)

SELECT
    customer_city AS 客户城市,

    customer_state AS 所在州,

    customer_count AS 客户数量,

    order_count AS 已送达订单数量,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV

FROM city_summary

ORDER BY gmv DESC

LIMIT 20;


/* =====================================================
07. 各州GMV帕累托分析
分析：
- 各州GMV排名
- 单州GMV贡献率
- 累计GMV贡献率
===================================================== */

WITH state_gmv AS (
    SELECT
        c.customer_state AS customer_state,

        SUM(oi.price) AS gmv

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY c.customer_state
),

state_rank AS (
    SELECT
        customer_state,

        gmv,

        ROW_NUMBER() OVER (
            ORDER BY gmv DESC
        ) AS gmv_rank,

        SUM(gmv) OVER (
            ORDER BY gmv DESC
            ROWS BETWEEN UNBOUNDED PRECEDING
            AND CURRENT ROW
        ) AS cumulative_gmv

    FROM state_gmv
)

SELECT
    gmv_rank AS GMV排名,

    customer_state AS 客户所在州,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS 单州GMV占比,

    ROUND(
        cumulative_gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS 累计GMV占比

FROM state_rank

ORDER BY gmv_rank;


/* =====================================================
08. 各州月度GMV变化
分析：
- 识别GMV前5名的州
- 观察核心州每个月的GMV和订单变化
===================================================== */

WITH state_gmv AS (
    SELECT
        c.customer_state AS customer_state,

        SUM(oi.price) AS total_gmv

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY c.customer_state
),

top_states AS (
    SELECT
        customer_state

    FROM state_gmv

    ORDER BY total_gmv DESC

    LIMIT 5
),

monthly_state AS (
    SELECT
        DATE_FORMAT(
            o.order_purchase_timestamp,
            '%Y-%m'
        ) AS order_month,

        c.customer_state AS customer_state,

        COUNT(DISTINCT o.order_id)
            AS order_count,

        COUNT(oi.order_item_id)
            AS item_count,

        SUM(oi.price)
            AS gmv

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY
        DATE_FORMAT(
            o.order_purchase_timestamp,
            '%Y-%m'
        ),

        c.customer_state
)

SELECT
    m.order_month AS 订单月份,

    m.customer_state AS 客户所在州,

    m.order_count AS 订单数量,

    m.item_count AS 商品销售件数,

    ROUND(m.gmv, 2) AS 商品GMV

FROM monthly_state m

JOIN top_states t
    ON m.customer_state = t.customer_state

ORDER BY
    m.order_month,
    m.gmv DESC;


/* =====================================================
09. 地域数据质量与整体GMV核对
检查：
- 客户州字段缺失
- 卖家州字段缺失
- 已送达订单数量
- 商品GMV
===================================================== */

SELECT
    COUNT(*) AS 客户记录总数,

    COUNT(
        CASE
            WHEN customer_state IS NULL
                 OR TRIM(customer_state) = ''
            THEN 1
        END
    ) AS 客户州缺失记录数,

    COUNT(
        DISTINCT customer_state
    ) AS 客户州数量

FROM olist_customers_dataset;


SELECT
    COUNT(*) AS 卖家记录总数,

    COUNT(
        CASE
            WHEN seller_state IS NULL
                 OR TRIM(seller_state) = ''
            THEN 1
        END
    ) AS 卖家州缺失记录数,

    COUNT(
        DISTINCT seller_state
    ) AS 卖家州数量

FROM olist_sellers_dataset;


SELECT
    COUNT(DISTINCT o.order_id)
        AS 已送达订单数量,

    COUNT(oi.order_item_id)
        AS 商品销售件数,

    ROUND(SUM(oi.price), 2)
        AS 已送达商品GMV,

    ROUND(SUM(oi.freight_value), 2)
        AS 已送达订单运费总额

FROM olist_orders_dataset o

JOIN olist_order_items_dataset oi
    ON o.order_id = oi.order_id

WHERE o.order_status = 'delivered';
