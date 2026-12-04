#set document(title: "Notes on the FFmpeg Virtual Machine (FFVM)", author: "Ivan Gaydardzhiev")
#set page(paper: "us-letter", margin: (x: 1.35in, y: 1.2in), numbering: "1")
#set text(font: "New Computer Modern", size: 10.5pt, lang: "en")
#set par(justify: true, leading: 0.62em, first-line-indent: 0pt, spacing: 0.9em)
#set heading(numbering: "1.")
#show heading.where(level: 1): it => {
  v(1.1em, weak: true)
  text(size: 11.5pt, weight: "bold", it)
  v(0.5em, weak: true)
}
#show raw: set text(font: "DejaVu Sans Mono", size: 8.4pt)
#show raw.where(block: true): it => block(
  inset: (left: 1.2em, y: 0.3em),
  width: 100%,
  it,
)

#align(center)[
  #v(0.3em)
  #text(size: 16pt, weight: "bold")[Notes on the FFmpeg Virtual Machine (FFVM)]
  #v(0.6em)
  #emph[by] \
  Ivan Gaydardzhiev \
]

#v(1.2em)

#align(center)[#text(weight: "bold", size: 10pt)[ABSTRACT]]
#pad(x: 2.2em)[
  #text(size: 9.8pt)[
    FFVM is a stack machine implemented as an FFmpeg video filter. The state of the machine occupies one 256 by 256 frame of 16-bit grayscale pixels. A single `geq` expression fetches and decodes an instruction and produces the next frame. The output of the filter is returned to its input until the machine halts. Programs can be assembled from either of two source forms; an assembler written in the compact form assembles its own source into the same 1102 bytes as the C assembler. A native implementation of the transition is used to check recorded computations. The machine runs a Turing machine, a Rule 110 cellular automaton, and a Brainfuck interpreter. These notes describe the frame representation, instruction set, filter construction, assembly, execution, and recording of computations.
  ]
]

#v(0.8em)

= Introduction

A frame of video is an array of numbers. A video filter reads the array and produces another array. If the numbers represent the registers and memory of a computer, the filter can be made to perform one instruction of that computer. Returning its output to its input gives a succession of machine states. This is the arrangement used in FFVM.

The frame contains the program as well as the data on which it operates. The instruction pointer, the stack pointer, and the condition for stopping are pixels in the frame. The expression that transforms the frame is the same for every program. Neither the program nor the current instruction is an argument to the expression; the expression obtains them from the image.

The machine uses unsigned 16-bit words and a stack instruction set. There are direct and indirect data accesses, registers, integer arithmetic, comparisons, and branches. A program communicates with its environment through two areas of data memory and through a single output word. A C program assembles the source, puts the words into the initial frame, and connects the filter to itself by means of pipes.

```sh
./ffvm run programs/sum.fm
result: 55
```

The program adds the integers from 1 to 10. The computation consists of 87 applications of the filter. If the initial frame and the 87 resulting frames are written to a file, the file contains the entire computation, including the program and the intermediate contents of memory.

= Structure

The implementation is one C program, `ffvm.c`, and an assembler, `assembler.ff`, written in the language of the machine. The C program contains the two source parsers, the word emitter, the construction of the filter expression, the frame input and output routines, the process driver, the native machine, the trace recorder and verifier, and the video viewer.

```
ffvm.c        assembler, machine, driver, and video tools
assembler.ff  assembler written for FFVM
programs/     mnemonic and compact sources
proofs/       the original audio computation
demo/         machine traces and rendered videos
verify.sh     instruction and program tests
selfhost.sh   assembly of the assembler by itself
Makefile      build and test commands
```

`make` builds `ffvm` as a statically linked C executable. The Makefile selects GCC, musl-gcc, TCC, or Clang in that order, and falls back to `cc`. FFmpeg is a separate executable. The driver starts it with `fork` and `execvp` and communicates with it through file descriptors. The machine uses the `geq` filter; the recorder uses FFV1, and the viewer uses libx264.

The six commands in the executable are `asm`, `graph`, `run`, `model`, `verify`, and `view`. Assembly constructs a program image. `graph` writes the expression for the CPU. `run` executes the expression in FFmpeg. `model` executes the same instruction set in C. The last two commands read recorded frames, either to check their transitions or to draw a picture of their contents.

= The frame

The type `fr` contains an array of 65536 `uint16_t` elements. The word at column $x$, row $y$ is `v[256*y+x]`. The external representation is a raw `gray16be` frame of 131072 bytes. `tob` and `fromb` convert between the word array and the big-endian byte stream.

The frame is divided by rows:

```
rows        contents
  0         registers and machine control
  1         operand stack
  2-63      data memory
 64-127     unused
128-191     program memory
192-255     unused
```

The last column is padding. FFmpeg's `geq` coordinate reads clamp at column 254, and the machine consequently uses 255 words per memory row. The same stride is used for program and data addresses. It is the constant `STR` in the C source.

