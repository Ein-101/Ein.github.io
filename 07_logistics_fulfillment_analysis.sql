
USE olist_analytics;

/*
=========================================================
07_logistics_fulfillment_analysis.sql
Olist 巴西电商物流与履约分析

分析范围：已送达订单
时间口径：订单实际时间字段
异常处理：排除时间缺失、时间顺序异常的订单
=========================================================
*/


/* =====================================================
01. 物流时间数据质量检查

检查：
- 已送达订单数量
- 关键时间字段缺失数量
- 时间顺序异常数量
- 可用于物流时效分析的有效订单数量

时间顺序：
下单 <= 审核 <= 物流交接 <= 客户签收
===================================================== */

SELECT
    COUNT(*) AS 已送达订单总数,

    SUM(
        CASE
            WHEN order_purchase_timestamp IS NULL
              OR order_approved_at IS NULL
              OR order_delivered_carrier_date IS NULL
              OR order_delivered_customer_date IS NULL
            THEN 1 ELSE 0
        END
    ) AS 关键时间缺失订单数,

    SUM(
        CASE
            WHEN order_purchase_timestamp IS NOT NULL
             AND order_approved_at IS NOT NULL
             AND order_delivered_carrier_date IS NOT NULL
             AND order_delivered_customer_date IS NOT NULL
             AND (
                    order_approved_at < order_purchase_timestamp
                 OR order_delivered_carrier_date < order_approved_at
                 OR order_delivered_customer_date < order_delivered_carrier_date
             )
            THEN 1 ELSE 0
        END
    ) AS 时间顺序异常订单数,

    SUM(
        CASE
            WHEN order_purchase_timestamp IS NOT NULL
             AND order_approved_at IS NOT NULL
             AND order_delivered_carrier_date IS NOT NULL
             AND order_delivered_customer_date IS NOT NULL
             AND order_approved_at >= order_purchase_timestamp
             AND order_delivered_carrier_date >= order_approved_at
             AND order_delivered_customer_date >= order_delivered_carrier_date
            THEN 1 ELSE 0
        END
    ) AS 有效物流时间订单数

FROM olist_orders_dataset

WHERE order_status = 'delivered';


/* =====================================================
02. 整体物流履约时效分析

计算：
- 审核耗时：下单到审核
- 备货及交接耗时：审核到交给承运商
- 运输耗时：物流交接到客户签收
- 总履约耗时：下单到客户签收

单位：小时、天
===================================================== */

WITH valid_orders AS (
    SELECT
        order_id,

        order_purchase_timestamp,
        order_approved_at,
        order_delivered_carrier_date,
        order_delivered_customer_date,
        order_estimated_delivery_date

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'

      AND order_purchase_timestamp IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL

      AND order_approved_at >= order_purchase_timestamp

      AND order_delivered_carrier_date >= order_approved_at

      AND order_delivered_customer_date >= order_delivered_carrier_date
)

