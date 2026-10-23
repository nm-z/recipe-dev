AS = as
LD = ld
SOURCES = $(wildcard src/*.s)
OBJECTS = $(SOURCES:src/%.s=build/%.o)

recipe: $(OBJECTS)
	$(LD) -o $@ $(OBJECTS)

build/%.o: src/%.s
	@mkdir -p build
	$(AS) --64 -o $@ $<

clean:
	rm -rf build recipe

.PHONY: clean