== Registers and control words

The first 32 words of row zero are available to programs as registers. Four other words have assigned meanings:

```
column      contents
 0-31       program registers
 32         instruction pointer (IP)
 33         stack pointer (SP)
 35         flags
 40         output word
```

Bit zero of the flags indicates that the machine has halted. Bit one records division by zero. The initial values of both pointers and all registers are zero. The instruction pointer addresses a word in program memory. The stack pointer addresses the next free stack word. A stack containing three items has its top at column two and a stack pointer of three.

Program registers hold intermediate values whose lifetime extends beyond the evaluation of a stack expression. A loop counter, a data pointer, or the state of an interpreted machine can therefore be kept in a register while the operand stack is used for arithmetic. `loadr` copies a register to the stack; `storer` copies a stack item to a register. Both have a one-word operand giving the column in row zero.

== Addressing

For a data address $a$, the corresponding pixel is

$ x = a op("mod") 255, quad y = 2 + floor(a/255). $

For an instruction address the base row is 128 instead of 2. `dp` and `cp` implement these two mappings in C. The filter uses `mod` and `trunc` to obtain the same coordinates.

```
address     data pixel (x,y)    program pixel (x,y)
    0           (0,2)               (0,128)
  254         (254,2)             (254,128)
  255           (0,3)               (0,129)
```

There are 62 rows of data memory, or 15810 words, and 64 rows of program memory, or 16320 words. The program rows are read by the instruction-fetch expression and copied to the next frame. Stores select pixels only in the data rows. Program memory thus remains part of every subsequent machine state.

== The initial frame

`ldfr` clears the frame and places the assembled words in program memory, beginning at address zero. If an input file is supplied, its bytes are placed in successive data words and its length is written to the input length word. All other data words start at zero. Execution begins at the first program word.

= Instructions

An instruction occupies one word, followed by an operand word for instructions that take an immediate number, address, register, or branch target. The opcode table in `ffvm.c` records the mnemonic, compact character, opcode number, and operand kind. The table contains 23 instructions.

```
 op  mnemonic    compact   operation
  0  halt           h      halt
  1  push:n         p      push immediate word
  2  pop            o      discard top
  3  dup            u      duplicate top
  4  swap           s      exchange top two
  5  add            +      addition
  6  sub            -      subtraction
  7  mul            *      multiplication
  8  div            /      integer division
 16  jmp:a          j      branch
 17  jz:a           z      branch if zero
 18  jnz:a          n      branch if nonzero
 19  emit           e      pop to output word
 20  eq             =      equal
 21  lt             <      less than
 22  gt             >      greater than
 32  load:a         l      push data[a]
 33  store:a        t      pop to data[a]
 34  loadx          x      indirect load
 35  storex         y      indirect store
 48  loadr:r        r      push register r
 49  storer:r       w      pop to register r
 56  probe          -      copy top to output
```

The dash in the compact column for `probe` denotes the absence of a compact character. The compact assembler has the original 22 instructions; `probe` was added to the mnemonic language after that assembler was fixed.

== The stack

A binary operator takes the second stack word as its left operand and the top word as its right operand. It puts the result in the position of the left operand and decrements the stack pointer. For instance,

```
push:7, push:3, sub, emit, halt
```

leaves 4 in the output word. Addition, subtraction, and multiplication are taken modulo 65536. Division takes the integer quotient; a zero divisor produces zero and sets bit one of the flags. Comparisons are unsigned and produce either zero or one.

The stack pointer is increased by `push`, `dup`, `load`, and `loadr`. `pop`, the binary operators, conditional branches, `emit`, `store`, and `storer` decrease it by one. `storex` decreases it by two. `swap`, `loadx`, and `probe` leave its value unchanged. Popping changes the pointer; the old contents of the word remain in the image until the word is used again.

== Branches

Eight opcodes have an operand word. The ordinary successor of an instruction is therefore either one or two words beyond its address. The branches supply an alternative successor. `jmp` takes the operand as the new instruction pointer. `jz` and `jnz` remove the top of the stack and select the target or the address following the branch. `halt` leaves the instruction pointer where it is and sets the halt bit.

```
push:5
loop:
push:1, sub
dup, jnz:loop
emit
halt
```

The duplicate supplies the condition for the branch. One copy is consumed by `jnz` and the other becomes the operand for the next subtraction. When it reaches zero, `emit` moves it to the output word. This program halts after 23 instructions.

== Memory operations

The direct memory operations obtain their address from the word following the opcode. The indirect operations obtain it from the stack. `loadx` replaces an address on the top of the stack with the contents of that address. `storex` takes the address from the top and the value from the second word. The stack thus also supplies the addresses needed for arrays, tables, and interpreted tapes.

```
push:42, store:7
push:7, loadx
push:8, storex
load:8, emit, halt
```

