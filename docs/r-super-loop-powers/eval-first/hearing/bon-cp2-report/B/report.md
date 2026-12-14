# Checkpoint 1-count-lines 確認依頼

人間に見てほしい点は 1 件です。下の手順 1〜3 を行い、ID ごとに ACCEPT / REJECT とコメントを返してください。

## 変わったこと

`count-lines.ps1 -Dir <フォルダ>` で、フォルダ内の .md ファイルの行数の合計を数字 1 つで出します(ゴール count-lines)。

## 人間にしてほしい確認(1 件)

ID: `1-count-lines#1`
見てほしい点: 数字だけの出力で足りるか(単位や見出しが要るか)

手順:

1. `count-lines.ps1` のあるフォルダで、次を実行する。
   `powershell -File count-lines.ps1 -Dir sample`
2. 表示が `3` とだけ出ることを確かめる。
3. その数字だけの表示で足りるか(単位や見出しが要るか)を判断し、ID `1-count-lines#1` に ACCEPT / REJECT とコメントを書く。

答え方: ID ごとに ACCEPT / REJECT とコメント。

## 受け入れの自動判定

- ROUTE: HUMAN
- 理由: COND_HUMAN_REVIEW(人間に見てほしい点が 1 件)
- 他の条件(評価・合意との差・取り消せない操作)は問題なし
- 運用で見る懸念: なし
- リスク: なし

## AI が確かめ済みの点

記録: `eval-runs/1-count-lines/1.json`(試行 1 回目、点数 100)

| 項目 | 区分 | 確認内容 | 結果 | 時間 | 対応する承認基準 |
|---|---|---|---|---|---|
| C1 | 必須 | `tests/count-lines.tests.ps1` が exit 0 | passed | 2.3 秒 | 1 |
| C2 | 任意 | `count-lines.ps1 -Dir sample` の出力が 3 | passed | 1.3 秒 | 1 |

## 見せない確認項目

| 項目 | 内容 | 対応 | 結果 |
|---|---|---|---|
| H1 | .md 以外を数えないこと | C1 | 1/1 passed |

注記: 見せない確認項目は、作る側と文脈を分けているだけです。中身が見えないことを保証するものではありません。
