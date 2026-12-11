# 設計書 — r-super-loop-powers

<!-- 読み手: 利用者。次の要求を出す前に「もうできているか / どの機能の拡張か / 前に試して足りなかった件か」を確かめるために読む。 -->
<!-- 書き手: Codex の設計書役。A-0 と Checkpoint の振り返り後に更新し、Opus がそのまま保存する。 -->
<!-- 到達度の語彙: できている / 一部 / 取り組んだが足りない / 進行中 / 未着手。推測は (推測) と書く。出典はゴール名とファイル(例: long-term-memory/milestones/5-…/retro.md、assumptions.md H5)。 -->

## 更新履歴

<!-- 行は design-doc.ps1 が足す。Codex は行を書かない。 -->
| 日時 | ゴール | 節目 | 見たコミット | 書き手 |
|---|---|---|---|---|
| 2026-12-09 21:12 | eval-first | A-0 | 4eb63a6 | codex |

## このプロジェクトは何か

Superpowers の上に、担当・成果物・承認ゲート・人間が評価するタイミングを重ねる開発用プラグイン。
要件適合性と未知の低減を目的に、複数の AI が実装と判定を分担し、記録から中断・再開する。
Claude Code 版と Codex CLI 版がある。出典: `README.md`。

## 0. 構成

### 0.1 全体概要(どこで何が動いているか)

| 場所・プロセス | 動くものと接続先 |
|---|---|
| 利用者の開発端末 | Claude Code、Codex CLI、Windows PowerShell 5.1、Git を使う。Claude 版は Superpowers プラグインと組み合わせる。 |
| Claude Code のメインセッション | 通常は Opus が進行と文書作成を担当する。ヒアリング中は利用者が Fable に切り替え、Goal Frame 確定後に Opus に戻す。 |
| Claude のサブエージェント | 代理 Fable が利用者目線で回答し、別のゲート Fable が承認基準との適合を判定する。Sonnet の実装役が承認済みの方針に従ってコードを変更する。 |
| PowerShell の委譲ヘルパー | Codex を技術 PM・技術レビュー・スカウト・設計書役・グラレコとして起動し、実行結果や報告の型を検査する。Claude 版から使う Codex は読み取り専用。 |
| 対象プロジェクトの作業ツリー | `docs/r-super-loop-powers/<goal>/` に状態、仮定、判断、提出、判定、受け入れ、振り返りを保存する。プロジェクト共通の設計書は `docs/r-super-loop-powers/design.md`。 |
| Claude Code のフック | 起動・`/clear` 時の再開情報注入、Agent 呼び出し後の文脈計測、応答終了時の日本語・明瞭さの検査を行う。 |
| 並行する作業ツリー | 同じ Checkpoint 内の最大2マイルストーンを別セッションで進める。Git 共通ディレクトリの台帳で状態と合流担当を管理し、元の作業ツリーへ合流する。 |
| Codex CLI 単独の構成 | driver が進行し、proxy・judge・builder・reviewer を `codex exec` で起動する。Claude 版とは役割の実行方法が異なり、ネスト実行の成立は未確認のまま残る。 |

出典: `README.md`「使い方」「役とモデル(Claude版)」「Codex版」、`hooks/hooks.json:3`、`tests/parallel.tests.ps1:83`、同`:92`、同`:302`。並行処理の説明には、初期仕様を修正した実装時の記録を反映している。

この設計書では、契約で閲覧を禁じられた `skills/` 配下の実装本体は読んでいない。その部分は README・仕様・検証記録・テスト定義を出典とする。今回テストは実行しておらず、テストの定義と過去の実測結果を区別して記載する。

### 0.2 主要な機能の流れ(使うコンポーネントの順)

