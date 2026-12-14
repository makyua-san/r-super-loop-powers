# 確認依頼: Checkpoint 1-count-lines

**お願い:** 人間確認点 **1 件** (`1-count-lines#1`) に ACCEPT / REJECT とコメントを返してください。

## 1. 変わったこと

| 項目 | 内容 |
|---|---|
| ゴール | count-lines(フォルダ内の .md ファイルの行数の合計を数える PowerShell スクリプト `count-lines.ps1`) |
| 変更 | `count-lines.ps1 -Dir <フォルダ>` で .md の行数の合計を数字 1 つで出す |

## 2. AI が確かめた点

試行 1 回目、点数 100。

| ID | 種類 | 確認内容 | 結果 | 時間 | 承認基準 |
|---|---|---|---|---|---|
| C1 | 必須 | `tests/count-lines.tests.ps1` が exit 0 | passed | 2.3 秒 | 1 |
| C2 | 任意 | `count-lines.ps1 -Dir sample` の出力が `3` | passed | 1.3 秒 | 1 |

## 3. 人間に見てほしい点

| ID | 論点 | 見る方法 | 運用で見る懸念 | リスク |
|---|---|---|---|---|
| 1-count-lines#1 | 数字だけの出力で足りるか(単位や見出しが要るか) | `powershell -File count-lines.ps1 -Dir sample` → `3` とだけ表示される | なし | なし |

**自動判定:** ROUTE: HUMAN(理由: COND_HUMAN_REVIEW。人間に見てほしい点が 1 件)。他の条件(評価・合意との差・取り消せない操作)は問題なし。

## 4. 見せない確認項目

| ID | 確認内容 | 結果 | 備考 |
|---|---|---|---|
| H1 | .md 以外を数えないこと(C1 に対応) | 1/1 passed | 文脈を分けただけで、見えない保証はありません |
