import fs from "node:fs";

const path = process.argv[2];
let text = fs.readFileSync(path, "utf8");
const fromBlocks = "let blocks = builder.integer(\"block_count\")?;";
const toBlocks = "let blocks = std::env::var(\"PROBE_BLOCKS\").ok().map_or(builder.integer(\"block_count\")?, |text| text.parse().unwrap());";
const fromUnread = "require(unread.is_empty(), format!(";
const toUnread = "require(unread.is_empty() || std::env::var_os(\"PROBE_BLOCKS\").is_some(), format!(";
if (text.split(fromBlocks).length !== 2) throw new Error("block_count anchor mismatch");
if (text.split(fromUnread).length !== 2) throw new Error("unread anchor mismatch");
text = text.replace(fromBlocks, toBlocks).replace(fromUnread, toUnread);
fs.writeFileSync(path, text);