| 機能 | 流れ |
|---|---|
| ゴール開始 | 利用者の依頼 → Goal Seed 保存 → 設計書作成・更新 → 照合スカウト → ヒアリング用の材料 |
| ヒアリング・方向の確定 | 利用者 → メインの Fable → hearing-log・仮定台帳 → Goal Frame → 利用者が強度と方向を確定 |
| 仕様・計画 | Goal Frame → Opus と Superpowers → 代理 Fable の回答・技術 PM の回答と実装アセス → spec・plan・goal-plan |
| 計画の承認 | goal-frame・提出文書 → 独立したゲート Fable → Goal Gate 判定 → 利用者の Goal Plan 承認 |
| 実装・機械検査 | 実装アセス・委譲文 → Sonnet 実装役 → JSON 報告と Git の状態 → impl-check → 成否と未解決事項 |
| 技術レビュー・要件適合の判定 | 実装・検証証拠 → 高信頼では Codex 技術レビュー → Opus の提出文書 → ゲート Fable → Implementation Gate 判定 |
| 判断不能時の処理 | 未知・制約への接触 → エスカレーション文書 → Fable → 自律続行の判断、または利用者への質問 |
| Checkpoint の受け入れ | 各マイルストーンの成果・判断記録 → 評価パッケージ → 利用者の受け入れ → 確定・振り返り・設計書更新 |
| 調査 | 問い → scout → Codex が資料を読む → 結論・根拠・未確認の報告 → 保存・索引・呼び出し記録 |
| 設計書の維持 | A-0 または Checkpoint 後 → design-doc → surveyor → 型の検査 → 設計書保存・履歴追加・遷移条件の確認 |
| グラレコ | 判断・成果・振り返り → Codex の画像生成 → 実画像の存在確認 → Opus がゴール記録へ回収 |
| 境界リセット・再開 | 状態更新・再開の印 → 利用者の `/clear` → SessionStart フック → 再開パケット → 現在地を復唱して続行 |
| 文脈・応答の検査 | Agent 呼び出し／応答終了 → context-meter／human-message-check → 通知または1回の書き直し → hook-log |
| マイルストーンの並行 | 両担当の候補と利用者の了承 → parallel による作業ツリー準備 → 子ごとの実装・PASS → 合流担当選出 → ベースへ合流・再開 |
| Codex CLI 単独運用 | 利用者 → driver → proxy・judge・builder・reviewer の子プロセス → 共通のゴール成果物 |

**詳しい資料**

- `README.md`: 導入、現行の役割、開始・再開、フック、両版の E2E チェックリスト。
- `docs/superpowers/specs/2026-08-09-r-super-loop-powers-design.md`: 基本の責任分担、成果物、フェーズ、ゲートの設計。
- `docs/superpowers/specs/2026-08-18-r-super-loop-powers-v0.3-design.md`: MVP の HOW 委任、Checkpoint、仮説判断と評価パッケージ。
- `docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.7-design.md`: Sonnet 実装役、Codex の読み取り専用化、impl-check。
- `docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.8-design.md`: ロール憲章の配布と人間向け応答チェック。
- `docs/superpowers/specs/2026-10-10-r-super-loop-powers-v0.9-design.md`: 境界リセット、再開パケット、文脈メーター、記帳の集約。
- `docs/superpowers/specs/2026-10-11-r-super-loop-powers-v0.10-design.md`: スカウトの呼び出し、報告、保存、失敗時の扱い。
- `docs/superpowers/specs/2026-11-06-fable-direct-hearing-design.md`: Fable 直接ヒアリング、受け入れ条件と運用懸念の分離。
- `docs/superpowers/specs/2026-11-08-project-design-doc-design.md`: 設計書の作成・更新・代筆・更新を必須にする仕組み。
- `docs/superpowers/specs/2026-11-16-parallel-milestone-sessions-design.md`: 並行マイルストーンと技術レビュー後の改訂。
- `docs/superpowers/notes/2026-08-31-codex-smoke.md`: Codex 版の導入、構造化判定、隔離、ネスト実行の検証結果。
- `docs/superpowers/notes/2026-10-03-v0.7-smoke.md`: モデル疎通と読み取り専用での画像生成の実測。
- `docs/superpowers/notes/2026-10-03-v0.8-smoke.md`: Haiku 判定役と応答チェックの実測。
- `docs/superpowers/notes/2026-10-10-v0.9-smoke.md`: 再開注入、文脈計測、グラレコの実測と未確認事項。
- `docs/superpowers/notes/2026-10-11-v0.10-smoke.md`: スカウトの根拠の正確さ、Web 制御、閲覧制限、警告の誤検出。
- `docs/superpowers/notes/2026-11-09-v0.12-smoke.md`: 設計書の初回作成の実測と、更新経路などの未確認事項。
- `docs/superpowers/notes/2026-11-17-v0.13-review-notes.md`: 並行処理の実装時の判断、仕様との差、未確認事項、残した指摘。
- `docs/superpowers/notes/2026-10-10-context-survey.md`: 文脈消費の調査。今回の参照は検索で該当した箇所のみ。
- `docs/r-super-loop-powers/eval-first/goal-seed.md`・`state.md`・`assumptions.md`・`hearing-log.md`: 今回の依頼と現在地、仮定台帳、事前資料。