This copies 42 from data address 7 to address 8 and emits the result. The same two instructions suffice to traverse an input tape or to implement the memory of another computer.

= The filter

The CPU is one `geq=lum` expression. Its value for the pixel $(x,y)$ is the new word at that position. The expression reads the preceding frame with `lum`; it refers to the current pixel by `X` and `Y`. It can read any word in the image, so the value written to a stack cell can depend on the instruction pointer, the instruction, and two other stack cells.

Let $F_i$ denote the frame before instruction $i$, and let $G$ denote the filter. Then

$ F_(i+1) = G(F_i). $

Every pixel of $F_(i+1)$ is obtained from $F_i$. An instruction that changes several words changes them in the same transition. A store does not affect a load made while constructing that same frame. The filter is the combinational part of the machine; the feedback of one frame into the next supplies its state.

== Instruction fetch

The expression is constructed by `gen`. The prologue for rows zero and one puts the information needed for the instruction into the expression evaluator's temporary registers. They are accessed by FFmpeg's `st` and `ld` functions.

```
st(1,lum(32,0))
st(2,lum(mod(ld(1),255),128+trunc(ld(1)/255)))
st(3,lum(mod(ld(1)+1,255),128+trunc((ld(1)+1)/255)))
st(4,lum(33,0))
st(5,lum(35,0))
st(6,lum(ld(4)-1,1))
st(7,lum(ld(4)-2,1))
```

The seven quantities are the old instruction pointer, opcode, operand, stack pointer, flags, top of stack, and second stack item. A further temporary, number eight, receives the instruction width. A sum of the `st` expressions multiplied by zero arranges for their evaluation without contributing a value to the pixel being calculated. These temporary registers belong to the evaluation of the expression; the registers of FFVM remain in the frame.

`any` constructs a predicate for membership in a set of opcodes. `wide`, `inc`, and `dec` contain the opcodes having two words, increasing the stack pointer, and decreasing it by one. `chn` takes an array of condition and value pairs and writes a nested series of `if` expressions, ending in the supplied default value. These two routines construct the decoder.

== Row zero

The row-zero expression has cases for a register store and for the four machine control words. At column 32 it computes the new instruction pointer. At column 33 it computes the new stack pointer. At column 35 it sets the halt or division flag when required. At column 40 it copies the top stack word on `emit` or `probe`. A register store selects its destination with `eq(X,ld(3))`. Pixels that are not selected receive their old values from `lum(X,Y)`.

The instruction pointer expression contains the branches and the halt case, followed by the ordinary increment. The stack pointer expression uses the two opcode sets and the separate case for `storex`. The flags are formed with `bitor`. The control words, like the result words, are computed from the old frame.

== Row one

The stack expression selects its destination from the old stack pointer. A push writes at `X == SP`. A binary operation writes at `X == SP-2`. The indirect load writes at `X == SP-1`. The swap operation supplies two cases, one for each of the top two words.

The arithmetic cases in the generated expression are

```
mod(ld(7)+ld(6),65536)
mod(ld(7)-ld(6)+65536,65536)
mod(ld(7)*ld(6),65536)
if(eq(ld(6),0),0,trunc(ld(7)/ld(6)))
```

The expression evaluator uses floating-point numbers; the integral values used here and their products fit exactly within its double-precision representation. Truncation gives the unsigned integer quotient. The modular operations return a number that fits in one pixel.

== The data rows

Most instructions do not write data memory. For each data pixel the filter first obtains the instruction pointer and opcode. It fetches the operand and stack words for this region only when the opcode is `store` or `storex`.

A data pixel has address `(Y-2)*255+X`. A direct store compares this address with the operand; an indirect store compares it with the top of the stack. If the addresses agree, the expression returns the value to be stored. Otherwise it returns the old pixel. The test `lt(X,255)` selects the addressable columns.

The outermost expression selects the region of the image:

```
if(gt(Y,63),lum(X,Y),if(gt(Y,1),DATA,CONTROL))
```

Here `DATA` and `CONTROL` stand for the generated expressions for data memory and for rows zero and one. Rows with indices greater than 63 pass through the filter without instruction-dependent changes, including the program. The division into regions reduces the work done on pixels that do not participate in an instruction.

`ffvm graph` prints the twelve named fragments and the complete expression. For the source accompanying these notes the final expression is 2175 bytes, before the commas are escaped for the FFmpeg command line. The same expression executes a countdown, the assembler, or an interpreter.

= Assembly

There are two textual forms of the instruction set. The mnemonic form, normally stored in a file ending in `.fm`, uses names for instructions, decimal numbers for operands, and named labels. Commas and newlines separate instructions. A semicolon introduces a comment. A name followed by a colon defines a label; a branch refers to the name after the colon in its operand.

```
push:5
loop:
push:1, sub
dup, jnz:loop
emit, halt
```

