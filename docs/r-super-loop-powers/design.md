# 設計書 — r-super-loop-powers

<!-- 読み手: 利用者。次の要求を出す前に「もうできているか / どの機能の拡張か / 前に試して足りなかった件か」を確かめるために読む。 -->
<!-- 書き手: Codex の設計書役。A-0 と Checkpoint の振り返り後に更新し、Opus がそのまま保存する。 -->
<!-- 到達度の語彙: できている / 一部 / 取り組んだが足りない / 進行中 / 未着手。推測は (推測) と書く。出典はゴール名とファイル(例: long-term-memory/milestones/5-…/retro.md、assumptions.md H5)。 -->

## 更新履歴

<!-- 行は design-doc.ps1 が足す。Codex は行を書かない。 -->
| 日時 | ゴール | 節目 | 見たコミット | 書き手 |
|---|---|---|---|---|
| 2026-12-09 21:12 | eval-first | A-0 | 4eb63a6 | codex |
| 2026-12-12 12:48 | eval-first | CP:3-acceptance | 29824d3 | codex |
| 2026-12-14 21:37 | eval-first | CP:4-mock-bon | 15b68f7 | codex |
| 2026-12-16 01:08 | eval-first | CP:5-metrics | cefa117 | codex |

## このプロジェクトは何か

Superpowers の上に、担当・成果物・承認ゲート・人間が評価するタイミングを重ねる開発用プラグイン。
要件適合性と未知の低減を目的に、複数の AI が実装と判定を分担し、記録から中断・再開する。
Claude Code 版と Codex CLI 版がある。出典: `README.md`。

## 0. 構成

### 0.1 全体概要(どこで何が動いているか)

| 場所・プロセス | 動くものと接続先 |
|---|---|
| 利用者の開発端末 | Claude Code、Codex CLI、Git を使う。Windows は PowerShell 5.1、macOS は PowerShell 7 と `powershell` 名で呼ぶためのシムを使う。Claude 版は Superpowers と組み合わせる。macOS 対応には後述の未対応箇所が残る。 |
| Claude Code のメインセッション | 通常は Opus が進行と文書作成を担当する。ヒアリング中は利用者が Fable に切り替え、Goal Frame 確定後に Opus に戻す。複数案の生成を手配し、人間の選択を記録する。 |
| Claude のサブエージェント | 代理 Fable が利用者目線で回答し、別のゲート Fable が承認基準との適合を判定する。Sonnet の実装役が承認済みの方針に従って変更する。Best of N ではモデルや指示を変えた案を作る。 |
| PowerShell の委譲・評価ヘルパー | Codex の委譲結果を検査する。評価契約のあるゴールでは計画・環境・見本確認、採点・停止、合意版・受け入れ記録を検査する。候補比較・選択記録と、作業記録からの成績表集計も行う。 |
| 対象プロジェクトの作業ツリー | `docs/r-super-loop-powers/<goal>/` に状態、仮定、判断、提出、判定、受け入れ、振り返りを保存する。評価計画・合意版・実行結果・複数案も置く。共通の設計書は `docs/r-super-loop-powers/design.md`。 |
| Claude Code のフック | 起動・`/clear` 時の再開情報注入、Agent 呼び出し後の文脈計測、応答終了時の日本語・明瞭さの検査を行う。 |
| 並行する作業ツリー | 同じ Checkpoint 内の最大2マイルストーンを別セッションで進める。Git 共通ディレクトリの台帳で状態と合流担当を管理し、元の作業ツリーへ合流する。 |
| Codex CLI 単独の構成 | driver が進行し、proxy・judge・builder・reviewer を `codex exec` で起動する。ネスト実行の成立は未確認。eval-first の評価工程・成績表は移植対象外で、テンプレート同期を維持する。 |
| GitHub Actions | Windows PowerShell 5.1 と macOS PowerShell 7 のジョブを定義する。macOS は専用点検スクリプトで静的検査とテストを行う。現在の macOS 成功を示すものではない。 |

出典: `README.md`、`hooks/hooks.json:3`、`tests/parallel.tests.ps1`、eval-first・`milestones/1-eval-plan/submission.md`〜`milestones/5-metrics/submission.md`、`milestones/5-metrics/acceptance.md`・`retro.md`、`goal-frame.md`「制約」、`docs/superpowers/notes/2026-12-11-macos-port.md`、`.github/workflows/tests.yml`。

この設計書では、実行契約で閲覧を禁じられた `skills/` 配下の実装本体は読んでいない。その部分は README・仕様・検証記録・テスト定義を出典とする。今回テストは実行しておらず、テスト定義と記録された実測を区別して記載する。

### 0.2 主要な機能の流れ(使うコンポーネントの順)