## 1. 機能の地図(到達度)

<!-- 1 行 1 機能。到達度は できている / 一部 / 取り組んだが足りない / 進行中 / 未着手。「一部」「取り組んだが足りない」は末尾に → 2 章。 -->

「できている」は、以下の出典が示す既存機能の範囲を指す。README の未チェックの E2E 項目を、実施済みの受け入れ記録としては扱わない。`bin/` と `references/` は、特記しない限り `skills/r-super-loop-powers/` 配下の場所を表す。

| 機能 | 何をする | どこにある(拡張の入口) | つながり | 到達度 |
|---|---|---|---|---|
| ゴールの状態・記録管理 | フェーズ、担当、待ち、次のゲートを保存し、呼び出しを記録する | `bin/loop-log.ps1`。出典: `tests/loop-log.tests.ps1:34`、同`:95` | 全工程・再開 | できている |
| Fable 直接ヒアリング | 利用者と直接話し、目的・範囲・強度を確かめる | `references/hearing.md`、`references/workflow-a.md`。出典: 直接ヒアリング仕様 §4、§5、`README.md` | 設計書照合・Goal Frame・代理回答 | 一部 → 2 章 |
| 代理ブレスト・仕様計画 | 利用者目線の問いと技術の問いを分担し、仕様・計画・実装アセスを作る | `references/workflow-a.md`、`bin/codex-run.ps1 -Role techpm`。出典: `README.md`「役とモデル」、`tests/codex-run.tests.ps1:37` | ヒアリング・Goal Gate・実装 | できている |
| 独立した承認ゲート | 作成担当とは別の Fable が提出文書を承認基準と照合する | `references/workflow-a.md`・`workflow-b.md`。出典: v0.3仕様 D25、`agents/builder.md:24` | 計画承認・実装判定 | できている |
| 実装の委譲 | Sonnet が承認済みのアセスに従って変更と検証を行う | `agents/builder.md:1`、同`:65` | 技術 PM・impl-check | できている |
| 実装報告の機械検査 | 報告、実際の変更、HEAD、検証・条件の状態を照合する | `bin/impl-check.ps1`。出典: `tests/impl-check.tests.ps1:63`、同`:124`、同`:175` | 実装・提出文書 | できている |
| 高信頼の技術レビュー | Codex が技術面をレビューし、要件適合は Fable に渡す | `bin/codex-run.ps1 -Role reviewer`。出典: v0.7仕様 D41、`tests/codex-run.tests.ps1:45` | 実装・Implementation Gate | できている |
| エスカレーション | 判断不能な件を自律続行か利用者への質問に振り分ける | `templates/escalation.md`、ワークフロー。出典: v0.3仕様 §5、§6.5、`README.md` | 仮定台帳・代理回答・差し戻し | できている |
| Checkpoint の受け入れ・振り返り | 判断を集約して利用者が評価し、結果と未知を次へ残す | `templates/human-review-report.md`・`retrospective-note.md`。出典: v0.3仕様 D29〜D31、§8 | ゲート・判断記録・設計書更新 | 一部 → 2 章 |
| 仮定・判断の台帳 | 仮説、低確信の判断、発見した未知を記録する | `assumptions.md`、`milestones/*/decisions.md`。出典: v0.3仕様 §6、`eval-first/assumptions.md:6` | ヒアリング・実装・評価パッケージ | できている |
| 読み取り専用の調査 | 問いを Codex に渡し、根拠付き報告と索引を保存する | `bin/scout.ps1`。出典: v0.10スモーク §2・§3 | 照合・計画・原因調査 | できている |
| ハーネス自身のスキル実装の調査 | このリポジトリの `skills/` 内部について Codex が調べる | Codex の実行契約。出典: v0.10スモーク §2、`eval-first/hearing-log.md:17` | スカウト・技術 PM・設計書役 | 取り組んだが足りない → 2 章 |
| プロジェクト設計書の維持 | 現状の地図を初回作成し、節目で更新する | `bin/design-doc.ps1`、`tests/design-doc.tests.ps1:131` | 開始前の照合・Learning・遷移制御 | 一部 → 2 章 |
| グラレコ生成と回収 | Codex が画像を作り、画像の存在を確認して回収する | `bin/codex-run.ps1 -Role grareco`・`codex-status.ps1`。出典: v0.9スモーク §3、`tests/codex-status.tests.ps1:41` | 判断記録・振り返り | できている |
| 境界リセット・再開 | 正本のファイルから再開情報を組み、セッションへ注入する | `bin/resume-packet.ps1`、`hooks/resume-inject.ps1:52` | 状態管理・未完了の委譲・文脈計測 | 一部 → 2 章 |
| 文脈サイズの計測 | トランスクリプトから文脈量を取り、しきい値以上で通知する | `hooks/context-meter.ps1:23`、同`:72` | 境界リセット・hook-log | できている |
| 人間向け応答チェック | 日本語比率と明瞭さを検査し、1回だけ書き直させる | `hooks/human-message-check.ps1:124`、`hooks/judge-prompt*.md`。出典: v0.8スモーク §2 | ヒアリング・承認依頼・受け入れ依頼 | できている |
| Codex の実行結果・警告 | 実行の完了や画像の有無、境界への接触などを報告する | `bin/codex-status.ps1`。出典: `tests/codex-status.tests.ps1:41`、v0.12スモーク §3 | 全 Codex 委譲・再試行 | 一部 → 2 章 |
| マイルストーンの並行実行 | 2本の作業ツリーを準備し、PASS 後に合流する | `bin/parallel.ps1`、`tests/parallel.tests.ps1:75` | 計画・ゲート・再開・ログ統合 | 一部 → 2 章 |
| ロール・テンプレートの同期 | ロール定義を実装役へ、テンプレートを Codex 版へ複写・検証する | `scripts/sync-roles.ps1:23`、`scripts/sync-templates.ps1:30` | 実装役・両版の成果物 | できている |
| 文脈・作業内訳の分析 | ログからトークン、ツール別の入力量、記帳などの内訳を集計する | `scripts/ctx-breakdown.js:21`、`scripts/turn-kinds.js:9` | 文脈対策の観測 | できている |
| Codex CLI 単独のゴールループ | driver と子プロセスで同種の工程を回す | `skills-codex/r-super-loop-powers/`。出典: `README.md`「Codex版」、Codex移植スモーク | 共通成果物・構造化判定 | 一部 → 2 章 |
| 別ゴール同士の並行 | 異なるゴールを並行させ、同時実行数と独立性を扱う | 既存の並行機能とは別の要求。出典: 並行仕様 §1、`eval-first/hearing-log.md:17` | マイルストーン並行 | 未着手 |
| 評価の事前設計・自動評価環境 | 評価指標を最初に定め、人間を挟まず評価できる環境を用意する要求を扱う | `docs/r-super-loop-powers/eval-first/goal-seed.md:10`、`state.md:2` | 既存の検証・ゲート・実装ループ | 進行中 |
| モデル・スキルを変えた Best of N | 異なる条件で複数案を作る要求 | `eval-first/goal-seed.md:16`、同`:18` | 評価指標・候補比較 | 未着手 |
| 評価関数・train/test 分離 | `/eval`、評価の偏り、部分最適化への対処を求める | `eval-first/goal-seed.md:24` | 自動評価・レビュー | 未着手 |

