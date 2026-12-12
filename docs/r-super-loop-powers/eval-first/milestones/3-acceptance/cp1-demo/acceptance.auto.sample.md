# acceptance - 1-count-lines

ACCEPT (conditional-auto). Recorded by acceptance-check.ps1 -RecordAuto after a fresh judgement.

- scope: 1-count-lines
- agreement version: 1
- conditions: eval ok / agreement diff none / human review none / irreversible none

```json
{
    "decision":  "ACCEPT",
    "mode":  "conditional-auto",
    "checkpoint":  "1-count-lines",
    "scope":  [
                  "1-count-lines"
              ],
    "agreementVersion":  1,
    "evidence":  [
                     "eval-runs/1-count-lines/1.json"
                 ],
    "evidenceHashes":  {
                           "eval-runs/1-count-lines/1.json":  "c193875f3f57e44dcfe6f158d65ead01198ea91bdf3c21f71cfed1f9f1eb50f7"
                       },
    "gate":  {
                 "1-count-lines":  {
                                       "file":  "milestones/1-count-lines/gate-decision.md",
                                       "sha256":  "0a94c3f3f86098ac138e444abd1901afc6f86698e0e819c78395791b84990be3",
                                       "verdict":  "PASS"
                                   }
             },
    "conditions":  {
                       "eval":  "ok",
                       "diff":  "ok",
                       "humanReview":  "ok",
                       "irreversible":  "none"
                   },
    "changedFiles":  [
                         "count-lines.ps1",
                         "sample/one.md",
                         "tests/count-lines.tests.ps1"
                     ],
    "requestIds":  [

                   ],
    "findings":  [

                 ],
    "at":  "2026-12-12T11:58:48+09:00"
}
```
