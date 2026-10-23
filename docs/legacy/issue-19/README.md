# Issue 19: complete committed assembly link snapshot

The frozen root commit is `3273b30cd162d5c63309f34001d3383cbff5c98b`. A git archive of that exact commit was extracted into the new isolated Archy directory `/home/nate/work/recipe-asm-members/legacy-link-3273b30-20261003`. Root uncommitted files were excluded by git archive. No source hash scan was performed.

The real check ran `make -B recipe` there. [current-link.log](../../evidence/issue-19/current-link.log) contains every as invocation and the complete ld command, with exit status 0. [current-link-check.txt](../../evidence/issue-19/current-link-check.txt) contains the resulting recipe binary hash, ELF header, file identification, and as/ld versions. The historical checks-member log, binary/source hash records, and dynamic-symbol output remain preserved separately.

For independent reproduction on Archy, run `bash docs/legacy/issue-19/reproduce.sh /path/to/root/repository /path/to/new/isolated/directory`. The script freezes the same commit and rejects an existing destination. It assembles all src/*.s and links recipe using the committed Makefile, libc, and libm.

This packet establishes a complete clean as/ld link of recipe. It does not establish holder, GPU, model, or throughput behavior. No binary was executed, GPU command issued, or holder changed. Independent QC must reproduce the link before lead closure.