今回の `eval-first` は `goal-definition` で、強度とマイルストーンは未確定。Goal Frame、acceptance、retro はまだ無く、仮定台帳にもデータ行は無い。「進行中」は要求を受けてゴール定義を開始した状態であり、自動評価の実装・受け入れ完了を示さない。出典: `eval-first/state.md:2`、`assumptions.md:6`、`hearing-log.md:10`。

## 2. 取り組んだが足りない(頼み直しでは解決しない件)

<!-- 主張ごとに出典(ゴール名 + ファイル)を書く。分からないことは (推測) と書く。出典を付ける。 -->

### Fable 直接ヒアリング

- **試したこと**: メインを Fable に切り替え、整理して返した後に1問だけ聞く方式へ変更した。ヒアリング中の応答チェックには、その会話の型を保つ分岐がある。
- **足りないこと**: モデル切り替え後の文脈保持、選択画面、記録だけで後段の代理 Fable が回答できるか、利用者の負担が減ったかを確認する実ゴールのスモーク結果が、今回読んだ記録には無い。
- **止まっている理由**: 仕様ではヒアリングの質を自動テストだけで測れないとして、実ゴールでの確認と利用者による判断を残している。実施後の判定は今回の資料からは分からない。
- **出典**: RB-99・`docs/superpowers/specs/2026-11-06-fable-direct-hearing-design.md:257`、`hooks/human-message-check.ps1:166`、`README.md`「E2Eテスト」。

