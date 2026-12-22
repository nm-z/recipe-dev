# loops over elements and grid barriers of one forward in a generated model module: those of each block function times its calls
/^define internal void @recipe_model_block/ { name = $0; sub(/^define internal void @/, "", name); sub(/\(.*/, "", name); defined++ }
/^}/ { name = "" }
name != "" && ($0 == "call void @recipe.cpu.barrier()" || $0 == "call void @grid_barrier(i32 %threads)") { barriers[name]++ }
name != "" && /^n[0-9]+\..*\.loop:$/ { kind = $0; sub(/^n[0-9]+\./, "", kind); sub(/\.loop:$/, "", kind); loops[name, kind]++ }
name == "" && /^call void @recipe_model_block/ { called = $0; sub(/^call void @/, "", called); sub(/\(.*/, "", called); calls[called]++; blocks++ }
/^define internal void @recipe_model_fused_/ { arms++ }
END {
	for (name in barriers) all += barriers[name] * calls[name]
	for (key in loops) { split(key, part, SUBSEP); by[part[2]] += loops[key] * calls[part[1]]; total += loops[key] * calls[part[1]] }
	printf "blocks %d of %d functions, barriers %d loops %d fused_programs %d", blocks, defined, all, total, arms
	n = asorti(by, names)
	for (i = 1; i <= n; i++) printf " %s=%d", names[i], by[names[i]]
	print ""
}