| 機能 | 流れ |
|---|---|
| ゴール開始 | 利用者の依頼 → Goal Seed 保存 → 設計書作成・更新 → 照合スカウト → ヒアリング用の材料 |
| ヒアリング・方向の確定 | 利用者 → メインの Fable → hearing-log・仮定台帳 → Goal Frame → 利用者が強度と方向を確定 |
| 仕様・計画 | Goal Frame → Opus と Superpowers → 代理 Fable・技術 PM の回答と実装アセス → spec・plan・goal-plan・評価計画 |
| 計画の承認 | goal-frame・提出文書・評価計画 → 独立したゲート Fable → Goal Gate → 利用者の Goal Plan 承認 → 評価契約があれば合意版を固定 |
| 実装・機械検査 | 評価契約があれば計画・環境・見本確認を検査 → 実装アセス・委譲文 → Sonnet 実装役 → JSON 報告と Git の状態 → impl-check |
| 技術レビュー・要件適合の判定 | 実装・検証証拠 → 高信頼では Codex 技術レビュー → Opus の提出文書 → ゲート Fable → Implementation Gate |
| 判断不能時の処理 | 未知・制約への接触 → エスカレーション文書 → Fable → 自律続行の判断、または利用者への質問 |
| Checkpoint の受け入れ | 成果・評価結果・ゲート判定・操作記録 → 背景と各質問の理由を含む依頼 → 条件付き省略または人間の受け入れ → 記録・事後報告の検査 → 確定・振り返り・設計書更新 |
| 調査 | 問い → scout → Codex が資料を読む → 結論・根拠・未確認の報告 → 保存・索引・呼び出し記録 |
| 設計書の維持 | A-0 または Checkpoint 後 → design-doc → surveyor → 型の検査 → 保存・履歴追加・遷移条件の確認 |
| グラレコ | 判断・成果・振り返り → Codex の画像生成 → 実画像の存在確認 → Opus がゴール記録へ回収 |
| 境界リセット・再開 | 状態更新・再開の印 → 利用者の `/clear` → SessionStart フック → 評価状態を含む再開パケット → 現在地を復唱して続行 |
| 文脈・応答の検査 | Agent 呼び出し／応答終了 → context-meter／human-message-check → 通知または1回の書き直し → hook-log |
| マイルストーンの並行 | 両担当の候補と利用者の了承 → parallel の作業ツリー準備・評価計画検査 → 子ごとの実装・PASS → 合流担当選出 → ベースへ合流・再開 |
| Codex CLI 単独運用 | 利用者 → driver → proxy・judge・builder・reviewer の子プロセス → 共通のゴール成果物 |
| 評価計画・自動評価 | Goal Frame → eval-plan.md の5要素 → eval-plan の検査 → 環境準備・疎通 → Opus が eval-run を起動 → 採点・記録 → 続行または停止して判断へ |
| 見せない確認項目 | 評価計画の holdout → 実装役への委譲文から省く → eval-run の IncludeHoldout → 通常と分けた結果 → 受け入れ判定 |
| 見本での確認 | 見本 → 人間の確認 → hearing-log にパスと SHA256 を記録 → eval-plan と確認ラウンドを照合 → 実装入口で続行または停止 |
| Best of N | 用途・共通条件・案ごとのモデルと指示 → best-of-n の Init → 生成・保存 → Collect・Compare → 人間が比較 → hearing-log の回答 → Select・不採用案も保持 |
| 仕組み自体の成績表 | call-log・events・聞き取り・機械検査・判定・受け入れ・複数案の記録 → loop-metrics の読取・集計 → 4物差しの先頭値と詳細を Markdown／JSON 表示 → retro に掲載 |
| macOS 対応の点検 | ローカル端末または CI → check-macos → 環境確認・Windows 専用記法の検出・テスト → RESULT と要対応箇所 |

評価工程の出典: eval-first・`milestones/1-eval-plan/submission.md`〜`milestones/5-metrics/submission.md`・各 `decisions.md`。契約なしの既存ゴールは従来の入口・受け入れを保つ。macOS 点検の出典: `scripts/check-macos.ps1`、移植メモ。

**詳しい資料**

- `README.md`: 導入、現行の役割、開始・再開、フック、両版の E2E チェックリスト、v0.14 の変更。
- `docs/superpowers/specs/2026-08-09-r-super-loop-powers-design.md`: 責任分担、成果物、フェーズ、ゲート。
- `docs/superpowers/specs/2026-08-18-r-super-loop-powers-v0.3-design.md`: MVP の HOW 委任、Checkpoint、仮説判断、評価パッケージ。
- `docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.7-design.md`: Sonnet 実装役、Codex の読み取り専用化、impl-check。
- `docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.8-design.md`: ロール憲章の配布、人間向け応答チェック。
- `docs/superpowers/specs/2026-10-10-r-super-loop-powers-v0.9-design.md`: 境界リセット、再開パケット、文脈メーター、記帳。
- `docs/superpowers/specs/2026-10-11-r-super-loop-powers-v0.10-design.md`: スカウトの呼び出し、報告、保存、失敗時の扱い。
- `docs/superpowers/specs/2026-11-06-fable-direct-hearing-design.md`: 直接ヒアリング、受け入れ条件と運用懸念。
- `docs/superpowers/specs/2026-11-08-project-design-doc-design.md`: 設計書の作成・更新・代筆・遷移制御。
- `docs/superpowers/specs/2026-11-16-parallel-milestone-sessions-design.md`: 並行マイルストーン、レビュー後の改訂。
- `docs/superpowers/notes/2026-08-31-codex-smoke.md`: Codex 版の導入、構造化判定、隔離、ネスト実行の検証。
- `docs/superpowers/notes/2026-10-03-v0.7-smoke.md`: モデル疎通、画像生成の実測。
- `docs/superpowers/notes/2026-10-03-v0.8-smoke.md`: Haiku 判定役、応答チェックの実測。
- `docs/superpowers/notes/2026-10-10-v0.9-smoke.md`: 再開、文脈計測、グラレコの実測と未確認事項。
- `docs/superpowers/notes/2026-10-11-v0.10-smoke.md`: スカウトの根拠、Web 制御、閲覧制限、警告の誤検出。
- `docs/superpowers/notes/2026-11-09-v0.12-smoke.md`: 設計書初回作成の実測、更新経路などの未確認事項。
- `docs/superpowers/notes/2026-11-17-v0.13-review-notes.md`: 並行処理の実装判断、仕様との差、残した指摘。
- `docs/superpowers/notes/2026-10-10-context-survey.md`: 文脈消費の調査。
- `docs/superpowers/specs/2026-12-09-eval-first-design.md`: 評価計画、採点・停止、条件付き省略、見本・Best of N・成績表。
- `docs/superpowers/notes/2026-12-11-macos-port.md`: macOS の環境、移植箇所、点検方法、実測と限界。
- `.github/workflows/tests.yml`・`scripts/check-macos.ps1`: 両 OS の CI 定義と macOS 点検。
- `docs/r-super-loop-powers/eval-first/goal-seed.md`・`goal-frame.md`・`goal-plan.md`・`state.md`・`assumptions.md`・`hearing-log.md`: 依頼、合意、工程、現在地、仮定、回答原文。
- `docs/r-super-loop-powers/eval-first/milestones/1-eval-plan/submission.md`・`2-eval-run/submission.md`・`3-acceptance/submission.md`: CP1 までの実装・検証記録。
- `docs/r-super-loop-powers/eval-first/milestones/3-acceptance/acceptance.md`・`retro.md`・`cp1-demo/demo-log.md`: 人間の受け入れと一時ディレクトリでの通し実演。
- `docs/r-super-loop-powers/eval-first/milestones/4-mock-bon/submission.md`・`decisions.md`・`acceptance-1.md`・`acceptance.md`・`retro.md`: 見本・複数案・確認依頼、REJECT 後の修正と再受け入れ。
- `docs/r-super-loop-powers/eval-first/hearing/bon-cp2-report/manifest.json`・`compare.html`・`A/report.md`・`B/report.md`: 実演の条件、候補、比較、選択。
- `docs/r-super-loop-powers/eval-first/milestones/5-metrics/submission.md`・`decisions.md`・`metrics.md`・`acceptance.md`・`retro.md`: 成績表、操作記録、CP3 の受け入れ、数え方と欠測、統合後の残存未知。