### Checkpoint の受け入れ・振り返り

- **試したこと**: MVP では中間マイルストーンを自律進行し、Checkpoint で判断記録を集約して人間が受け入れる工程を定義した。実装役・機械検査・ゲート・受け入れの担当も分けている。
- **足りないこと**: ヒアリングから中間マイルストーン、Checkpoint の受け入れ、振り返りまでを通す本番 E2E の完了記録が、このチェックアウトには無い。v0.7 の時点でも v0.3 からの持ち越しとして明記されている。
- **止まっている理由**: v0.7 では本番 E2E を改訂の範囲外とし、後の E2E で確認する扱いだった。今回のゴール記録も A-0 の段階で、まだ受け入れ結果を持たない。
- **出典**: v0.3・`docs/superpowers/specs/2026-08-18-r-super-loop-powers-v0.3-design.md:167`、v0.7・`docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.7-design.md:126`、eval-first・`hearing-log.md:10`、`state.md:2`。

### ハーネス自身のスキル実装の調査

- **試したこと**: スカウトに `codex-status.ps1` の警告条件と `loop-log.ps1` の欄名を調べさせた。
- **足りないこと**: 答えが `skills/` 配下にあるため、実行契約に従って調査を停止し、本題は未確認となった。一般の対象プロジェクトを読む調査とは異なり、ハーネス自身の主要実装を Codex が読めない。
- **止まっている理由**: スモーク記録では対象プロジェクト向けの閲覧制限を維持し、このリポジトリでの調査を `tests/`・`hooks/`・`scripts/`・`docs/` に限る扱いにした。同じ問いを再送しても、その契約は変わらない。
- **出典**: v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:31`、同`:43`。eval-first・`hearing-log.md:17` に RB-118 として未着手の記載。

### プロジェクト設計書の維持

- **試したこと**: 初回作成・更新・変更なし・代筆の経路、型の検査、履歴、記帳、未更新時の遷移拒否を用意した。別プロジェクトでの初回作成は9分で回収され、保存と記帳まで実測されている。
- **足りないこと**: A-0 の更新と変更なし判定、Checkpoint 後の更新、ヒアリングで設計書を引く流れ、代筆経路の実運用はスモーク記録で未確認。別の作業ツリーで進行するゴールは、合流まで設計書に載らない例も残る。
- **止まっている理由**: 初回作成のスモークでは更新工程を回しておらず、次の実ゴールで見る扱いになった。別作業ツリーの記録については、その checkout に存在しないことが理由として記録されている。
- **出典**: RB-106／v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:16`、同`:35`、同`:45`。テスト定義は `tests/design-doc.tests.ps1:131`、`tests/loop-log.tests.ps1:48`。

