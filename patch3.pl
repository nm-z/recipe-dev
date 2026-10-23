undef $/;
my $s = <STDIN>;
$s =~ s/(\t\t\t\t)driver_status\(\n(\t\t\t\t\tBackend::Nvidia,\n\t\t\t\t\t\(driver\.launch\)\(dispatch\.kernel\.object)/$1let launched = driver_status(\n$2/ or die "1";
$s =~ s/(\t\t\t\t\t"native dispatch",\n\t\t\t\t)\)\n/$1);\n\t\t\t\tlaunched?;\n\t\t\t\tif std::env::var_os("RECIPE_SYNC_DISPATCH").is_some() { driver_status(Backend::Nvidia, (driver.synchronize)(), "native dispatch completion") } else { Ok(()) }\n/ or die "2";
# prefix the hand-local text with a newline so the first function is found
$s =~ s/fn hand_local_text\(\) -> String \{ hand_p2p_text\(\)/fn hand_local_text() -> String { format!("\\n{}", hand_p2p_text()/ or die "3";
$s =~ s/\.replace\("membar\.sys", "membar\.gl"\) \}\nfn hand_transport_text/.replace("membar.sys", "membar.gl")) }\nfn hand_transport_text/ or die "4";
print $s;