## 1. 機能の地図(到達度)

<!-- 1 行 1 機能。到達度は できている / 一部 / 取り組んだが足りない / 進行中 / 未着手。「一部」「取り組んだが足りない」は末尾に → 2 章。 -->

「できている」は出典が示す範囲を指す。README の未チェックの E2E 項目を実施済みとは扱わない。`bin/`・`references/`・`templates/` は、特記しない限り `skills/r-super-loop-powers/` 配下を表す。

| 機能 | 何をする | どこにある(拡張の入口) | つながり | 到達度 |
|---|---|---|---|---|
| ゴールの状態・記録管理 | フェーズ、担当、待ち、次のゲートと events を保存する | `bin/loop-log.ps1`。出典: `tests/loop-log.tests.ps1`、eval-first・M1 submission | 全工程・再開・評価・成績表 | できている |
| Fable 直接ヒアリング | 利用者と直接話し、目的・範囲・強度を確かめる | `references/hearing.md`・`workflow-a.md`。出典: 直接ヒアリング仕様 §4・§5、eval-first・`hearing-log.md` | 設計書照合・Goal Frame・見本 | 一部 → 2 章 |
| 代理ブレスト・仕様計画 | 利用者目線と技術の問いを分担し、計画・アセスを作る | `references/workflow-a.md`、`bin/codex-run.ps1 -Role techpm`。出典: `README.md`、`tests/codex-run.tests.ps1:37` | ヒアリング・Goal Gate・実装 | できている |
| 独立した承認ゲート | 作成担当と別の Fable が承認基準と照合する | `references/workflow-a.md`・`workflow-b.md`。出典: v0.3仕様 D25、eval-first・M3 submission | 計画承認・実装判定・省略 | できている |
| 実装の委譲 | Sonnet が承認済みアセスに従い変更・検証する | `agents/builder.md:1`、同`:65` | 技術 PM・impl-check | できている |
| 実装報告の機械検査 | 報告・変更・HEAD・検証を照合し、評価契約では計画・見本確認も検査する | `bin/impl-check.ps1`。出典: `tests/impl-check.tests.ps1`、eval-first・M1・M4 submission | 実装・提出・見本 | できている |
| 高信頼の技術レビュー | Codex が技術面をレビューする | `bin/codex-run.ps1 -Role reviewer`。出典: v0.7仕様 D41、`tests/codex-run.tests.ps1:45` | 実装・Implementation Gate | できている |
| エスカレーション | 判断不能を自律続行か利用者への質問に振り分ける | `templates/escalation.md`。出典: v0.3仕様 §5・§6.5、`README.md` | 仮定・代理回答・差し戻し | できている |
| Checkpoint の受け入れ・振り返り | AI 確認済みと人間が見る点を分け、受け入れ・省略・事後報告・振り返りを記録する | `templates/human-review-report.md`・`approval-submission.md`・`follow-up.md`、`bin/acceptance-check.ps1`。出典: eval-first・M3〜M5 submission・acceptance | ゲート・操作記録・合意版・設計書 | 一部 → 2 章 |
| 仮定・判断の台帳 | 仮説、低確信の判断、発見した未知を記録する | `assumptions.md`、`milestones/*/decisions.md`。出典: v0.3仕様 §6、eval-first・仮定台帳 | 全工程・評価パッケージ | できている |
| 読み取り専用の調査 | Codex の根拠付き報告と索引を保存する | `bin/scout.ps1`。出典: v0.10スモーク §2・§3 | 照合・計画・原因調査 | できている |
| ハーネス自身のスキル実装の調査 | このリポジトリの `skills/` 内部を調べる | Codex の実行契約。出典: v0.10スモーク §2、eval-first・`hearing-log.md:17` | スカウト・技術 PM・設計書役 | 取り組んだが足りない → 2 章 |
| プロジェクト設計書の維持 | 現状の地図を初回作成し、節目で更新する | `bin/design-doc.ps1`、`tests/design-doc.tests.ps1:131`。出典: eval-first・CP2 更新完了記録 | 開始前の照合・Learning・遷移制御 | 一部 → 2 章 |
| グラレコ生成と回収 | 画像を生成し、存在を確認して回収する | `bin/codex-run.ps1 -Role grareco`・`codex-status.ps1`。出典: v0.9スモーク §3、`tests/codex-status.tests.ps1:41` | 判断・振り返り | できている |
| 境界リセット・再開 | 正本から評価状態を含む再開情報を組む | `bin/resume-packet.ps1`、`hooks/resume-inject.ps1`。出典: eval-first・M2 submission、CP1〜CP3 retro | 状態・委譲・文脈・評価 | 一部 → 2 章 |
| 文脈サイズの計測 | 文脈量を取り、しきい値以上で通知する | `hooks/context-meter.ps1:23`、同`:72` | 境界リセット・hook-log | できている |
| 人間向け応答チェック | 日本語比率と明瞭さを検査し、1回だけ書き直させる | `hooks/human-message-check.ps1`、`hooks/judge-prompt*.md`。出典: v0.8スモーク §2 | ヒアリング・承認・受け入れ依頼 | できている |
| Codex の実行結果・警告 | 完了、画像の有無、境界接触などを報告する | `bin/codex-status.ps1`。出典: `tests/codex-status.tests.ps1`、v0.12スモーク §3 | 全 Codex 委譲・再試行 | 一部 → 2 章 |
| マイルストーンの並行実行 | 2本の作業ツリーを準備し、PASS 後に合流する | `bin/parallel.ps1`、`tests/parallel.tests.ps1`。出典: eval-first・M1 submission | 計画・ゲート・再開・ログ | 一部 → 2 章 |
| ロール・テンプレートの同期 | ロールと Codex 版テンプレートを複写・検証する | `scripts/sync-roles.ps1`・`sync-templates.ps1`。出典: eval-first・M3〜M5 submission の Verify 記録 | 実装役・両版の成果物 | できている |
| 文脈・作業内訳の分析 | トークン、ツール入力、記帳などを集計する | `scripts/ctx-breakdown.js:21`・`turn-kinds.js:9` | 文脈対策の観測 | できている |
| Codex CLI 単独のゴールループ | driver と子プロセスで工程を回す | `skills-codex/r-super-loop-powers/`。出典: `README.md`、Codex移植スモーク、CP3 acceptance #3 | 共通成果物・構造化判定 | 一部 → 2 章 |
| 別ゴール同士の並行 | 異なるゴールの同時実行数と独立性を扱う | 既存並行機能とは別の要求。出典: 並行仕様 §1、eval-first・`hearing-log.md:17` | マイルストーン並行 | 未着手 |
| 評価の事前設計・自動評価環境 | 5要素を計画・検査し、疎通・採点・停滞と試行上限での停止を行う | `bin/eval-plan.ps1`・`eval-run.ps1`・`eval-common.ps1`、`templates/eval-plan.md`。出典: eval-first・M1〜M4 submission、CP1 acceptance | 実装・ゲート・省略・見本 | 一部 → 2 章 |
| モデル・スキルを変えた Best of N | 条件を変えた複数案から人間が選ぶ | `bin/best-of-n.ps1`、`references/evaluation.md`。出典: `tests/best-of-n.tests.ps1`、eval-first・M4 submission・acceptance・retro | 候補比較・見本・確認依頼 | 一部 → 2 章 |
| 評価関数・train/test 分離 | 通常の基準と見せない確認項目を別実行・別記録にする | `bin/eval-run.ps1 -IncludeHoldout`。出典: eval-first・M2 submission、CP1 acceptance #4 | 自動評価・レビュー・省略 | できている |
| 仕組み自体の成績表 | 4物差しの数字を1コマンドで集計し、欠測・出典・観測範囲を表示する | `bin/loop-metrics.ps1 -GoalDir <dir> -Format markdown\|json`。出典: `tests/loop-metrics.tests.ps1`、eval-first・M5 submission・acceptance・retro | 状態・聞き取り・検査・受け入れ・人間待ち | 一部 → 2 章 |
| 見本での確認 | 計画確定前に人間と見本を確認し、変更後は確認記録と照合する | `references/evaluation.md`、`bin/eval-common.ps1`・`eval-plan.ps1`、`templates/hearing-log.md`。出典: eval-first・CP2 acceptance #3・#4 | ヒアリング・計画・実装・合意版 | できている |
| macOS 対応と両 OS の点検 | OS ごとの起動・停止・パス処理と、Windows／macOS の検査を扱う | `scripts/check-macos.ps1`、`.github/workflows/tests.yml`。出典: macOS移植メモ、eval-first・CP3 retro | フック・委譲・状態・並行・評価 | 一部 → 2 章 |