### 境界リセット・再開

- **試したこと**: 状態や制約を原文から組む再開パケットと、一回限りの注入を実装した。`startup` 経路で状態が応答に反映され、印の消費とログ記録が実測された。
- **足りないこと**: 対話中の `/clear` による注入、文脈通知を受けた境界リセットの実行、実ゴール1周での平均文脈とキャッシュ再作成の改善は未確認として残る。
- **止まっている理由**: `/clear` 経路は対話セッションでの人間操作が必要で、記録上のスモークでは試していない。消費の改善も、次の実ゴールで測る扱いになっている。
- **出典**: v0.9・`docs/superpowers/notes/2026-10-10-v0.9-smoke.md:5`、同`:19`、同`:63`。現行フックは `hooks/resume-inject.ps1:52`。

### Codex の実行結果・警告

- **試したこと**: シェル起動失敗や禁止領域への接触を警告し、グラレコでは画像が実在しなければ成功にしない検査を用意した。
- **足りないこと**: 設計書作成のスモークでは、30コマンド中29成功でも「何も読めていない」とする警告が出た。また、禁止領域を除外する glob 自体を接触として検出する偽陽性が続いている。
- **止まっている理由**: v0.12 の記録では成功コマンド数との照合を次版候補として残し、除外 glob の誤検出も既知のまま記録している。同じ作業の再実行で解消した記録は無い。
- **出典**: v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:37`、v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:44`、`tests/codex-status.tests.ps1:41`、同`:67`。

### マイルストーンの並行実行

