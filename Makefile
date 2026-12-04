#Copyright (C) 2026 Ivan Gaydardzhiev
#Licensed under the GPL-3.0-only

CC:=$(shell command -v gcc 2>/dev/null || command -v musl-gcc 2>/dev/null || command -v tcc 2>/dev/null || command -v clang 2>/dev/null)
FLAGS=-O2 -static -Wno-format-truncation
SRCS=$(wildcard programs/*.fm)
ifeq ($(strip $(CC)),)
CC=cc
endif

all: ffvm

ffvm: ffvm.c
	$(CC) -o $@ $< $(FLAGS)

programs: ffvm
	for p in $(SRCS); do ./ffvm asm -c $$p > $${p%.fm}.ff; done

test: ffvm
	sh verify.sh

full: ffvm
	sh verify.sh full

selfhost: ffvm
	sh selfhost.sh

clean:
	rm -f ffvm ffvm.new selfhost.state selfhost.state.tmp