今回の `eval-first` は CP1(M1〜M3)、CP2(M4)、CP3(M5)を人間が受け入れた。CP3 では成績表を最初の版として採り、Claude Code 版に限る範囲を確定し、A3・A12・A14・A15・A17〜A21 を運用で見る懸念へ回した。全マイルストーンの受け入れは済んでいるが、現在の `state.md` は M5 の `learning`。CP3 retro では macOS 対応の取り込み後の push が利用者判断待ちと記録され、ゴールの `done` はまだ記録されていない。出典: eval-first・`state.md`、`milestones/5-metrics/acceptance.md`・`retro.md`、`assumptions.md`。

CP1 はテスト17本、CP2 は18本の合格記録がある。M5 は実装役が19本を1本ずつ別プロセスで実行して全合格、Opus が主要4本を再実行して合格した。CP3 retro は macOS 対応の取り込み後も Windows の19本が全合格とする一方、macOS 静的点検で3か所の未対応を記録している。CP1 の自動省略実演は一時ディレクトリとテスト用ゲート判定によるもので、このゴール自身は人間による受け入れを使った。出典: eval-first・M3〜M5 submission、M5 retro、`goal-frame.md`「このゴール自身の進め方」。

## 2. 取り組んだが足りない(頼み直しでは解決しない件)

<!-- 主張ごとに出典(ゴール名 + ファイル)を書く。分からないことは (推測) と書く。 -->

### Fable 直接ヒアリング