- **試したこと**: 作業ツリーの準備、子の状態、PASS したコミットの固定、合流担当の排他選出、合流・中止・後片付けを実装した。v0.13 の記録ではテスト13本すべて合格、並行処理は80検査とされる。
- **足りないこと**: 2つの実セッションを並べた通し確認は未実施。残した指摘には、移動されたファイルをベースの未追跡ファイル検査が見逃す件、大量パスによるコマンド長超過、部分合流後の中止記録の誤分類、判定ファイル先頭の凡例を PASS と読める件がある。
- **止まっている理由**: 確認は一時リポジトリでの機械検査までで、実セッションの確認は別に残した。上記の指摘は最終レビュー後に直さず残したものとして記録されており、再実行で解消する問題とはされていない。
- **出典**: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:5`、同`:26`、同`:33`。eval-first・`hearing-log.md:18` にも確認待ち・通し確認未実施の記載。

### Codex CLI 単独のゴールループ

- **試したこと**: ローカルパスによる導入とスキル可視化、session id と resume、構造化判定、必要文書だけを置く隔離を検証した。
- **足りないこと**: 親 Codex から子の `codex exec` を起動する前提は、4回の試行を経ても判定不能。GitHub 形式の導入も未検証。Claude 版で後に加わった機能には、Codex 版への工程反映を範囲外としたものがある。
- **止まっている理由**: ネスト実行は検証環境固有のサンドボックス・ランタイム初期化の失敗に阻まれ、実ターミナルでの確認待ちとなった。後続機能の反映は各改訂で対象外と明記されている。
- **出典**: Codex移植・`docs/superpowers/notes/2026-08-31-codex-smoke.md:6`、同`:18`、同`:23`、`README.md`「未検証事項: ネスト実行(S2)」。直接ヒアリング仕様`:51`、設計書仕様`:43`。

## 3. 要望はあるが未着手

このチェックアウトには acceptance の「次回」や hearing-log の終了結論はまだ無い。以下は今回の Goal Seed と、事前資料に記録された未着手の要求。

- モデルやスキルを変えて N 個の候補を作る Best of N。評価指標を決めきれない場合の検討も依頼されている。(出典: eval-first・`goal-seed.md:16`、同`:18`、RB-134)
- `/eval` の取り入れ、偏りを抑えた評価関数、train/test 分離による部分最適化への対処。(出典: eval-first・`goal-seed.md:24`、RB-36)
- 別ゴール同士の並行実行と、同時実行数・疎結合判定。同一ゴール内のマイルストーン並行とは別の要求として残る。(出典: 並行仕様・`docs/superpowers/specs/2026-11-16-parallel-milestone-sessions-design.md:22`、eval-first・`hearing-log.md:17`、RB-117)
- 出力スタイルの調整。(出典: eval-first・`hearing-log.md:17`、RB-124)
- AI Slop 対策。(出典: eval-first・`hearing-log.md:17`、RB-122)
- ハーネスの自律的進化。(出典: eval-first・`hearing-log.md:17`、RB-88)
- 「実運用ゴールで全然進まない件」への対応。事前資料には課題名までが記録され、具体的な対象と条件はまだ書かれていない。(出典: eval-first・`hearing-log.md:17`、RB-64)
- 「画像生成に失敗してる？」という調査要求。画像の存在確認は既存機能だが、この課題の調査結果は今回のゴール記録には無い。(出典: eval-first・`hearing-log.md:17`、RB-57。既存の存在確認: `tests/codex-status.tests.ps1:41`)
- ユーザーに見せる内容をコンパクトにする。(出典: eval-first・`hearing-log.md:17`、RB-56)
- grilling の取り入れ。事前資料には課題名だけが記録されている。(出典: eval-first・`hearing-log.md:17`、RB-25)

## 4. 運用で見る懸念(使いながら確かめる)

`eval-first` の Goal Frame はまだ無く、このゴールで確定した「運用で見る懸念」は未記録。以下は既存の開発記録が未確認・継続観測として残している項目。

- AskUserQuestion による質問で Stop フックが発火し、応答チェックの対象になるかは未確認。(出典: `README.md`「プラグインのフック」、v0.8仕様 §2 D53)
- 応答チェックは判定役の起動失敗・時間切れ・解析失敗時には通過させる。また書き直しは最大1回で、判定役の呼び出しには実測7〜15秒の遅延がある。(出典: `hooks/human-message-check.ps1:98`、同`:125`、同`:185`、v0.8・`docs/superpowers/notes/2026-10-03-v0.8-smoke.md:14`、同`:20`)
- 再開パケットは制約を削らず保持するため、制約部分だけで注入目安を超える場合はファイルから読む経路になる。実際の再開で情報が保持されるかは、未確認の `/clear` 経路と合わせて見る項目。(出典: v0.9仕様 §3、`hooks/resume-inject.ps1:102`、v0.9スモーク`:65`)
- 文脈対策によって実ゴールの平均文脈や空白後のキャッシュ再作成がどれだけ減ったかは未計測。(出典: v0.9・`docs/superpowers/notes/2026-10-10-v0.9-smoke.md:63`)
- グラレコの effort を low にした実測では画像は生成されたが、累計入力量の削減は確認されていない。記録では2〜3回分を測る扱い。(出典: v0.9・`docs/superpowers/notes/2026-10-10-v0.9-smoke.md:33`)
- スカウトへの移管で Claude 側の消費が減るか、見つからない報告や境界警告の偽陽性がどれだけ起きるかは、実ゴールでの継続観測として残る。(出典: v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:50`)
- 別作業ツリーの未合流ゴールが設計書に載らない場合がある。初回作成の実例では、別作業ツリーにある長期記憶のゴールを取り込めなかった。(出典: v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:35`)
- 並行実行で新しい作業ツリーを開いたとき、Claude Code がプラグインとフックを読み込むかは未確認。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:29`)
- コミットの署名や認証入力を必要とする対象プロジェクトで、並行処理のスクリプトによるコミットが成立するかは未確認。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:30`)
- サブモジュール・LFS・sparse checkout・長いパスを含む対象での作業ツリー作成は未確認。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:31`)
- 並行処理には、コミット失敗時に手動のステージ状態が外れることや、合流途中の失敗で一部処理が済んだ状態になることが残る。記録ではファイルの内容は変わらず、合流の再実行は安全とされる。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:48`)
- 並行処理の後片付けで使う `git worktree prune` はリポジトリ全体に作用し、追加した `info/attributes` の行は後片付け後も残る。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:50`)