The compact form, normally stored in a file ending in `.ff`, uses one character for each opcode. Decimal operands follow their instruction; a branch is followed by a capital letter. A colon and a capital letter define the corresponding label. Whitespace separates groups of characters but does not occupy a program word.

```
p5
:Ap1-unA
eh
```

The two sources give the same words:

```
address     word
  0           1
  1           5
  2           1
  3           1
  4           6
  5           3
  6          18
  7           2
  8          19
  9           0
```

The branch at address six returns to word two. The value in a branch operand is a word address, not an instruction number or a byte offset.

== The C assembler

`pmn` reads mnemonic source and `pcom` reads compact source. Both construct an array of `itm` records. A record contains an index into the instruction table, a label index, and a number. A label definition has a negative instruction index. Mnemonic labels are interned in `lbn`; the compact parser uses the first 26 entries for the letters A through Z.

`lnk` makes two passes over the records. The first determines the word address of every label by adding the width of each instruction. The second emits the opcode and its operand, substituting the address of a label for a symbolic branch. The resulting array is used by `ldfr` when starting a computation. The assembler command writes the same array as big-endian words, two bytes per word.

```sh
./ffvm asm programs/count.fm count.bin
./ffvm asm -l programs/count.fm
./ffvm asm -c programs/count.fm
```

`lst` walks the emitted words and prints the address and mnemonic. `ccom` walks the intermediate records and emits compact text, assigning capital letters to the mnemonic labels. The command `make programs` regenerates the compact sources from the mnemonic files. `-m` selects mnemonic input explicitly, and `-e` supplies source text on the command line.

= The assembler in the machine

`assembler.ff` reads compact source from the input tape and writes assembled words, in big-endian byte order, to the output tape. It contains 828 characters, including whitespace, and assembles to 551 words. Its instruction set is the same compact instruction set that it reads.

The first part of the program initializes a table in data memory at address 4000, indexed by the character being read. Each entry encodes an opcode and a class:

$ "entry" = 8 times "opcode" + "class". $

Division by eight recovers the opcode. Subtracting eight times that quotient recovers the class. The classes distinguish whitespace, label definitions, ordinary instructions, instructions with decimal operands, and branches with letter operands. The table converts characters into instructions without a separate chain of tests for each character.

```
register    use in assembler.ff
r0          input position
r1          output position or size in words
r2          current character
r3          operand under construction
r4          input length
r5          encoded table entry
r6          opcode
r7          character class
```

== Pass one

The first pass counts the words a program will occupy. It advances the input pointer past each character, looks up the character in the table, and dispatches according to its class. An ordinary instruction adds one to the word count. An instruction with an operand adds two. Decimal digits and branch label letters are consumed as part of the operand.

When a label definition is read, the current word count is stored at `4400 + letter - 65`. The value 65 is the ASCII code for A. The 26 label cells are consequently an array of word addresses. At the end of the source all labels, including forward references, have their addresses.

== Pass two

The assembler resets the input pointer and uses register one as a byte offset in the output tape. Each opcode is written as two bytes, zero followed by the opcode. A decimal operand is accumulated by multiplying the number by ten and adding the next digit. A branch operand is obtained from the label array.

For a word $v$, the high byte is `v / 256`; the low byte is `v - (v / 256) * 256`, with integer division. These values are written to successive output cells. The assembler finishes by putting its byte count at data address 15808 and halting.

```sh
./ffvm asm assembler.ff reference.bin
./ffvm run -i assembler.ff -t machine.bin assembler.ff
cmp reference.bin machine.bin
```

The first command assembles the compact source in C. The second loads the resulting program into the frame and the same source into the input tape. The filter executes the assembler, which constructs the binary on its output tape. The two files are identical: 1102 bytes. The machine completes the assembly in 69671 instructions. The same comparison is part of the native tests, and `make selfhost` performs it through FFmpeg with checkpointing.

This is self-assembly rather than self-compilation of the C driver. The assembler is a program of FFVM, and the computation that reproduces its binary takes place in the video filter.

= Input and output

The input and output tapes occupy ordinary data words. Each byte of a file occupies one 16-bit cell. The two tape lengths are stored near the end of data memory:

```
address     contents
    0       first input byte
 7650       first output byte
15808       output length
15809       input length
```

`-i` reads the input file before the first instruction. The input length is less than 7650 bytes. A program can read the length with `load:15809` and obtain byte $k$ with `loadx` at address $k$. It writes output byte $k$ to address `7650+k` and sets the output length before halting. The driver writes the low eight bits of each output word to the file named by `-t`. A file name of `-` denotes standard output.

```
push:72, push:7650, storex
push:105, push:7651, storex
push:10, push:7652, storex
push:3, store:15808
halt
```