- **試したこと**: メインを Fable に切り替え、整理して返した後に1問だけ聞く方式にした。実ゴールのヒアリングから計画承認、CP1〜CP3 の受け入れまで回答を記録した。M4 では早い見本を出して A-4 終了までに確かめる工程を整えた。
- **足りないこと**: モデル切り替え後の文脈保持、選択画面、記録だけで後段の代理 Fable が回答できるか、利用者負担の減少について、個別の検証結果は揃っていない。
- **止まっている理由**: 仕様はヒアリングの質を自動テストだけで測れないとし、実ゴールと利用者の判断による確認を残している。
- **出典**: RB-99・`docs/superpowers/specs/2026-11-06-fable-direct-hearing-design.md:257`、`README.md`「E2Eテスト」。eval-first・`hearing-log.md`、M3〜M5 acceptance、M4 submission。

### Checkpoint の受け入れ・振り返り

- **試したこと**: CP1〜CP3 の人間による ACCEPT と振り返りを記録した。CP2 で確認依頼を「表中心 + 背景 + 各点の理由」に変更。条件付き省略は合意版固定、4条件照合、自動記録、事後報告、確定入口の検査を実装し、AUTO／HUMAN を実演した。M5 で提出テンプレートに「操作記録」を追加し、コメント・プレースホルダだけなら `unknown` で HUMAN に回す検査を加えた。A11 は検証済み。
- **足りないこと**: 自動省略で実ゴールを確定・マージする運用実績は今回の記録にはない。Checkpoint 範囲の解釈が実ゴールの配置と合うか(A12)は運用確認が残る。
- **止まっている理由**: このゴール自身は従来の人間受け入れで進める制約がある。自動省略はテスト用判定データでの実演まで。A12 は CP3#3 で利用者が運用へ回した。
- **出典**: eval-first・M3 submission・acceptance・retro、M4 submission・acceptance・retro、`milestones/5-metrics/submission.md`・`acceptance.md` #3、`assumptions.md` A11・A12、`goal-frame.md`「制約」。追加検査: `tests/acceptance-check.tests.ps1` の `ops-*`。

### ハーネス自身のスキル実装の調査

- **試したこと**: スカウトに `codex-status.ps1` の警告条件と `loop-log.ps1` の欄名を調べさせた。
- **足りないこと**: 答えが `skills/` 配下にあり、実行契約に従って停止したため本題は未確認。一般の対象プロジェクトを読む調査と異なり、ハーネス自身の主要実装を Codex が読めない。
- **止まっている理由**: スモークでは閲覧制限を維持し、このリポジトリでの調査を `tests/`・`hooks/`・`scripts/`・`docs/` に限った。同じ問いを再送しても契約は変わらない。
- **出典**: v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:31`、同`:43`。eval-first・`hearing-log.md:17`、RB-118。

### プロジェクト設計書の維持

- **試したこと**: 初回・更新・変更なし・代筆、型検査、履歴、記帳、未更新時の遷移拒否を用意した。別プロジェクトの初回作成は9分で回収・保存された。今回の CP1・CP2 後の更新には終了コード0と保存済みの履歴がある。
- **足りないこと**: A-0 の更新・変更なし判定・代筆の実運用は従来スモークで未確認。今回の CP3 後の文書は作成中で、保存・機械検査の結果はまだない。別作業ツリーの未合流ゴールを取り込めない例も残る。
- **止まっている理由**: 更新経路の実績は増えたが、今回の保存・判定は文書作成後の工程。別作業ツリーの記録は、その checkout に存在しなかった。
- **出典**: RB-106／v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:16`・`:35`・`:45`。eval-first・`goal-frame.md`、`state.md`、`codex-runs/design-CP.3-acceptance-1.done.json`・`design-CP.4-mock-bon-1.done.json`、前回設計書の履歴。定義: `tests/design-doc.tests.ps1`。

### 境界リセット・再開

- **試したこと**: 正本から再開パケットを作り、一回限りで注入する仕組みを用意した。`startup` での反映・印の消費・記帳を実測。評価の停止・再開許可・系列変更も表示する。CP1 はリセット3回、CP2 は6回、CP3 は RESUME 1回と STALE 1回を記録した。
- **足りないこと**: `/clear` 注入の詳細検証と文脈・キャッシュ改善の比較測定は揃っていない。完了済み `m3-impl` を未完了と表示する問題が CP3 でも残る。約25時間の受け入れ待ちでは24時間の期限を超え、再開の印が破棄された。
- **止まっている理由**: 消費改善は実運用観測の扱い。古いラベルと印の期限は未対応で、CP3 は state.md から手動で復元した。
- **出典**: v0.9・`docs/superpowers/notes/2026-10-10-v0.9-smoke.md:5`・`:19`・`:63`。eval-first・M2 submission、M3・M4 retro、`milestones/5-metrics/retro.md`「発見された未知」。定義: `tests/resume-packet.tests.ps1`。

### Codex の実行結果・警告

- **試したこと**: シェル起動失敗や禁止領域接触を警告し、グラレコ画像が実在しなければ成功にしない検査を用意した。
- **足りないこと**: 30コマンド中29成功でも「何も読めていない」と警告した例、禁止領域を除外する glob を接触とする偽陽性がある。今回の A-0 でも全コマンド成功に対して誤警告が出た。
- **止まっている理由**: 成功数との照合・除外 glob の誤検出は既知のまま。今回の Goal Frame は範囲に入れず記録だけ残すとした。
- **出典**: v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:37`、v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:44`、`tests/codex-status.tests.ps1:41`・`:67`。eval-first・`goal-frame.md`「参照した学習メモ」。

### マイルストーンの並行実行

