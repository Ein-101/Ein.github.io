
from pathlib import Path
import pandas as pd

file_path = (
    Path(__file__).resolve().parent
    / "data"
    / "processed_v2"
    / "olist_order_reviews_dataset.csv"
)

df = pd.read_csv(file_path, encoding="utf-8-sig")

print("=" * 60)
print("Olist评价表重复数据检查")
print("=" * 60)

print(f"\nCSV总记录数：{len(df):,}")
print(f"review_id唯一值数量：{df['review_id'].nunique():,}")

# 检查重复review_id
duplicate_mask = df["review_id"].duplicated(keep=False)
duplicate_rows = df[duplicate_mask].sort_values("review_id")

print(f"\n涉及重复review_id的记录数：{len(duplicate_rows):,}")
print(
    "重复review_id的不同编号数量：",
    duplicate_rows["review_id"].nunique()
)

# 检查完全重复的行
exact_duplicates = df.duplicated(keep=False)

print(f"\n涉及完全重复行的记录数：{exact_duplicates.sum():,}")

# 展示重复review_id的前20条
if not duplicate_rows.empty:
    print("\n重复review_id示例：")
    print(duplicate_rows.head(20).to_string(index=False))

# 保存重复记录，便于后续核对
output_path = (
    Path(__file__).resolve().parent
    / "reports"
    / "review_duplicate_check.csv"
)

output_path.parent.mkdir(parents=True, exist_ok=True)

duplicate_rows.to_csv(
    output_path,
    index=False,
    encoding="utf-8-sig"
)

print(f"\n重复记录检查文件已保存：{output_path}")
# 检查 review_id + order_id 组合是否重复
pair_duplicates = df.duplicated(
    subset=["review_id", "order_id"],
    keep=False
)

print("\n组合主键检查：")
print(
    "涉及重复 review_id + order_id 的记录数：",
    pair_duplicates.sum()
)

print(
    "涉及重复组合的数量：",
    df.loc[pair_duplicates, ["review_id", "order_id"]]
      .drop_duplicates()
      .shape[0]
)

print(
    "order_id为空的记录数：",
    df["order_id"].isna().sum()
)

print(
    "review_id为空的记录数：",
    df["review_id"].isna().sum()
)
print("\n检查结束，没有修改原始CSV或MySQL数据。")