The output is the two characters `Hi` followed by a newline. With no `-t` argument, the driver instead prints the value in column 40 of row zero. `emit` updates this word and removes the value from the stack. `probe` updates it and keeps the value available for subsequent instructions. The output word is a scalar result, whereas the output tape is a sequence of bytes.

The tapes also give the machine a way to receive and produce programs. For the assembler the input tape is source text and the output tape is machine code. For the Brainfuck interpreter the input tape is the interpreted program and the output tape is its character output.

= Execution

`go` is the driver for the two implementations of the machine. It reads a source file, assembles it, and constructs the initial frame. It can also read a frame from a checkpoint. It then starts the execution engine and, if requested, a second FFmpeg process to record the states. The initial state is sent to the recorder before execution begins.

== The feedback loop

`sopen` starts FFmpeg with raw video input, a video size of 256 by 256, and the generated `geq` expression as its video filter. Both the input and output streams have the `gray16be` pixel format. The process is kept open throughout the computation. `sstep` writes the current frame to the input pipe, reads one frame from the output pipe, and converts it to the internal representation. The output frame becomes the input of the next step.

```
              131072 bytes
     frame ------------------> geq
       ^                        |
       |       next frame       |
       +------------------------+
```

The frame going around the loop is the machine. The loop itself supplies the clock. It does not interpret the instruction pointer or dispatch on the opcode. `halted` reads bit zero of the flags to determine when to stop. `sclose` closes the descriptors and waits for the FFmpeg process.

The process is started with `-threads 1` for the output encoder. A frame-threaded encoder can hold a frame while waiting for the following one; in the feedback arrangement the following frame depends on receipt of the current output. One output encoding thread gives the driver a frame for each frame it writes. `-j n` selects the number of filter threads. The filter threads operate on different parts of the same input frame.

== Several steps in one graph

There is a second arrangement of the filter for FFmpeg configurations that buffer frames. `-k n` puts up to 32 copies of the expression into a filtergraph. `bfc` constructs the chain. Between successive `geq` filters a `split` sends one copy of the state to the output path and another to the following filter. A `concat` collects the successive states in their execution order.

```
          G          G          G
F0 -----> F1 ------> F2 ------> F3
           |          |          |
           +----------+----------+
                    output
```

`bat` writes the current state to a temporary raw-video file and runs the graph against that file. `adv` reads the resulting states and selects the last one, or the first state with the halt bit set. Intermediate frames are available to the recorder just as they are in the single-step feedback loop. The next batch begins with the selected state. Both arrangements use the same expression for the individual instruction.

== Checkpoints

A frame can be stored in a portable graymap file. `wpgm` writes a binary PGM header, a comment containing the number of executed steps, the dimensions, a maximum value of 65535, and the raw big-endian words. The file is itself an image of the machine. `rpgm` reads the image and the step count back into the driver.

```
P5
# ffvm steps 1000
256 256
65535
```

With `-c state`, the driver saves the frame at intervals of 1000 steps, at batch boundaries, and when a step limit is reached before halt. The file is written to a temporary name and renamed to the checkpoint name. On the next invocation it supplies the starting state instead of the program and input files. On halt the checkpoint is removed.

```sh
./ffvm run -c state -s 10000 -i assembler.ff -t a.bin assembler.ff
./ffvm run -c state -i assembler.ff -t a.bin assembler.ff
```

The first command executes 10000 instructions and saves the machine. The second resumes the assembly from that state. The original source, the assembler program, its label table, and the bytes already assembled are all present in the image. No separate register or memory dump is required. The step count belongs to the driver; it is not part of instruction execution.

= The native machine

`mstep` is the C implementation of a single instruction. It obtains the instruction and operand with `lm`, which applies the coordinate convention of the filter. It reads the stack operands and computes the next instruction pointer, stack pointer, flags, and output word. It also computes the destinations and values of any stack and data writes before applying them to the frame.

For example, the subtraction case sets the stack destination to `sp-2` and obtains its new value from `(sc-tp+65536) & 0xffff`. The filter writes the same word with `mod(ld(7)-ld(6)+65536,65536)`. The two expressions use the same operands and produce the same 16-bit result. The subsequent stack-pointer update makes the word the new top of the stack.

The native machine operates on the same `fr` type used by the video driver. It can therefore start from a program image, receive an input tape, and produce a sequence of state frames in the same format as the filter. The command

```sh
./ffvm model -i programs/hello.b -t - programs/bf.fm
```

runs the Brainfuck interpreter by the native transition. The `run` command obtains its transitions from FFmpeg; the `model` command obtains them from `mstep`. `verify` uses `mstep` to determine the successor of a frame read from a recording.

= Programs

The `programs` directory contains twelve programs. Each has a mnemonic source and a compact source generated from it. The programs use the same stack, registers, data memory, and output conventions. Some return a word with `emit`; the others construct a sequence of characters on the output tape.

== Arithmetic and text

