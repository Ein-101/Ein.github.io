
from pathlib import Path
import csv
from getpass import getpass

from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL


# ==============================
# 1. 项目路径
# ==============================

BASE_DIR = Path(__file__).resolve().parent
CSV_DIR = BASE_DIR / "data" / "processed_v2"


# CSV文件名与MySQL表名对应关系
TABLES = {
    "olist_customers_dataset.csv": "olist_customers_dataset",
    "olist_orders_dataset.csv": "olist_orders_dataset",
    "olist_products_dataset.csv": "olist_products_dataset",
    "olist_sellers_dataset.csv": "olist_sellers_dataset",
    "olist_order_items_dataset.csv": "olist_order_items_dataset",
    "olist_order_payments_dataset.csv": "olist_order_payments_dataset",
    "olist_order_reviews_dataset.csv": "olist_order_reviews_dataset",
    "olist_geolocation_dataset.csv": "olist_geolocation_dataset",
    "product_category_name_translation.csv":
        "product_category_name_translation",
}


# ==============================
# 2. MySQL连接配置
# ==============================

print("=" * 55)
print("Olist MySQL数据导入前检查")
print("=" * 55)

username = input("请输入MySQL用户名 [root]: ").strip() or "root"
password = getpass("请输入MySQL密码: ")

url = URL.create(
    drivername="mysql+pymysql",
    username=username,
    password=password,
    host="127.0.0.1",
    port=3306,
    database="olist_analytics",
)

engine = create_engine(
    url,
    pool_pre_ping=True,
    connect_args={"connect_timeout": 10},
)


# ==============================
# 3. 统计CSV文件记录数
# ==============================

def count_csv_rows(file_path):
    """统计CSV数据行数，不包含表头。"""

    with open(
        file_path,
        "r",
        encoding="utf-8-sig",
        newline=""
    ) as f:
        reader = csv.reader(f)
        next(reader, None)  # 跳过表头
        return sum(1 for _ in reader)


# ==============================
# 4. 检查数据库和CSV
# ==============================

try:
    with engine.connect() as conn:

        version = conn.execute(
            text("SELECT VERSION()")
        ).scalar()

        print(f"\nMySQL连接成功，版本：{version}")
        print(f"CSV目录：{CSV_DIR}\n")

        print("-" * 80)
        print(
            f"{'数据表':38s}"
            f"{'CSV记录数':>14s}"
            f"{'MySQL记录数':>16s}"
            f"{'状态':>12s}"
        )
        print("-" * 80)

        total_csv = 0
        total_mysql = 0

        for csv_name, table_name in TABLES.items():

            file_path = CSV_DIR / csv_name

            if not file_path.exists():
                print(f"{table_name:38s} CSV文件不存在")
                continue

            csv_count = count_csv_rows(file_path)

            try:
                sql = text(
                    f"SELECT COUNT(*) FROM `{table_name}`"
                )
                mysql_count = conn.execute(sql).scalar()

            except Exception as e:
                print(f"{table_name:38s} 数据库查询失败：{e}")
                continue

            total_csv += csv_count
            total_mysql += mysql_count

            if mysql_count == 0:
                status = "未导入"
            elif mysql_count < csv_count:
                status = "部分导入"
            elif mysql_count == csv_count:
                status = "数量一致"
            else:
                status = "数量超出"

            print(
                f"{table_name:38s}"
                f"{csv_count:14,}"
                f"{mysql_count:16,}"
                f"{status:>12s}"
            )

        print("-" * 80)
        print(f"{'合计':38s}{total_csv:14,}{total_mysql:16,}")
        print("-" * 80)

        print("\n检查结束：本脚本没有修改任何数据库数据。")

except Exception as e:
    print("\n检查失败，请确认MySQL服务和连接信息。")
    print("错误信息：", e)

finally:
    engine.dispose()
