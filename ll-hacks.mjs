// Probe-only edits to amd-nv-cpu.ll: phase clocks in packed_lanes_body (PROBE_ROWS builds only).
import fs from 'node:fs';
const path = process.argv[2];
let l = fs.readFileSync(path, 'utf8');
const s = l.indexOf('define internal i32 @packed_lanes_body(');
const e = l.indexOf('\n}\n', s) + 3;
let b = l.slice(s, e);
const stamp = (k) => `%pst${k}.c = call i64 @recipe.clock()\n`;
const add = (k, from) => `%pst${k}.d = sub i64 %pst${k}.c, %pst${from}.c\n%pst${k}.lead0 = icmp eq i32 %lid, 0\n%pst${k}.lead1 = icmp eq i32 %group, 0\n%pst${k}.lead = and i1 %pst${k}.lead0, %pst${k}.lead1\n%pst${k}.slot = select i1 %pst${k}.lead, i32 ${k}, i32 7\n%pst${k}.at = getelementptr i64, ptr addrspace(1) @probe_rows_clock, i32 %pst${k}.slot\n%pst${k}.old = load volatile i64, ptr addrspace(1) %pst${k}.at, align 8\n%pst${k}.new = add i64 %pst${k}.old, %pst${k}.d\nstore volatile i64 %pst${k}.new, ptr addrspace(1) %pst${k}.at, align 8\n%pph${k}.n = and i32 %node, 511\n%pph${k}.n8 = mul i32 %pph${k}.n, 8\n%pph${k}.i = add i32 %pph${k}.n8, ${k}\n%pph${k}.slot = select i1 %pst${k}.lead, i32 %pph${k}.i, i32 4095\n%pph${k}.at = getelementptr i64, ptr addrspace(1) @probe_phase_clock, i32 %pph${k}.slot\nstore volatile i64 %pst${k}.d, ptr addrspace(1) %pph${k}.at, align 8\n`;
const rep = (a, c) => { const k = b.split(a).length - 1; if (k !== 1) throw new Error(`ll hack x${k} ` + a.slice(0, 50)); b = b.replace(a, c); };
rep('%lid = call i32 @recipe.local.id.x()\n', '%lid = call i32 @recipe.local.id.x()\n' + stamp(0));
rep('\nstage.done:\ncall void @recipe.local.barrier()\n', '\nstage.done:\ncall void @recipe.local.barrier()\n' + stamp(1) + add(1, 0));
rep('\nroute.written:\ncall void @recipe.local.barrier()\n', '\nroute.written:\ncall void @recipe.local.barrier()\n' + stamp(4) + add(4, 0));
rep('\nchunk.done:\n', '\nchunk.done:\n' + stamp(2) + add(2, 0) + ``);
rep('\nexit:\n', '\nexit:\n' + stamp(3) + add(3, 0) + `%pe.lead = and i1 %pst3.lead0, true\n%pe.node = and i32 %node, 511\n%pe.slot0 = add i32 %pe.node, 8\n%pe.slot = select i1 %pe.lead, i32 %pe.slot0, i32 7\n%pe.at = getelementptr i64, ptr addrspace(1) @probe_rows_clock, i32 %pe.slot\n%pe.old = atomicrmw max ptr addrspace(1) %pe.at, i64 %pst3.d monotonic\n%pg.group = and i32 %group, 63\n%pg.node = mul i32 %pe.node, 64\n%pg.at0 = add i32 %pg.node, %pg.group\n%pg.slot = select i1 %pe.lead, i32 %pg.at0, i32 32767\n%pg.at = getelementptr i64, ptr addrspace(1) @probe_group_clock, i32 %pg.slot\nstore volatile i64 %pst3.d, ptr addrspace(1) %pg.at, align 8\n`);
l = l.slice(0, s) + b + l.slice(e);
l = l.replace('define internal i32 @packed_lanes_body(', '@probe_rows_clock = addrspace(1) externally_initialized global [520 x i64] zeroinitializer, align 8\n@probe_phase_clock = addrspace(1) externally_initialized global [4096 x i64] zeroinitializer, align 8\n@probe_group_clock = addrspace(1) externally_initialized global [32768 x i64] zeroinitializer, align 8\ndefine internal i32 @packed_lanes_body(');
fs.writeFileSync(path, l);
