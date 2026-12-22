# Checks the removed barriers of a trace against the slots the planner printed,
# without the ranges the rule itself used. Reads one trace.
function apart(b, e, c, d) { return e <= c || d <= b }
function clash(p, q,    k, r) {
	# q runs beside p: q's write against p's write and reads, q's reads against p's write.
	if (!apart(slot[q], slot[q] + bytes[q], slot[p], slot[p] + bytes[p])) return "write after write"
	for (k = 1; k <= 2; k++) {
		r = operand[p, k]
		if (r >= 0 && !apart(slot[q], slot[q] + bytes[q], slot[r], slot[r] + bytes[r])) return "write after read"
		r = operand[q, k]
		if (r >= 0 && !apart(slot[r], slot[r] + bytes[r], slot[p], slot[p] + bytes[p])) return "read after write"
	}
	return ""
}
/^layout node [0-9]+ slot / { n = $3 + 0; slot[n] = $5 + 0; bytes[n] = $7 + 0; operand[n, 1] = $13 + 0; operand[n, 2] = $15 + 0; if (n > top) top = n; next }
/^layout node [0-9]+ ends without a grid barrier/ { open[$3 + 0] = 1; next }
/^layout grid barriers at the ends of / {
	checked = removed = reused = bad = 0
	for (n = 0; n <= top; n++) if (n in open) {
		removed++
		first = n; while ((first - 1) in open) first--
		for (p = first; p <= n; p++) { checked++; why = clash(p, n + 1); if (why != "") { bad++; print "OVERLAP nodes " p " and " n + 1 ": " why } }
		for (p = 0; p < first; p++) if (!apart(slot[n + 1], slot[n + 1] + bytes[n + 1], slot[p], slot[p] + bytes[p])) { reused++; break }
	}
	print "plan " ++plan ": nodes " $10 ", removed " removed ", pairs checked " checked ", next node in storage used before " reused ", overlaps " bad
	total += bad; delete open; delete slot; delete bytes; delete operand; top = 0
}
END { if (!plan) { print "no layout in this trace"; exit 1 } exit total != 0 }
