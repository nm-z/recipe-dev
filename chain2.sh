#!/bin/bash
RECIPE_HAND=xfwd bash /home/nate/codex/derive-probe/bisect.sh bisect > /home/nate/claude/var-F1.log 2>&1
cp /home/nate/codex/flash-runtime/runtime.log /home/nate/claude/F1-runtime.log
RECIPE_SYNC_DISPATCH=1 bash /home/nate/codex/derive-probe/bisect.sh bisect > /home/nate/claude/var-F2.log 2>&1
cp /home/nate/codex/flash-runtime/runtime.log /home/nate/claude/F2-runtime.log
