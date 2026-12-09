# FFVM

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24998335.svg)](https://doi.org/10.5281/zenodo.24998335)

A virtual machine whose CPU is an FFmpeg filtergraph. The whole machine state is one 256x256 16-bit grayscale frame, one step of execution is one pass of that frame through a fixed `geq` filter, and the next frame is the next state. Record the frames and you have a video of the computation. Video is Turing complete.

[On the Computational Universality of the Moving Image](paper/on-the-computational-universality-of-the-moving-image.pdf) examines the mathematical and philosophical consequences of the construction. [DOI: 10.5281/zenodo.24998335](https://doi.org/10.5281/zenodo.24998335)

See [Notes on FFVM](notes/notes-on-ffvm.pdf) for the architecture and implementation.

```
$ ffvm run -o trace.mkv programs/bb2.fm
result: 4
$ ffvm view trace.mkv trace.mp4
$ ffvm verify trace.mkv
426 frames, 425 transitions checked, 0 mismatches, last frame halted
```

The lossless `trace.mkv` is the computation itself: frame N+1 is a function of frame N and nothing else. `ffvm verify` re-checks every transition of any such video against an independent native implementation of the machine.

##  QUICK START

```
make
make test
ffvm run programs/count.fm
ffvm run -t - programs/fib.fm
ffvm run -i programs/hi.b -t - programs/bf.fm
```

You need a C compiler and `ffmpeg` (5.1 or newer, tested with 6.1.1) with the `geq` filter. `libx264` is only needed for `ffvm view`.

## HOW A STEP WORKS

The filter is one `geq=lum='...'` expression of about 2 KB. For every pixel it fetches the instruction at the instruction pointer, decides what that instruction does to the registers, the stack and the data memory, and returns the new value of the pixel if this pixel is one of the few that change, otherwise the old value. `ffvm graph` prints the expression split into named, annotated fragments.

`ffvm run` keeps one `ffmpeg` process alive, writes the current frame to its input, reads the next frame from its output and writes that back, once per instruction. The only thing the driver adds to the filter is the loop and the halt check. The filter has no state of its own, all of it lives in the pixels.

The native implementation (`ffvm model`, about 80 lines of C) executes the same transition on the same frame layout without ffmpeg. It is an oracle, not the proof: the tests run programs through the graph and compare every frame against it.

## FRAME LAYOUT

All values are 16-bit. Columns 0 to 254 are used, column 255 is padding because `geq` clamps coordinate reads to 254.

| rows | content |
|------|---------|
| 0 | registers 0 to 31 for programs, 32 instruction pointer, 33 stack pointer, 35 flags, 40 the output cell |
| 1 | the stack, grows to the right, the stack pointer is the index of the next free cell |
| 2 to 63 | data memory, 255 cells per row, address `a` is row `2 + a/255`, column `a mod 255`, writable up to address 15809 |
| 128 to 191 | program memory, 255 words per row, 16320 words |

Flags: bit 0 halted, bit 1 division by zero.

Tapes live in data memory. Input byte `k` is at address `k`, the input length is at 15809. Output byte `k` is at 7650 + `k`, the output length is at 15808. `ffvm run -i file` fills the input tape, `-t file` writes the output tape on halt (`-t -` is stdout). Inputs must be shorter than 7650 bytes.

## INSTRUCTIONS

Operands are one word that follows the opcode. Binary operators take the second stack item as the left operand and the top as the right one, so `push:7, push:3, sub` leaves 4.

| mnemonic | compact | op | effect |
|----------|---------|----|--------|
| halt | `h` | 0 | stop |
| push:n | `p`n | 1 | push n |
| pop | `o` | 2 | drop the top |
| dup | `u` | 3 | duplicate the top |
| swap | `s` | 4 | swap the top two |
| add sub mul div | `+ - * /` | 5 to 8 | 16-bit arithmetic, division by zero gives 0 and sets flag 2 |
| jmp:L | `j`L | 16 | jump |
| jz:L jnz:L | `z`L `n`L | 17 18 | pop, jump if zero or if not zero |
| emit | `e` | 19 | copy the top to the output cell, pop |
| eq lt gt | `= < >` | 20 to 22 | compare, push 1 or 0 |
| load:a | `l`a | 32 | push data[a] |
| store:a | `t`a | 33 | pop into data[a] |
| loadx | `x` | 34 | replace the top, an address, with data[address] |
| storex | `y` | 35 | pop an address, pop a value, data[address] = value |
| loadr:r | `r`r | 48 | push register r |
| storer:r | `w`r | 49 | pop into register r |
| probe | none | 56 | like emit but keeps the value, mnemonic only |

`probe` has no compact spelling because the compact assembler `assembler.ff` is frozen, see below.

## TWO SPELLINGS, ONE LANGUAGE

The mnemonic spelling (`.fm`) is for people. Tokens are separated by commas or newlines, `;` starts a comment, `name:` defines a label, `jmp:name` jumps to it.

```
push:5
loop:
push:1, sub
dup, jnz:loop
emit
halt
```

The compact spelling (`.ff`) is one character per opcode, decimal operands inline, labels are `:A` to `:Z`, whitespace is free. It is what the machine's own assembler reads.

```
p5
:Ap1-unA
eh
```

`ffvm asm -c prog.fm` translates the first into the second, `ffvm asm -l prog` prints a listing, `ffvm asm prog out` writes the bytes (big-endian 16-bit words). Anything not ending in `.fm` is read as compact, `-m` forces mnemonic and `-e 'source'` takes the source inline.

## COMMANDS

```
ffvm run    [-m] [-e src] [-i tape] [-t tape] [-o trace.mkv] [-r fps] [-j n] [-k n] [-s n] [-c state] [prog]
ffvm model  [-m] [-e src] [-i tape] [-t tape] [-o trace.mkv] [-r fps] [-s n] [prog]
ffvm asm    [-m] [-e src] [-l | -c] [prog [out]]
ffvm view   trace.mkv out.mp4 [fps]
ffvm verify trace.mkv
ffvm graph
```

`run` is the real thing, `model` is the native oracle with the same options. Without `-t` they print `result: N` with the value of the output cell. `-s n` stops after n steps, `-c state` writes a checkpoint every 1000 steps and resumes from it when started again, which is how a long run survives a closed lid. `-j n` limits ffmpeg's filter threads and so the heat. `-k n` runs n steps per ffmpeg process instead of keeping one alive, it exists for ffmpeg builds that buffer frames and would stall the feedback loop.

## Video

`-o trace.mkv` records every state frame losslessly (FFV1, gray16), including the initial one. `ffvm view` renders it as a 1280x340 video, three panels top to bottom: registers and stack, program memory, data memory. Colors follow the regions, brightness follows the value on a log scale, the instruction pointer is a red cell in program memory and the stack top is a green one. `ffvm verify` decodes the video again and checks that every frame is the successor of the one before it.

## PROGRAMS

The `programs` folder has each program as an annotated `.fm` and the generated compact `.ff`, `make programs` regenerates them. `make test` checks that the mnemonic, the compact and the self-hosted assembler agree on all of them.

| program | what it shows | steps |
|---------|---------------|------:|
| count | a loop and a branch | 23 |
| sum | registers | 87 |
| hello | writing the output tape | 84 |
| gcd | Euclid's algorithm, division and modulo | 121 |
| bb2 | a Turing machine: the 2-state busy beaver, answer 4 | 425 |
| fib | decimal output, the first 12 Fibonacci numbers | 833 |
| collatz | an unbounded-looking loop, 27 takes 111 steps | 2566 |
| primes | primes below 100 by trial division | 7050 |
| rule110 | the Rule 110 cellular automaton, Turing complete, drawn as text | 22307 |
| rev, echo | the input tape | about 250 |
| bf | a Brainfuck interpreter, 393 characters of compact code | 19297 for `hi.b`, 45128 for `hello.b` |

Brainfuck is Turing complete and `bf` runs it, so FFVM is a universal machine in the usual sense of the word: with unbounded memory it computes everything computable. The memory here is bounded, 15810 cells of 16 bits, as it is for every real computer.

```
ffvm run -i programs/hello.b -t - programs/bf.fm
Hello World!
```

That is a Brainfuck program interpreted by a program written for a stack machine whose CPU is a video filter.

## SELF-HOSTING

`assembler.ff` is an assembler for the compact language written in the compact language, 828 characters, 551 words. Run on its own source it produces its own bytes, 1102 of them, identical to the reference assembler in `ffvm.c`. This was checked natively with `ffvm model` and through the real graph with `ffvm run`: 69671 steps, 5 minutes 33 seconds on a two-core machine, byte-identical output.

`make selfhost` repeats the graph run with checkpoints and prints a verdict. `make test` skips it to stay fast and reports the line as `SKIPPED`, `make full` runs it together with every other program through the graph.

`assembler.ff` is frozen. Any change to it invalidates the self-hosting result, which is why `probe` has no compact spelling.

## WHAT RUNS WHERE

Inside the filtergraph, every step: fetching the instruction at the instruction pointer, decoding it, and computing the new instruction pointer, stack pointer, stack cells, data cells, output cell and flags. The expression in `ffvm graph` is the entire CPU. It is a pure function from one frame to the next and keeps no state outside the pixels. Nothing in `run` calls the native model.

In C, around the filter:

* It assembles the source text into words and writes them into the ROM pixels, and loads the input tape into data pixels.
* It runs the loop: the output frame becomes the next input frame.
* It reads the halt flag pixel to know when to stop.
* It reads the output tape and the output cell afterwards, and handles step limits, checkpoints and recording.

It never decides what an instruction does. The assembler is not part of the machine's work either, since `assembler.ff` can do that job inside the graph, and the self-hosting test proves it.

One caveat is that the feedback loop itself is the driver. The filter is a pure function from frame to frame, and something outside has to feed each output back in. The clock is outside, the CPU is a filtergraph, which is how a hardware clock relates to a chip.

This can be checked without `ffvm`. Put the assembled program words into the ROM rows of an otherwise empty frame, apply `ffmpeg -vf geq=lum='<expression from ffvm graph>'` to it, feed the output back in, stop when the flag pixel at row 0, column 35 has bit 0 set. `sum.fm` halts after 87 steps with 55 in the output cell at row 0, column 40, the same as `ffvm run`.

The native model (`ffvm model`, `ffvm verify`) is an independent second implementation of the same transition, used only to check the graph.

## SPEED

One ffmpeg process is started per run and its `geq` expression is parsed once. On a two-core cloud VM a step takes about 5 ms, 200 steps per second, so the self-hosting run takes about five and a half minutes. The first design started `ffmpeg` per step and spent most of its time parsing the expression, roughly 0.1 to 0.2 s per step. Output has to be encoded with `-threads 1`, otherwise the frame-threaded encoder holds one frame back and the feedback loop stalls.

## FILES

```
ffvm.c         the whole program: assembler, filtergraph, driver, native model, viewer
assembler.ff   the self-hosted assembler, frozen
programs/      examples, .fm sources and generated .ff
demo/          recorded traces and rendered videos of bb2 and hello
proofs/fib.sh  the original proof that ffmpeg can compute at all: Fibonacci in one aevalsrc
verify.sh      the tests, selfhost.sh the long proof, Makefile
notes/         architecture and implementation documented in Typst
 ```

FFVM was built as eight small proofs, one stage each: Fibonacci in `aevalsrc`, pixels as memory, an assembler, control flow, a heap, a debug view, 16-bit frames with tapes, a compact language, self-hosting. They were stages of one machine and are now that machine.

## NOT DONE

Calls and returns (use a register as a return address), bitwise operators, signed numbers, input in Brainfuck (`,`), audio output, a stack deeper than 255.

## LICENSE

The source code, assembler, programs, tests, and demonstration files are distributed under the GPL-3.0-only license by Ivan Gaydardzhiev in the year of 2026. The license text is in `COPYING`.