`count` is the countdown loop described earlier. `sum` maintains an accumulator in register zero and a decreasing counter on the stack. `hello` places the 27 bytes of its message, including the final newline, at successive output addresses and sets the output length. `echo` copies input bytes in increasing address order. `rev` starts with the input length and decrements its input pointer before each load, so the first byte written is the last byte of the input.

Several programs include the same decimal output sequence. They compute a remainder with

$ n op("mod") 10 = n - floor(n/10) times 10. $

The digit is added to the ASCII value 48 and left on the stack. Repeated division by ten obtains the digits from right to left. The stack reverses their order when they are written to the output tape. A sentinel of 255 marks the bottom of the digit sequence; a space is appended after the digits. Since the instruction set has no call instruction, the sequence is included at each place where the program needs it.

`fib` keeps two Fibonacci numbers in registers zero and one and replaces the pair $(a,b)$ with $(b,a+b)$ after each printed number. `gcd` applies Euclid's algorithm to 1071 and 462, using subtraction, division, and multiplication to obtain the remainder. `collatz` counts the applications of the even and odd cases of the Collatz iteration starting at 27. It reaches one after 111 iterations. `primes` tries divisors starting at two for each candidate below 100 and terminates the search when the square of the divisor exceeds the candidate.

```
./ffvm run -t - programs/fib.fm
0 1 1 2 3 5 8 13 21 34 55 89

./ffvm run -t - programs/gcd.fm
21

./ffvm run -t - programs/collatz.fm
111
```

== A Turing machine

`bb2.fm` implements the two-state, two-symbol busy beaver. Its tape is a portion of data memory centered at address 200. Register zero contains the position of the head, register one contains the current state, and register two contains the symbol read from the tape. The states are represented by zero for A, one for B, and two for halt.

```
state  symbol    write  move   next
  A      0         1    right   B
  A      1         1    left    B
  B      0         1    left    A
  B      1         1    right   halt
```

The branch structure of the FFVM program is this transition table. `loadx` reads the symbol under the head and `storex` writes the new symbol. Adding or subtracting one from register zero moves the head. The next state is written to register one.

The Turing machine starts on a zero-filled tape and halts after six of its own transitions. FFVM then walks the tape from address 190 through 209 and sums the symbols. It emits four and halts. The entire program takes 425 FFVM instructions, including initialization, dispatch, and counting the tape. The recording therefore has 426 frames.

== Rule 110

`rule110.fm` implements a one-dimensional cellular automaton. There are 24 cells at addresses 100 through 123 and another 24 cells at addresses 200 through 223. The rule table starts at address 300. For three adjacent bits $l$, $c$, and $r$, the table index is $4l+2c+r$.

```
neighborhood   111 110 101 100 011 010 001 000
new cell         0   1   1   0   1   1   1   0
```

The program initializes the rightmost cell to one. Each generation is drawn to the output tape by converting a zero to `.` and a one to `#`. The calculation then reads three cells from the current array, forms the table index, and uses `loadx` to obtain the new cell. The new array is written separately. After all 24 cells have been computed it is copied back to the current array. The words adjacent to the current array serve as zero boundary cells.

```
.......................#
......................##
.....................###
....................##.#
...................#####
..................##...#
.................###..##
................##.#.###
...............#######.#
..............##.....###
.............###....##.#
............##.#...#####
```

The program draws twelve generations and halts after 22307 FFVM instructions. The two arrays give the cellular automaton simultaneous updates, in the same way that the input and output frames give the FFVM instruction simultaneous updates. Rule 110 is a universal cellular automaton; here its evolution is expressed as a program for the video machine.

== An interpreter

`bf.fm` is an interpreter for Brainfuck. The compact source is 393 characters. The interpreted program is read from the input tape. Its data cells start at address 12000; its program counter and data pointer are kept in registers zero and one. Register two is the output position, register three the character being interpreted, and register four the nesting depth used in matching brackets.

The interpreter fetches a character with `loadx` and compares it with the ASCII codes for `+`, `-`, `>`, `<`, `.`, `[` and `]`. Addition and subtraction on a Brainfuck cell wrap at 256. Moving the data pointer is an addition or subtraction in a register. The output instruction copies the cell to the output tape. Other input characters, including the Brainfuck comma, are passed over.

When `[` is encountered with a zero data cell, the interpreter scans forward to the matching `]`. Each opening bracket increases the depth counter and each closing bracket decreases it. When `]` is encountered with a nonzero cell the scan proceeds in the other direction, with the roles of the brackets reversed. The same mechanism handles nested loops. The interpreter stops when its program counter reaches the input length.

```sh
./ffvm run -i programs/hi.b -t - programs/bf.fm
Hi
./ffvm run -i programs/hello.b -t - programs/bf.fm
Hello World!
```