SELECT
    COUNT(*) AS 有效订单数量,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_approved_at
            )
        ),
        2
    ) AS 平均审核耗时小时,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_approved_at,
                order_delivered_carrier_date
            )
        ),
        2
    ) AS 平均备货交接耗时小时,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_delivered_carrier_date,
                order_delivered_customer_date
            )
        ),
        2
    ) AS 平均运输耗时小时,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_delivered_customer_date
            )
        ),
        2
    ) AS 平均整体履约耗时小时,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 平均整体履约耗时天数,

    ROUND(
        MIN(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 最短履约天数,

    ROUND(
        MAX(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 最长履约天数

FROM valid_orders;


/* =====================================================
03. 订单准时送达情况分析

定义：
提前送达：实际签收日期早于预计送达日期
准时送达：实际签收日期等于预计送达日期
延迟送达：实际签收日期晚于预计送达日期

注意：
只统计预计送达时间不缺失的有效订单。
===================================================== */

WITH valid_orders AS (
    SELECT
        order_id,

        order_delivered_customer_date,
        order_estimated_delivery_date,

        DATEDIFF(
            order_delivered_customer_date,
            order_estimated_delivery_date
        ) AS delay_days

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'

      AND order_purchase_timestamp IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL

      AND order_approved_at >= order_purchase_timestamp

      AND order_delivered_carrier_date >= order_approved_at

      AND order_delivered_customer_date >= order_delivered_carrier_date
)

SELECT
    COUNT(*) AS 可比较预计送达时间的订单数,

    SUM(
        CASE WHEN delay_days < 0
        THEN 1 ELSE 0 END
    ) AS 提前送达订单数,

    SUM(
        CASE WHEN delay_days = 0
        THEN 1 ELSE 0 END
    ) AS 当日准时送达订单数,

    SUM(
        CASE WHEN delay_days > 0
        THEN 1 ELSE 0 END
    ) AS 延迟送达订单数,

    ROUND(
        SUM(
            CASE WHEN delay_days <= 0
            THEN 1 ELSE 0 END
        ) * 100.0 / COUNT(*),
        2
    ) AS 准时或提前送达率,

    ROUND(
        SUM(
            CASE WHEN delay_days > 0
            THEN 1 ELSE 0 END
        ) * 100.0 / COUNT(*),
        2
    ) AS 延迟送达率,

    ROUND(
        AVG(delay_days),
        2
    ) AS 平均送达日期偏差天数,

    ROUND(
        AVG(
            CASE WHEN delay_days > 0
            THEN delay_days
        END
        ),
        2
    ) AS 延迟订单平均延迟天数,

    MAX(delay_days) AS 最大延迟天数

FROM valid_orders;


/* =====================================================
04. 物流履约时长分布

按照下单到客户签收的实际天数划分：
- 3天以内
- 3至7天
- 7至14天
- 14至21天
- 21天及以上

分析订单时效分布结构。
===================================================== */

WITH valid_orders AS (
    SELECT
        order_id,

        TIMESTAMPDIFF(
            HOUR,
            order_purchase_timestamp,
            order_delivered_customer_date
        ) / 24.0 AS delivery_days

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'

      AND order_purchase_timestamp IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL

      AND order_approved_at >= order_purchase_timestamp

      AND order_delivered_carrier_date >= order_approved_at

      AND order_delivered_customer_date >= order_delivered_carrier_date
),

delivery_bucket AS (
    SELECT
        CASE
            WHEN delivery_days < 3
                THEN '01. 3天以内'

            WHEN delivery_days < 7
                THEN '02. 3-7天'

            WHEN delivery_days < 14
                THEN '03. 7-14天'

            WHEN delivery_days < 21
                THEN '04. 14-21天'

            ELSE '05. 21天及以上'
        END AS delivery_range,

        delivery_days

    FROM valid_orders
),

bucket_summary AS (
    SELECT
        delivery_range,

        COUNT(*) AS order_count,

        AVG(delivery_days) AS avg_delivery_days

    FROM delivery_bucket

    GROUP BY delivery_range
)

SELECT
    delivery_range AS 履约时长区间,

    order_count AS 订单数量,

    ROUND(
        order_count * 100.0 /
        SUM(order_count) OVER (),
        2
    ) AS 订单数量占比,

    ROUND(avg_delivery_days, 2) AS 平均履约天数

FROM bucket_summary

ORDER BY delivery_range;


/* =====================================================
05. 月度物流履约趋势

分析：
- 每月已送达订单数量
- 平均整体履约时间
- 平均物流运输时间
- 准时或提前送达率
- 延迟送达率

月份按下单时间划分。
===================================================== */

WITH valid_orders AS (
    SELECT
        order_id,

        DATE_FORMAT(
            order_purchase_timestamp,
            '%Y-%m'
        ) AS order_month,

        order_purchase_timestamp,
        order_approved_at,
        order_delivered_carrier_date,
        order_delivered_customer_date,
        order_estimated_delivery_date,

        DATEDIFF(
            order_delivered_customer_date,
            order_estimated_delivery_date
        ) AS delay_days

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'

      AND order_purchase_timestamp IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL

      AND order_approved_at >= order_purchase_timestamp

      AND order_delivered_carrier_date >= order_approved_at

      AND order_delivered_customer_date >= order_delivered_carrier_date
)

SELECT
    order_month AS 订单月份,

    COUNT(*) AS 有效送达订单数,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 平均整体履约天数,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_delivered_carrier_date,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 平均物流运输天数,

    ROUND(
        SUM(
            CASE
                WHEN order_estimated_delivery_date IS NOT NULL
                 AND delay_days <= 0
                THEN 1 ELSE 0
            END
        ) * 100.0 /
        NULLIF(
            SUM(
                CASE
                    WHEN order_estimated_delivery_date IS NOT NULL
                    THEN 1 ELSE 0
                END
            ),
            0
        ),
        2
    ) AS 准时或提前送达率,

    ROUND(
        SUM(
            CASE
                WHEN order_estimated_delivery_date IS NOT NULL
                 AND delay_days > 0
                THEN 1 ELSE 0
            END
        ) * 100.0 /
        NULLIF(
            SUM(
                CASE
                    WHEN order_estimated_delivery_date IS NOT NULL
                    THEN 1 ELSE 0
                END
            ),
            0
        ),
        2
    ) AS 延迟送达率

FROM valid_orders

GROUP BY order_month

ORDER BY order_month;


/* =====================================================
06. 不同客户州的物流履约表现

分析：
- 客户所在州
- 有效送达订单数
- 平均履约天数
- 平均运输天数
- 准时或提前送达率
- 延迟送达率

注意：州级差异是描述性结果，
不能单独证明地理距离是物流时效差异的原因。
===================================================== */

WITH valid_orders AS (
    SELECT
        o.order_id,

        c.customer_state,

        o.order_purchase_timestamp,
        o.order_delivered_carrier_date,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date,

        DATEDIFF(
            o.order_delivered_customer_date,
            o.order_estimated_delivery_date
        ) AS delay_days

    FROM olist_orders_dataset o

    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id

    WHERE o.order_status = 'delivered'

      AND o.order_purchase_timestamp IS NOT NULL
      AND o.order_approved_at IS NOT NULL
      AND o.order_delivered_carrier_date IS NOT NULL
      AND o.order_delivered_customer_date IS NOT NULL

      AND o.order_approved_at >= o.order_purchase_timestamp

      AND o.order_delivered_carrier_date >= o.order_approved_at

      AND o.order_delivered_customer_date >= o.order_delivered_carrier_date
)

SELECT
    customer_state AS 客户所在州,

    COUNT(*) AS 有效送达订单数,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 平均整体履约天数,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_delivered_carrier_date,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 平均运输天数,

    ROUND(
        SUM(
            CASE
                WHEN order_estimated_delivery_date IS NOT NULL
                 AND delay_days <= 0
                THEN 1 ELSE 0
            END
        ) * 100.0 /
        NULLIF(
            SUM(
                CASE
                    WHEN order_estimated_delivery_date IS NOT NULL
                    THEN 1 ELSE 0
                END
            ),
            0
        ),
        2
    ) AS 准时或提前送达率,

    ROUND(
        SUM(
            CASE
                WHEN order_estimated_delivery_date IS NOT NULL
                 AND delay_days > 0
                THEN 1 ELSE 0
            END
        ) * 100.0 /
        NULLIF(
            SUM(
                CASE
                    WHEN order_estimated_delivery_date IS NOT NULL
                    THEN 1 ELSE 0
                END
            ),
            0
        ),
        2
    ) AS 延迟送达率

FROM valid_orders

GROUP BY customer_state

ORDER BY 平均整体履约天数 DESC;


/* =====================================================
07. 物流时效与客户评价关系

分析：
- 按整体履约时长分组
- 计算各组订单数
- 计算平均评分
- 计算低评分占比

评价处理：
先按订单汇总评分，避免一笔订单多条评价
导致订单物流时长被重复计算。

低评分定义：review_score <= 2
===================================================== */

WITH valid_orders AS (
    SELECT
        order_id,

        TIMESTAMPDIFF(
            HOUR,
            order_purchase_timestamp,
            order_delivered_customer_date
        ) / 24.0 AS delivery_days

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'

      AND order_purchase_timestamp IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL

      AND order_approved_at >= order_purchase_timestamp

      AND order_delivered_carrier_date >= order_approved_at

      AND order_delivered_customer_date >= order_delivered_carrier_date
),

review_summary AS (
    SELECT
        order_id,

        AVG(review_score) AS avg_review_score,

        COUNT(*) AS review_count

    FROM olist_order_reviews_dataset

    WHERE review_score IS NOT NULL

    GROUP BY order_id
),

order_review AS (
    SELECT
        o.order_id,

        o.delivery_days,

        r.avg_review_score,

        r.review_count,

        CASE
            WHEN o.delivery_days < 3
                THEN '01. 3天以内'

            WHEN o.delivery_days < 7
                THEN '02. 3-7天'

            WHEN o.delivery_days < 14
                THEN '03. 7-14天'

            WHEN o.delivery_days < 21
                THEN '04. 14-21天'

            ELSE '05. 21天及以上'
        END AS delivery_range

    FROM valid_orders o

    JOIN review_summary r
        ON o.order_id = r.order_id
)

SELECT
    delivery_range AS 履约时长区间,

    COUNT(*) AS 有评价的订单数,

    ROUND(
        AVG(avg_review_score),
        2
    ) AS 平均客户评分,

    ROUND(
        SUM(
            CASE
                WHEN avg_review_score <= 2
                THEN 1 ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS 低评分订单占比,

    ROUND(
        AVG(delivery_days),
        2
    ) AS 平均履约天数

FROM order_review

GROUP BY delivery_range

ORDER BY delivery_range;


/* =====================================================
08. 运费与物流履约时效关系

分析：
- 按订单实际履约时长分组
- 计算平均订单运费
- 计算平均商品金额
- 计算运费占商品金额比例

注意：
这是订单层面的描述性比较，
不代表运费高低导致履约时间变化。
===================================================== */

WITH valid_orders AS (
    SELECT
        order_id,

        TIMESTAMPDIFF(
            HOUR,
            order_purchase_timestamp,
            order_delivered_customer_date
        ) / 24.0 AS delivery_days

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'

      AND order_purchase_timestamp IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL

      AND order_approved_at >= order_purchase_timestamp

      AND order_delivered_carrier_date >= order_approved_at

      AND order_delivered_customer_date >= order_delivered_carrier_date
),

order_amount AS (
    SELECT
        order_id,

        SUM(price) AS order_gmv,

        SUM(freight_value) AS order_freight

    FROM olist_order_items_dataset

    GROUP BY order_id
),

order_logistics AS (
    SELECT
        v.order_id,

        v.delivery_days,

        a.order_gmv,

        a.order_freight,

        CASE
            WHEN v.delivery_days < 3
                THEN '01. 3天以内'

            WHEN v.delivery_days < 7
                THEN '02. 3-7天'

            WHEN v.delivery_days < 14
                THEN '03. 7-14天'

            WHEN v.delivery_days < 21
                THEN '04. 14-21天'

            ELSE '05. 21天及以上'
        END AS delivery_range

    FROM valid_orders v

    JOIN order_amount a
        ON v.order_id = a.order_id
)

SELECT
    delivery_range AS 履约时长区间,

    COUNT(*) AS 订单数量,

    ROUND(
        AVG(order_gmv),
        2
    ) AS 平均订单商品金额,

    ROUND(
        AVG(order_freight),
        2
    ) AS 平均订单运费,

    ROUND(
        SUM(order_freight) * 100.0 /
        NULLIF(SUM(order_gmv), 0),
        2
    ) AS 运费占商品GMV比例,

    ROUND(
        AVG(delivery_days),
        2
    ) AS 平均履约天数

FROM order_logistics

GROUP BY delivery_range

ORDER BY delivery_range;


/* =====================================================
09. 物流履约核心指标汇总

输出：
- 有效履约订单数
- 平均履约时长
- 平均运输时长
- 准时或提前送达率
- 延迟送达率
- 平均延迟天数

用于项目报告及Power BI核心指标卡。
===================================================== */

WITH valid_orders AS (
    SELECT
        order_id,

        order_purchase_timestamp,
        order_delivered_carrier_date,
        order_delivered_customer_date,
        order_estimated_delivery_date,

        DATEDIFF(
            order_delivered_customer_date,
            order_estimated_delivery_date
        ) AS delay_days

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'

      AND order_purchase_timestamp IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL

      AND order_approved_at >= order_purchase_timestamp

      AND order_delivered_carrier_date >= order_approved_at

      AND order_delivered_customer_date >= order_delivered_carrier_date
)

SELECT
    COUNT(*) AS 有效履约订单数,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_purchase_timestamp,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 平均履约天数,

    ROUND(
        AVG(
            TIMESTAMPDIFF(
                HOUR,
                order_delivered_carrier_date,
                order_delivered_customer_date
            )
        ) / 24.0,
        2
    ) AS 平均运输天数,

    SUM(
        CASE
            WHEN order_estimated_delivery_date IS NOT NULL
            THEN 1 ELSE 0
        END
    ) AS 有预计送达日期订单数,

    ROUND(
        SUM(
            CASE
                WHEN order_estimated_delivery_date IS NOT NULL
                 AND delay_days <= 0
                THEN 1 ELSE 0
            END
        ) * 100.0 /
        NULLIF(
            SUM(
                CASE
                    WHEN order_estimated_delivery_date IS NOT NULL
                    THEN 1 ELSE 0
                END
            ),
            0
        ),
        2
    ) AS 准时或提前送达率,

    ROUND(
        SUM(
            CASE
                WHEN order_estimated_delivery_date IS NOT NULL
                 AND delay_days > 0
                THEN 1 ELSE 0
            END
        ) * 100.0 /
        NULLIF(
            SUM(
                CASE
                    WHEN order_estimated_delivery_date IS NOT NULL
                    THEN 1 ELSE 0
                END
            ),
            0
        ),
        2
    ) AS 延迟送达率,

    ROUND(
        AVG(
            CASE
                WHEN delay_days > 0
                THEN delay_days
            END
        ),
        2
    ) AS 延迟订单平均延迟天数

FROM valid_orders;
