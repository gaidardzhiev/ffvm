# Programs

Every program is a `.fm` (mnemonic, with comments) and a generated `.ff` (compact). They assemble to identical bytes, `make test` checks that and also checks that the machine's own assembler, `assembler.ff`, produces the same bytes from the `.ff`. Regenerate the compact files with `make programs`.

Run from the top directory:

```
ffvm run programs/bb2.fm                              result: 4
ffvm run -t - programs/fib.fm                         0 1 1 2 3 5 8 13 21 34 55 89
ffvm run -i programs/rev.txt -t - programs/rev.fm     reversed text
ffvm run -i programs/hello.b -t - programs/bf.fm      Hello World!
ffvm model ...                                        same thing natively, instantly
```

Programs that print numbers all carry the same 39-instruction decimal printer, there are no calls in the instruction set, so the printer is pasted where it is needed and its labels are prefixed.

## Watching one

```
ffvm run -o bb2.mkv programs/bb2.fm
ffvm view bb2.mkv bb2.mp4
ffvm verify bb2.mkv
```

Short programs make better videos. At 30 frames per second `count` lasts a second, `bb2` 14 seconds, `fib` 28. `rule110` is 22307 frames, 12 minutes, record it and watch the pattern appear on the output tape in the lower panel. `-r` sets the frame rate of the recording and `ffvm view trace.mkv out.mp4 60` sets that of the video.

## The list

**count** counts down from 5 and emits 0. The smallest loop.

**sum** adds 1 to 10 in a register and emits 55.

**hello** stores a string on the output tape one character at a time.

**gcd** Euclid's algorithm on 1071 and 462, prints 21. Modulo is `a - (a/b)*b`, there is no modulo instruction.

**bb2** a Turing machine, the 2-state 2-symbol busy beaver, simulated on the data memory. It halts after 6 machine moves with four 1s on the tape, the program counts them and emits 4. The tape is memory, the state is a register, the transition table is the branch structure.

**fib** the first 12 Fibonacci numbers in decimal.

**collatz** how many steps 27 needs to reach 1, which is 111. Nobody can prove that such a loop always halts, and that is the point of having an unbounded loop.

**primes** every prime below 100 by trial division.

**rule110** the Rule 110 cellular automaton, 24 cells and 12 generations, drawn as `.` and `#`. Rule 110 is Turing complete (Cook, 2004), the rule table sits in data memory at 300 to 307 and is looked up with `loadx`.

**rev**, **echo** read the input tape and write it back reversed or as it is.

**bf** a Brainfuck interpreter. The Brainfuck source is the input tape, its cells live in data memory from 12000, its output goes to the output tape. Loops are matched by scanning with a depth counter, cells wrap at 256, `,` is not implemented. `hi.b` prints `Hi`, `hello.b` is the well known Hello World. Since Brainfuck is Turing complete this is the universality argument in one file: it is 393 compact characters and `hello.b` takes 45128 machine steps.