- **試したこと**: 作業ツリー準備、子の状態、PASS コミット固定、合流担当の排他選出、合流・中止・後片付けを実装。v0.13 はテスト13本全合格、並行処理80検査。評価契約では準備前の計画検査を追加した。
- **足りないこと**: 実セッション2本を並べた通し確認は未実施。移動ファイルの未追跡検査漏れ、大量パスのコマンド長超過、部分合流後の中止の誤分類、凡例を PASS と読める件が残る。
- **止まっている理由**: 確認は一時リポジトリでの機械検査まで。指摘は最終レビュー後に残され、今回のゴールにも並行候補はなかった。
- **出典**: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:5`・`:26`・`:33`。eval-first・`hearing-log.md:18`、`goal-plan.md`「並行候補」、M1 submission、M5 retro「並行: なし」。

### Codex CLI 単独のゴールループ

- **試したこと**: ローカル導入、スキル可視化、session id・resume、構造化判定、必要文書だけの隔離を検証した。評価関連・見本確認・確認依頼・操作記録のテンプレートを同期した。
- **足りないこと**: 親から子の `codex exec` を起動する前提は4回の試行でも判定不能。GitHub 形式の導入も未検証。eval-first の評価工程・成績表は本体へ移植していない。
- **止まっている理由**: ネスト実行は検証環境のサンドボックス・ランタイム初期化失敗で実ターミナル確認待ち。今回の移植対象外は CP3#3 で利用者が確定した。移す場合は別ゴールとする記録がある。
- **出典**: `docs/superpowers/notes/2026-08-31-codex-smoke.md:6`・`:18`・`:23`、`README.md`「未検証事項: ネスト実行(S2)」。直接ヒアリング仕様`:51`、設計書仕様`:43`。eval-first・M3〜M5 submission、M5 acceptance #3、`assumptions.md` A2。

### 評価の事前設計・自動評価環境

- **試したこと**: 計画の5要素と実装前の機械検査を必須化。疎通・採点・重複しない試行記録・停滞と試行上限での停止・再開許可を実装した。CP1 で小さな CLI の通し実演を受け入れ済み。M4 は見本実体・計画・確認ラウンドの SHA256 を照合し、古い確認なら実装入口で停止する。
- **足りないこと**: `eval-contract: 1` の書き忘れでは検査が働かない(A8)。`needsHuman` 環境が1つでもあるマイルストーンは全基準を自動実行しない(A10)。成果物の指紋は ignore 対象・作業ツリー外を見ず、大規模時の所要時間は未測定。対象ごとの評価環境成立は実運用確認が残る。macOS 未対応箇所は下記にも記録する。
- **止まっている理由**: A8・A10 は CP1 で追加修正せず運用へ回した。環境の道具は同梱せず作業ごとに準備する設計。基準変更は新系列とし、受け入れ時に合意版との差を検出する分担が了承されている。
- **出典**: eval-first・M1〜M4 submission、M3 acceptance #3・#5・#7、M4 acceptance #4、`assumptions.md` A8〜A10・A16、`goal-frame.md`、評価仕様「非ゴール」、M5 retro「発見された未知」。

### モデル・スキルを変えた Best of N

- **試したこと**: Init・Collect・Compare・Select、2案以上と条件差の検査、比較ページ、選択ラウンド参照、不採用案保持を実装。成果物変更後の再収集で選択を消す。実演は Haiku・表中心と Sonnet・確認行動中心を約15秒で作り、利用者が A を選んだ。
- **足りないこと**: 違いが選ぶのに十分かは未確定。案ごとの金額は取得できていない。この環境ではサブエージェントの `.md` 保存が拒まれ、直接保存を指示する手順書と実態が一致しない。
- **止まっている理由**: 十分さは CP3#2 で利用者が運用へ回した。モデルと指示を両方変えており寄与を切り分けていない。保存は本文を返させ Opus が保存して実演し、手順との差は後で直す候補。M5 成績表は不採用案の時間16秒を集計し、金額不明を明記する。
- **出典**: eval-first・M4 submission・decisions・acceptance #2・retro、M5 acceptance #2・retro、`hearing-log.md` ラウンド12・14・16、`assumptions.md` A3・A13・A14、`hearing/bon-cp2-report/manifest.json`。定義: `tests/best-of-n.tests.ps1`。

### 仕組み自体の成績表

- **試したこと**: `loop-metrics.ps1` が記録を読んで4物差しを集計し、Markdown／JSON で表示する。先頭は各1〜2指標、詳細には値・単位・分子・分母・出典・観測範囲・注記を出す。欠測は `null`／「記録なし」とする。人間待ちを `人間: …` に統一し、重複する待ちは二重計上しない。CP3#1 で最初の版として受け入れ、retro に掲載した。
- **足りないこと**: events は12月11日20:08以降で、それ以前の待ちは欠測。前提の食い違いを構造化して数える記録がない。このゴールには agreement・eval-runs・自動省略受け入れがなく、対応する指標は「記録なし」。数字が4物差しを十分表すか、見出し・分類による数え方の妥当性は運用確認が残る。
- **止まっている理由**: 欠けた記録から推定して埋めない。A1 は初版の採用として検証済みだが、数ゴール分で見直す扱い。A18〜A21 は CP3#3 で運用へ回した。前提の食い違いの記録形式を追加するかも運用で見る。
- **出典**: eval-first・`milestones/5-metrics/submission.md`・`decisions.md`・`metrics.md`・`acceptance.md` #1・#3・`retro.md`、`assumptions.md` A1・A7・A18〜A21、`goal-frame.md`「運用で見る懸念」。定義: `tests/loop-metrics.tests.ps1`。

### macOS 対応と両 OS の点検

- **試したこと**: 起動・停止・パス処理を OS 分岐し、PowerShell 7 の macOS 対応と両 OS の CI を追加。移植時は Mac で13ファイル・611項目全合格、preflight・scout の実起動・フック3本を確認した。CP3 確定処理で main の macOS 対応を取り込み、Windows の19本は全合格した。
- **足りないこと**: CP3 の点検で `eval-run.ps1:99` の `-WindowStyle`、同`:262` の `\` 区切り比較、`loop-log.ps1:202` の `$env:SystemRoot` が未対応と記録された。移植メモではゴールループの通し実行、Windows 実機での手動確認、Linux は未確認。シンボリックリンク経由の cwd と再開の印が別表記なら注入されない限界もある。
- **止まっている理由**: macOS 対応は別作業として進み、CP3 の受け入れ後に統合された。retro 時点では3か所が残り、macOS CI は落ちる見込みと記録されている。現在の HEAD の macOS 成功記録はない。
- **出典**: macOS移植・`docs/superpowers/notes/2026-12-11-macos-port.md` §5・§6、`.github/workflows/tests.yml`、`scripts/check-macos.ps1`。eval-first・`milestones/5-metrics/retro.md`「発見された未知」「特記」。

## 3. 要望はあるが未着手

前回ここにあった成績表集計と人間待ちの書式統一は M5 で実装・受け入れ済みとなった。出典: eval-first・`milestones/5-metrics/submission.md`・`acceptance.md`。

- `/eval` という特定コマンドは導入せず、評価の考え方として取り入れる読みを採った。(出典: eval-first・`assumptions.md` A4、M3 acceptance #4)
- 練習課題で仕組みの前後を比べる方式は採らず、実作業記録から成績表を作る方式を選んだ。(出典: eval-first・`hearing-log.md` ラウンド5、`goal-frame.md`)
- 評価工程・成績表の Codex CLI 単独版への移植は対象外。テンプレート同期を維持し、移植するなら別ゴールとする。(出典: eval-first・`goal-frame.md`、M5 submission・acceptance #3、`assumptions.md` A2)
- 別ゴール同士の並行実行、同時実行数・疎結合判定。(出典: `docs/superpowers/specs/2026-11-16-parallel-milestone-sessions-design.md:22`、eval-first・`hearing-log.md:17`、RB-117)
- 出力スタイルの調整。(出典: eval-first・`hearing-log.md:17`、RB-124)
- AI Slop 対策。(出典: eval-first・`hearing-log.md:17`、RB-122)
- ハーネスの自律的進化。(出典: eval-first・`hearing-log.md:17`、RB-88)
- 「実運用ゴールで全然進まない件」への対応。事前資料は課題名までで、具体的な対象・条件は未記載。(出典: eval-first・`hearing-log.md:17`、RB-64)
- 「画像生成に失敗してる？」の調査。既存の画像存在確認とは別に、この課題の調査結果は今回の記録にはない。(出典: eval-first・`hearing-log.md:17`、RB-57。既存検査: `tests/codex-status.tests.ps1:41`)
- ユーザーに見せる内容をコンパクトにする。(出典: eval-first・`hearing-log.md:17`、RB-56)
- grilling の取り入れ。事前資料は課題名のみ。(出典: eval-first・`hearing-log.md:17`、RB-25)
- 完了済みの古い委譲ラベルを未完了と表示する件の修正。CP1 からの候補で CP3 でも未対応。(出典: eval-first・M3・M4・M5 retro「発見された未知」)
- 複数案をサブエージェントが直接保存する手順と、本文を返させ Opus が保存する実態の差の修正。(出典: eval-first・M4 decisions・retro)
- 24時間を超える人間待ちで再開の印が期限切れになる件。期限を延ばすか、人間待ちだけ期限を外すかが候補として記録された。(出典: eval-first・M5 retro「発見された未知」)

## 4. 運用で見る懸念(使いながら確かめる)

既存の継続観測事項と、eval-first の Goal Frame・CP1〜CP3 が運用へ回した項目。M5 で成績表の集計手段が加わったが、改善効果を比較確認した記録ではない。

- AskUserQuestion で Stop フックが発火し、応答チェックされるかは未確認。(出典: `README.md`「プラグインのフック」、v0.8仕様 §2 D53)
- 応答チェックは起動失敗・時間切れ・解析失敗時に通過させ、書き直しは最大1回。実測遅延7〜15秒。CP2 は6回、CP3 は2回の書き直しを記録した。(出典: v0.8スモーク`:14`・`:20`、eval-first・M4・M5 retro)
- 制約が長い再開パケットはファイルから読む経路になる。`/clear` 後の情報保持と、24時間超の待ちで印が失効する件を区別して見る。(出典: v0.9仕様 §3、v0.9スモーク`:65`、eval-first・M5 retro)
- 文脈・キャッシュ消費の削減量は未比較。最大文脈は CP1 約24万、CP2 約18.5万、CP3 約13.9万トークンだが、同条件の比較測定ではない。(出典: v0.9スモーク`:63`、eval-first・M3〜M5 retro)
- グラレコの effort low で画像は生成されたが累計入力量の削減は未確認。2〜3回分を測る扱い。(出典: v0.9スモーク`:33`)
- スカウト移管による Claude の消費削減と、未発見報告・境界警告の偽陽性を実ゴールで見る。(出典: v0.10スモーク`:50`)
- 別作業ツリーの未合流ゴールが設計書に載らない例がある。(出典: v0.12スモーク`:35`)
- 並行実行の新しい作業ツリーでプラグイン・フックが読まれるかは未確認。(出典: RB-119／v0.13レビュー記録`:29`)
- 署名・認証入力が必要なプロジェクトで並行処理のコミットが成立するかは未確認。(出典: RB-119／v0.13レビュー記録`:30`)
- サブモジュール・LFS・sparse checkout・長いパスを含む作業ツリーは未確認。(出典: RB-119／v0.13レビュー記録`:31`)
- 並行処理でコミット失敗時に手動ステージ状態が外れること、失敗後に一部合流済みになることが残る。記録では内容は変わらず再実行可能とする。(出典: RB-119／v0.13レビュー記録`:48`)
- 後片付けの `git worktree prune` はリポジトリ全体に作用し、追加した `info/attributes` 行は残る。(出典: RB-119／v0.13レビュー記録`:50`)
- 最終確認の手間は次の実ゴールの「人間の確認で見つかった点」「人間を待った時間」で見る。成績表は明示された分類・events の観測範囲に限る。(出典: eval-first・`goal-frame.md`、M5 submission・retro)
- 開始工程の増加や間延びは次の実ゴールの所要時間・差し戻し回数で見る。CP1 の小題材では評価計画作成が約1分半だった。(出典: eval-first・`goal-frame.md`、M3 retro)
- 条件付き省略後の質は、その方式の受け入れ後に立った問題件数で見る。CP3 成績表の自動省略分は「記録なし」で、0件とはしない。(出典: eval-first・`goal-frame.md`、M5 retro)
- 成績表の初版は CP3#1 で採用済み(A1)。4物差しを十分表すかは数ゴール分たまった時点で利用者が見る。件数だけで改善・悪化を断定しない。(出典: eval-first・M5 acceptance #1、`assumptions.md` A1、`goal-frame.md`)
- Best of N は不採用案の時間・費用と選択の有用性を見る。CP3 成績表は不採用案16秒、金額不明。改善効果や費用対効果は未確認。(出典: eval-first・`goal-frame.md`、M4 decisions、M5 retro)
- 対象プロジェクトごとの評価環境が動くかは各実ゴールで見る。(出典: eval-first・`goal-frame.md`)
- 新規ゴールの `eval-contract: 1` 書き忘れは A-0 後に確認し、1件でも出れば機械検出を足す候補。CP1 で運用へ回した。(出典: eval-first・`assumptions.md` A8、M3 acceptance #3)
- `needsHuman` を含むマイルストーンは、自動実行されなかった基準数と人間の確認負担を見る。(出典: eval-first・`assumptions.md` A10、M3 acceptance #5)
- 見せない確認項目は文脈分離であり、実装役が読めない保証ではない。この限界込みで受け入れ済み。(出典: eval-first・`assumptions.md` A4、M3 acceptance #4)
- 基準・閾値の途中変更は拒否せず新系列に記録し、受け入れ時に合意版との差を検出する。CP1 の上限変更は `HASH_DIFF: stop` で HUMAN になった。(出典: eval-first・`assumptions.md` A9、M3 acceptance #7・submission)
- 取り消せない操作はゲートが提出文書で判断し、変更一覧は合意時の HEAD から機械作成する。M5 の操作記録欄は未記入を「なし」としない。(出典: eval-first・M3 acceptance #6、M5 submission、`assumptions.md` A11)
- Checkpoint 範囲の番号順・境界キーによる解釈(A12)を次の実ゴールで見る。曖昧なら HUMAN。CP3#3 で運用へ回した。(出典: eval-first・`assumptions.md` A12、M5 acceptance #3)
- 成果物の指紋は ignore 対象と作業ツリー外を見ない。大規模リポジトリの計算時間は未測定。(出典: eval-first・M2 submission、M3 retro)
- `acceptance-check` は M5 の再実行で321秒。全19本を1本ずつ流すと10分を超え、CP3 確定処理での2回の実行は合計20分強だった。(出典: eval-first・M5 submission・retro)
- Best of N の違いの十分さ(A3)は CP3#2 で運用へ回した。使うたびに選んだ理由と「違いが分からなかった」の有無を残し、2〜3回たまった時点で見る。(出典: eval-first・`goal-frame.md`、M5 acceptance #2)
- 各案でモデル・指示の両方を記入し、組を変える手間(A14)を実運用で見る。CP3#3 で了承済み。(出典: eval-first・`assumptions.md` A14、M5 acceptance #3)
- 見本の相対パスをゴール、作業ルートの順に探す規則(A15)は、両方にある・両方にない場合の誤判定を見る。(出典: eval-first・`assumptions.md` A15、M5 acceptance #3)
- 見本確認の機械検査は記録整合まで。変更後の `confirmedRef` に利用者の回答原文があるかを受け入れごとに見て、原文なしが1件でも出れば手直し候補。(出典: eval-first・`goal-frame.md`、`assumptions.md` A16、M4 acceptance #4)
- ラウンド本文の範囲と指紋照合(A17)はパスとの対応までは見ない。記録の書き方による誤停止を実ゴールで見る。(出典: eval-first・`assumptions.md` A17、M5 acceptance #3)
- 評価契約と必須見本を持つ既存ゴールの指紋なし確認記録は実装入口で止まる。該当時は指紋入りのラウンドで再確認する。(出典: eval-first・M4 submission「残存未知リスト」)
- `eval-run.tests.ps1` の `budget-exhausted-not-run` は18ファイル同時実行で失敗し、単独では合格した。CP2 は少数ずつ、M5 は1本ずつ実行した。(出典: eval-first・M4 retro、M5 submission)
- 聞き取り数は見出しの題名に依存する(A18)。次の実ゴールで受け入れラウンドを混ぜていないかを見る。(出典: eval-first・`assumptions.md` A18、M5 acceptance #3)
- 旧形式のゲート判定読取と同内容ファイルの重複排除(A19)は過去記録の誤読がないかを見る。(出典: eval-first・`assumptions.md` A19、M5 acceptance #3)
- 「人間に聞かずに通った割合」(A20)は受け入れ以外の人間待ちから数える。events 開始前の分は欠測。(出典: eval-first・`assumptions.md` A20、M5 acceptance #3)
- 「人間の確認で見つかった点」(A21)は acceptance の findings と follow-ups の明示分類だけを数え、文章から推定しない。分類の付け方によるずれを見る。(出典: eval-first・`assumptions.md` A21、M5 acceptance #3)
- 人間待ちの新書式が実ゴールで守られるかを見る。書式外の待ちは不明扱いで、人間待ちに混ぜない。前提の食い違い件数の記録形式を足すかも運用確認。(出典: eval-first・M5 submission・decisions)
- macOS 移植時の合格は v0.13 時点の実測。統合後の評価関連3か所の未対応、リンク経由の再開、Linux・通し実行の未確認を含め、現在の両 OS の成立は別途記録を要する状態。(出典: macOS移植メモ §5・§6、eval-first・M5 retro)
