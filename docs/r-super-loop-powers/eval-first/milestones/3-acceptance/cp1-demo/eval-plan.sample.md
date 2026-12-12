# 評価計画 - count-lines

```json
{
    "schemaVersion":  1,
    "acceptance":  "conditional",
    "assumptions":  [
                        {
                            "id":  "A1",
                            "claim":  "Windows PowerShell 5.1 で動く",
                            "evidence":  "$PSVersionTable.PSVersion を実行し 5.1.26100.10248 と確認した",
                            "checkedAt":  "2026-12-12",
                            "result":  "確認済み",
                            "recheckWhen":  "実行環境を変えたとき"
                        }
                    ],
    "criteria":  [
                     {
                         "id":  "C1",
                         "frameCriterion":  "1",
                         "required":  true,
                         "command":  "powershell -NoProfile -ExecutionPolicy Bypass -File tests/count-lines.tests.ps1",
                         "expect":  "exit0",
                         "timeoutSec":  60
                     },
                     {
                         "id":  "C2",
                         "frameCriterion":  "1",
                         "required":  false,
                         "command":  "powershell -NoProfile -ExecutionPolicy Bypass -File count-lines.ps1 -Dir sample",
                         "expect":  "3",
                         "timeoutSec":  60
                     }
                 ],
    "environment":  [
                        {
                            "id":  "E1",
                            "prepare":  "追加の準備は要らない(PowerShell 5.1 だけ)",
                            "probe":  "powershell -NoProfile -Command \u0027$PSVersionTable.PSVersion.Major\u0027",
                            "status":  "planned",
                            "needsHuman":  false,
                            "probeRef":  ""
                        }
                    ],
    "stop":  {
                 "minGain":  1,
                 "plateauRuns":  2,
                 "maxTrials":  3
             },
    "humanReview":  {
                        "1-count-lines":  [

                                          ]
                    },
    "mock":  {
                 "status":  "not-applicable",
                 "target":  "",
                 "artifacts":  [

                               ],
                 "confirmedRef":  "",
                 "reason":  "出力は数字 1 つだけで、見本で形を合わせる必要が無いため"
             },
    "milestones":  {
                       "1-count-lines":  {
                                             "criteria":  [
                                                              "C1",
                                                              "C2"
                                                          ],
                                             "environment":  [
                                                                 "E1"
                                                             ],
                                             "operations":  [

                                                            ]
                                         }
                   },
    "holdout":  [
                    {
                        "id":  "H1",
                        "path":  "evaluation/holdout/h1.ps1",
                        "criterion":  "C1"
                    }
                ]
}
```