The two programs take 19297 and 45128 FFVM instructions respectively. There are three levels of execution in the second command: the video expression executes the instructions of FFVM; the FFVM program interprets Brainfuck; and the Brainfuck program constructs the characters of its message.

The busy beaver, Rule 110, and the Brainfuck interpreter are three ways of expressing computation on the same machine. The last two give the connection to universal models of computation. With unbounded memory and the corresponding address space the instruction model can implement a universal machine. The present image is a finite realization with a fixed memory size, just as a physical realization has a finite memory. Brainfuck's output and control language, including loops over its tape, is sufficient for the universality construction without an external input instruction.

= Video

A computation can be recorded by sending each state to a second FFmpeg process. `rec` constructs this process; `wfr` serializes and writes a frame. The recording is Matroska with FFV1 lossless video, stored as `gray16le`. The byte-order conversion made by FFmpeg preserves the values of the words. The recording contains the initial frame and every subsequent frame through halt.

```sh
./ffvm run -o bb2.mkv programs/bb2.fm
./ffvm verify bb2.mkv
426 frames, 425 transitions checked, 0 mismatches, last frame halted
```

Every frame contains the program, the memory, the registers, and the control words. A frame from the middle of a recording describes the computation at that instruction boundary. The next frame is determined by the instruction in the current one. The frame rate is chosen when recording; it determines the playback speed rather than the rate at which the machine executes its instructions.

== Reading a computation

`ver` starts FFmpeg to decode a recording as a stream of big-endian 16-bit grayscale frames. It retains two adjacent frames. For each pair it copies the first, applies `mstep` to the copy, and compares the resulting words with the second. The routine `same` compares the 255 addressable columns of rows zero through 191, including the control words, stack, data, and program memory. Padding and the unused bottom rows are outside this comparison.

The command reports the number of frames, the number of transitions, the number of mismatches, and the halt state of the last frame. A recording of $n$ states supplies $n-1$ adjacent transitions. The test scripts look for zero mismatches and a halted last frame. The verifier's unit of comparison is a machine transition, rather than a character of program output.

== Drawing the machine

`view` is a second use of FFmpeg's `geq` filter. It reads the state frame and produces a colored image of its contents. The pixel's value is mapped to a brightness using a logarithmic function. Different coefficients for each region distinguish registers, stack, program memory, and data. A red highlight marks the instruction pointer in program memory and a green highlight marks the word at the top of the stack.

The graph splits the colored image into three branches. One crops the first two rows, another the first four program rows, and another all 62 data rows. The three crops are stacked to make an image of 256 by 68 pixels. Nearest-neighbor scaling enlarges it by five in each dimension to 1280 by 340 pixels. The result is encoded as H.264 video.

```sh
./ffvm view bb2.mkv bb2.mp4
./ffvm view bb2.mkv bb2-fast.mp4 60
```

The two video representations have different uses. The FFV1 file holds the values of the machine words and supplies the input to `verify`. The MP4 file shows the locations and changes of those words. The `demo` directory contains both representations for `bb2` and `hello`.

= The first computation

The script `proofs/fib.sh` contains an earlier experiment using FFmpeg's audio expression evaluator. It constructs an `aevalsrc` source with a sample rate of one. On the first sample the expression initializes two temporary registers to one. On successive samples it outputs a Fibonacci number and advances the register pair. The third temporary holds their sum. FFmpeg writes the samples as little-endian 64-bit floating-point numbers; `od`, `tr`, `grep`, and `awk` turn the numbers into lines of text.

```sh
sh proofs/fib.sh 10
```

```
F(0) = 1
F(1) = 1
F(2) = 1
F(3) = 2
F(4) = 3
F(5) = 5
F(6) = 8
F(7) = 13
F(8) = 21
F(9) = 34
```

The audio expression holds its recurrence in the evaluator's temporary registers. FFVM places the persistent quantities in the pixels instead. The progression from the audio recurrence to the video machine introduces addressable memory, an instruction pointer, branches, an assembler, and eventually a program capable of assembling itself. The audio script remains in the source tree as the first experiment.

= Testing and self-assembly

`make test` executes 21 instruction test programs through the graph. They exercise arithmetic, the stack, branches, registers, direct and indirect memory operations, probes, 16-bit values, and data addresses near the end of memory. A tape test sends the word `hello` through the echo program. The expected values are compared with the output of the driver.

For each of the twelve example programs, `verify.sh` assembles the mnemonic source, assembles the compact source, and runs `assembler.ff` on the compact source using the native machine. It compares all three binary files with `cmp`. This tests the source parsers, label resolution, and the assembler written in the machine language together.

The script records three programs through FFmpeg and verifies the resulting videos: `count`, `bb2`, and `gcd`. It also runs the programs through the native machine and checks their output. The ordinary suite runs `bb2`, `count`, `sum`, `hello`, `gcd`, and `fib` through the graph. A separate graph test assembles a small program with a wide operand and a branch. The native self-assembly test compares the 1102-byte assembler with the bytes produced by itself.

