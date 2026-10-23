# Issue 37: obsolete gate superseded by explicit deletion

Nate deleted anti-slop. The October 3 assembly member order states: "Anti-slop was deleted by Nate, never run it." That explicit instruction supersedes the original issue's requirement to obtain anti-slop PASS before coordination delivery. This packet records that supersession for lead publication and independent QC. It does not invent a replacement gate or claim a historical PASS.

The historical failure remains in [original-issue.json](../../evidence/issue-37/original-issue.json): artifact `/home/nate/claude/asm-port/recipe-predict/differential/exch-entry-request.txt`, SHA256 `c7bb7a1ce47e3c016cf3f40b3c091894402058d8552784c2751f905725208973`, gate status FAIL, rule CORE, exit 1, and one delivery after the failure. The saved issue comments preserve subsequent coordination data. The order is retained in [assembly-member-order.md](../../evidence/issue-37/assembly-member-order.md).

Current coordination uses literal requests and data fields. Check: `bash docs/legacy/issue-37/check.sh`. This inspects the saved deletion instruction and historical failure fields. It never invokes the deleted gate. Independent QC and the lead own closure.
