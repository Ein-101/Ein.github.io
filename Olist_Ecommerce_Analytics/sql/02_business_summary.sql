
USE olist_analytics;

-- Olist 经营大盘核心指标汇总

SELECT
    '订单总量' AS 指标名称,
    COUNT(*) AS 指标值,
    '笔' AS 单位
FROM olist_orders_dataset

UNION ALL

SELECT
    '已送达订单量',
    COUNT(*),
    '笔'
FROM olist_orders_dataset
WHERE order_status = 'delivered'

UNION ALL

SELECT
    '已送达订单占比',
    ROUND(
        SUM(order_status = 'delivered') * 100.0 / COUNT(*),
        2
    ),
    '%'
FROM olist_orders_dataset

UNION ALL

SELECT
    '商品交易金额（GMV）',
    ROUND(SUM(price), 2),
    'BRL'
FROM olist_order_items_dataset

UNION ALL

SELECT
    '运费总额',
    ROUND(SUM(freight_value), 2),
    'BRL'
FROM olist_order_items_dataset

UNION ALL

SELECT
    '商品及运费总额',
    ROUND(SUM(price + freight_value), 2),
    'BRL'
FROM olist_order_items_dataset

UNION ALL

SELECT
    '支付总金额',
    ROUND(SUM(payment_value), 2),
    'BRL'
FROM olist_order_payments_dataset

UNION ALL

SELECT
    '支付记录数',
    COUNT(*),
    '条'
FROM olist_order_payments_dataset

UNION ALL

SELECT
    '有支付记录的订单数',
    COUNT(DISTINCT order_id),
    '笔'
FROM olist_order_payments_dataset

UNION ALL

SELECT
    '客户总数',
    COUNT(DISTINCT customer_unique_id),
    '人'
FROM olist_customers_dataset;