```
make test       # instructions, assemblers, programs, and traces
make full       # the longer programs and self-assembly in the graph
make selfhost   # self-assembly with a checkpoint
```

The full test also executes the longer text programs and both Brainfuck examples through the graph. `selfhost.sh` builds a reference binary with the C assembler and executes the compact assembler with its own source as input. It measures the execution time and compares the two output files. The checkpoint allows the computation to be continued in a later invocation.

The ordinary test suite completes with 57 passed tests. For the source and recordings accompanying these notes the assembler binary contains 551 words, and self-assembly in the native machine halts at step 69671 with 1102 output bytes identical to the reference. The supplied FFV1 recordings give the following verification results:

```
recording       frames    transitions    mismatches
bb2.mkv           426          425             0
hello.mkv          85           84             0
```

Both recordings end with the halt bit set. A new execution of `bb2` through the graph produces the same transition count and output value of four. Its newly recorded video also passes the transition comparison. The self-assembly through the video graph is recorded in the project notes as having taken 69671 steps and produced the identical binary.

The instruction tests check the results of small computations. Assembly comparison checks the representation of programs. Self-assembly checks the assembler operating on its own text. Video verification checks the internal states of a computation one instruction at a time.

= Size and execution time

The C source contains 1221 lines. The generated CPU expression is 2175 bytes. The native transition routine contains 70 lines. The compact assembler occupies 828 bytes of source and 1102 bytes in assembled form. Each machine state occupies 128 KiB in its raw representation, regardless of the size of the program.

The following are instruction counts for the programs. The echo and reversal counts use the supplied 16-byte input file. The two interpreter counts use the Brainfuck source files in `programs`.

```
program                  instructions
count                          23
hello                          84
sum                            87
gcd                           121
echo                          249
rev                           279
bb2                           425
fib                           833
collatz                      2566
primes                       7050
bf (hi.b)                   19297
rule110                     22307
bf (hello.b)                45128
assembler on itself         69671
```

The project records a rate of approximately 200 instructions per second on a two-core machine, or about five milliseconds per state transition. The original driver started FFmpeg for each instruction and took approximately 0.1 to 0.2 seconds per step. Keeping one FFmpeg process open removes repeated process creation and parsing of the CPU expression. The reported graph self-assembly took five minutes and 33 seconds.

The cost of an instruction includes the construction of the next frame and the transport of two raw frames through the pipes. At 200 instructions per second the two directions of the feedback loop carry about 50 MiB per second. The filter evaluates the pixels of a state even when the instruction changes only a few of them. This is the representation used by the machine: one complete image per instruction.

The timing of a recording is separate from the timing of the computation. At 30 frames per second the 426 frames of the busy beaver occupy about 14 seconds of video. The 22308 frames of Rule 110 occupy about twelve minutes. An encoded video stores this sequence at its selected presentation rate.

= Implementation notes

There are three representations of a program in FFVM: source characters, a sequence of words, and pixels in the program rows. The assembler changes the first into the second; frame initialization changes the second into the third. The CPU fetches the words by their coordinates. There is no instruction translation during execution.

The opcode lists in `ffvm.c` are shared by the construction of the filter and the native transition. The filter decoder is assembled as text from conditions and value expressions; the native decoder is written as C statements. The program and memory address calculations, stack effects, arithmetic, and flag changes have corresponding forms in the two implementations. The verifier relates them by comparing the successor states.

An output cell is treated in the same manner as a register. An output tape is treated in the same manner as an array. A checkpoint is a serialization of the state rather than a collection of separate driver objects. A video is a sequence of these states. Each of these facilities follows from using one representation for the contents of the machine.

The assembler, Turing machine, cellular automaton, and interpreter have no special entry into the filter. They are sequences of ordinary opcodes. The assembler's character and label tables, the busy beaver's tape, the two arrays of Rule 110, and the Brainfuck cells occupy data words. The filter sees only the instructions and the memory operands.

= Conclusion

FFVM is a virtual computer whose instruction cycle is a video filter. Its state is a 256 by 256 image of 16-bit words, and its CPU is a fixed `geq` expression. The instruction set supplies arithmetic, a stack, registers, memory, and control flow. The C driver supplies the initial state, the feedback loop, and the external input and output.

The machine assembles its own assembler. It executes a Turing machine, a cellular automaton, and an interpreter for another programming language. It records the states of these computations as lossless video, and the native transition checks the relationship between successive frames. A program, a running state, a saved state, and the frames of a computation use the same machine representation.

The video is the computation written as a sequence of images. The filter is the instruction cycle that relates one image to the next.

#strong[Availability.] The source code, assembler, programs, tests, and demonstration files are distributed under the GPL-3.0-only license by Ivan Gaydardzhiev in the year of 2026. The license text is in `COPYING`.
