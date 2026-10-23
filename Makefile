AS = as
LD = ld
SOURCES = $(wildcard src/*.s)
OBJECTS = $(SOURCES:src/%.s=build/%.o)

recipe: $(OBJECTS)
	$(LD) -o $@ -dynamic-linker /lib64/ld-linux-x86-64.so.2 $(OBJECTS) -lc

build/%.o: src/%.s
	@mkdir -p build
	$(AS) --64 -o $@ $<

clean:
	rm -rf build recipe

.PHONY: clean
