#let doi = "10.5281/zenodo.24998335"

#set document(
  title: "On the Computational Universality of the Moving Image: A Virtual Machine in FFmpeg",
  author: "Ivan Gaydardzhiev",
  description: [DOI: #doi],
  keywords: (
    "Computational universality",
    "Theory of computation",
    "Virtual machines",
    "Image transformation",
    "Computational state",
    "FFmpeg",
    "FFVM",
    doi,
  ),
)
#set page(paper: "a4", margin: 28mm, numbering: "1")
#set text(font: "New Computer Modern", size: 11pt, lang: "en", region: "GB")
#set par(justify: true, leading: 0.62em, first-line-indent: 1.2em, spacing: 0.65em)
#set heading(numbering: "1.")
#show heading.where(level: 1): set text(size: 13pt, weight: "bold")
#show heading.where(level: 2): set text(size: 11pt, weight: "bold")
#show raw: set text(size: 9pt)
#let subhead(body) = heading(level: 2, numbering: none, body)
#let ffvm = smallcaps[ffvm]
#let eq(n, body) = block(width: 100%, above: 0.7em, below: 0.7em)[
  #grid(columns: (1fr, auto, 1fr), align: (left, center, right), [], body, [(#n)])
]
#let refs(n, body) = block(width: 100%, above: 0.35em, below: 0.35em)[
  #set par(first-line-indent: 0pt)
  #grid(columns: (2em, 1fr), align: (left, left), [\[#n\]], body)
]

#align(center)[
  #set par(first-line-indent: 0pt)
  #text(size: 18pt, weight: "bold")[On the Computational Universality \ of the Moving Image]
  #v(8pt)
  #text(size: 13pt, style: "italic")[A Virtual Machine in FFmpeg]
  #v(15pt)
  #text(size: 10pt, style: "italic")[by]
  #v(3pt)
  #text(size: 12pt)[Ivan Gaydardzhiev]
  #v(6pt)
  #text(size: 10pt)[December 2026]
]
#v(8pt)
#align(center)[#text(size: 10pt, weight: "bold")[ABSTRACT]]

#pad(x: 1.8em)[
  #set text(size: 10pt)
  #set par(first-line-indent: 0pt)
A moving image is ordinarily employed to exhibit the progress of a process which takes place elsewhere. We consider an arrangement in which the operation producing the next image is itself the operation of a computer. A complete configuration of a machine is represented by a numerical image; the repeated application of a fixed image transformation effects the computation. A construction with extensible images is shown to be universal. A finite instance of the arrangement, implemented as a virtual machine in FFmpeg, executes stored programmes, including an assembler which assembles its own source. Since the successive configurations are themselves images, the computation admits a record from which its progress may be examined and its operation continued. We consider the consequences of this common representation for the relation between a machine, its operation and the record of its operation.
]
#v(0.7em)

= Images and configurations

Suppose that a film is made of the operation of a computing machine. There is a distinction between the succession of pictures in the film and the succession of configurations of the machine. The machine is not ordinarily affected by the pictures; its operation supplies the occasion for their production. Let us consider the converse arrangement, in which the picture of the machine is supplied to an apparatus which, by operating upon the picture, produces the next configuration of the machine. We shall require that the result of the operation be a picture of the same kind as that which was supplied to it, so that the operation may be repeated.

By a picture, or image, we shall mean here a rectangular array of numbers. The numbers need not have an interpretation in terms of visible objects. The use of a number as the intensity of a point in an image is no more restrictive, for our purpose, than the use of a printed figure as a symbol on a tape. What is required of the representation is that the numbers which are to have computational significance may be recovered without ambiguity.

In his account of computing machines Turing distinguishes the complete configuration of a machine from its internal condition alone \[1, § 2\]. The tape, the position scanned and the condition of the machine must all be specified. This distinction is of considerable importance here. A picture of the contents of memory, for example, will not ordinarily determine the subsequent operation of a computer unless the other particulars of its configuration are also given.

Let $C$ denote a configuration of a deterministic machine and let $delta$ be the operation by which the next configuration is obtained. By an image representation of the machine we shall mean an effective encoding $E$ of its configurations, together with a decoding operation $D$, such that
#eq(1)[$ D(E(C))=C. $]
The decoding operation need not be defined for all images. An image for which it is defined and for which the requisite conditions on the machine's state are satisfied will be called an admissible image.

We must distinguish the sufficiency of this representation from its employment in the computation. Equation (1) may hold equally well for a photographic record of a machine, provided that the photograph contains all the particulars of its configuration. It is the manner in which the representation is used, rather than the completeness of the representation alone, which concerns us.

= The transformation of an image

Let $G$ be an operation upon admissible images. Suppose that, whenever a further instruction of the machine is to be performed, $G$ produces an admissible image and satisfies
#eq(2)[$ D(G(F))=delta(D(F)). $]
The form of $G$ is to remain the same throughout the computation. The particulars of an instruction, when these are required, are obtained from the image. No separate description of the current instruction is supplied to the transformation.

#block[
*Proposition 1.* _If an image representation and a transformation satisfy (1) and (2), the succession of images obtained by repeated application of the transformation represents the successive configurations of the machine._
]
_Proof._ Put $F_0=E(C_0)$ and $F_(r+1)=G(F_r)$. Then $D(F_0)=C_0$. If $D(F_r)=delta^r(C_0)$, we have
$ D(F_(r+1))=D(G(F_r)) =delta(D(F_r)) =delta^(r+1)(C_0). $
The result follows by induction for every step of the computation up to its termination. #h(1fr) □

#figure(
  grid(columns: (auto, auto, auto, auto, auto), column-gutter: 0.9em, row-gutter: 0.4em, align: center,
    $C_0$, $arrow.r^(delta)$, $C_1$, $arrow.r^(delta)$, $C_2$,
    $arrow.t D$, [], $arrow.t D$, [], $arrow.t D$,
    $F_0$, $arrow.r^G$, $F_1$, $arrow.r^G$, $F_2$,
  ),
  kind: "diagram", supplement: [Figure],
  caption: [The succession of images and the corresponding succession of configurations. The lower succession is the one actually produced.],
)

There may be numbers in an image which have no significance to the machine. We need not require their preservation in order to establish the proposition. It is sufficient that the decoding of the successor be independent of such numbers. If $F$ and $F'$ denote the same configuration, their successors must denote the same configuration also. The admission of redundant parts of an image is therefore harmless only when the transition respects the equivalence so introduced.

#subhead[A machine in FFmpeg]

The arrangement has been realised in a machine called #ffvm;, described in the accompanying notes \[2\]. It is a stored-programme stack machine. A frame of $256$ by $256$ sixteen-bit numbers contains the programme, the data, the stack, the registers and the words governing the progress and termination of the computation. Its external representation is a grayscale video frame. The distinction between a register and an element of memory is a distinction in the use and position of a number, not in the kind of object by which it is represented.

The transformation is an expression for the `geq` video filter of FFmpeg \[3\]. In its application to a point of the output image the expression may refer to other points of the input image. This facility is sufficient to obtain the instruction from the programme region, to obtain its operands and to determine whether the point in question is to be altered. For an ordinary data store, for instance, the transformation of the data region is of the form
$ G(F)(x,y) = cases(v & (x,y) = phi(a), F(x,y) & "otherwise") $
where $a$ and $v$ are the address and value obtained from the input configuration and $phi$ is the correspondence between addresses and image coordinates. The changes to the control words and the stack are determined from the same input image. The points of the output are thus obtained from the old configuration, not from a succession of partially altered configurations.

The expression is unchanged when a different programme is put into the image. A C programme prepares the initial frame and returns the output of the filter to its input, using pipes. It attends to termination and to the disposition of the results. The instruction transition is performed by the video filter; the return of its result supplies the repetition necessary to execution. In this respect the return of the image serves much the same purpose as the provision of successive instruction cycles in an ordinary computer.

The correspondence in (2) may be seen directly in the expression. If $p$ and $s$ are the instruction and stack pointers, and $u$ and $v$ are the words at stack positions $s-2$ and $s-1$, the addition case writes $(u+v) op("mod") 65536$ at position $s-2$, decreases $s$ by one and increases $p$ by one. The other words are copied. The conditional jump on zero, with address $a$, decreases the stack pointer by one and replaces $p$ by $a$ if $v=0$, or by $p+2$ otherwise. Both cases are obtained by selecting output values from the same input image. The remaining cases are arranged on the same principle: the expression selects the changes prescribed by the instruction and copies the words not so affected. The decoding selects the words assigned to the machine, and the correspondence concerns instructions whose operands, addresses and stack positions lie within their assigned regions.

#subhead[The place of the state]

The original experiment from which #ffvm; developed was an audio expression for the Fibonacci recurrence. The two quantities necessary for the recurrence were retained in registers belonging to the expression evaluator; the successive audio samples were the terms emitted by it. A sample by itself did not, in general, specify the condition of the evaluator from which the recurrence was to proceed.

The significant division in the present arrangement is between the law of the computation and its particular condition. The former belongs to the transformation; the latter, in its entirety, belongs to the object transformed. The apparatus retains no part of the machine's condition which must be supplied separately at the next instruction: its working quantities are derived anew from the image. One may consequently discontinue the operation of the apparatus, convey the image to another apparatus implementing the same transformation, and there continue the computation. What is conveyed is not a description from which a machine must first be restored to its former condition, but the very object upon which the next operation is to be performed. Nor is a special representation required in order to retain the computation for subsequent examination. The preservation of a configuration and the preservation of the operand of the next instruction are one and the same act.

= On universality

The capacity of the particular machine is finite. We shall consider universality in the usual sense in which storage may be provided in whatever quantity a particular computation requires. Turing makes a corresponding distinction in his discussion of digital computers \[4, § 5\]. The question is whether the arrangement of computation by successive images imposes a restriction additional to that imposed by the quantity of storage.

We may dispense even with the comparatively elaborate instructions of #ffvm; in establishing the answer. Consider a fixed universal Turing machine $U$ with finite tape alphabet $A$, blank symbol $b$, and finite set of conditions $Q$. For simplicity take its tape to extend in both directions. Its instruction table associates with the condition $q$ and the scanned symbol $a$ a new condition $q'$, a symbol $a'$ to be written and a direction $d$, where $d in \{-1,0,1\}$.

Construct images consisting of a row of points, each taking one of the values in the finite set
$ B = A dot(union) (Q times A). $
There is a distinct numerical value for each member of this set. An ordinary point represents a tape symbol. A point with value $(q,a)$ represents the scanned square, together with the condition of the machine. There is exactly one such marked point in an admissible image. The row represents a finite interval of the tape containing the scanned square and all the nonblank squares; the tape beyond it is understood to be blank. For definiteness we regard two configurations of the two-way tape which differ only by a translation of the tape and the scanned position together as the same configuration. If an absolute origin is wanted, one further bit at each point, marking the origin and preserved by the rule, suffices. A one-row image is sufficient, though a fixed number of identical rows may be used if a rectangular picture of greater height is desired.

We shall now give a single rule for obtaining a new image from an old one. At each application let the interval represented by the image be extended by one blank square at either end. The value of each point in the new interval is determined by the old value at that point and those at its two immediate neighbours. Outside the old interval the old value is taken to be $b$.

At the point marked $(q,a)$, consult the instruction table of $U$. If $d=0$, replace the value by $(q',a')$; otherwise replace it by $a'$. At an ordinary point of value $c$, examine its neighbours. If the marked point is an immediate neighbour and the instruction directs the mark towards the point under consideration, replace $c$ by $(q',c)$. In all other cases leave $c$ unaltered. A marked point in a halting condition signifies the end of the computation.

#figure(
  table(columns: (auto, auto, auto, auto, auto, auto, auto, auto),
    align: center, inset: (x: 0.65em, y: 0.4em), stroke: 0.5pt,
    [old], [], $u$, $(q,a)$, $c$, $v$, $b$, [],
    [new], $b$, $u$, $a'$, $(q',c)$, $v$, $b$, $b$,
  ),
  kind: "diagram", supplement: [Figure],
  caption: [A move to the right. Two blank points have been admitted at the margins. Only the writing of a symbol and the transfer of the marked condition affect the represented tape.],
)


#block[
*Proposition 2.* _There exists a fixed, effectively specified transformation of finite numerical images which, when iterated with extensible storage, is capable of universal computation._
]
_Proof._ The rule just given has a finite specification, since its possible neighbourhoods belong to $B^3$. For each nonterminal configuration of $U$ the rule writes the prescribed symbol and transfers the marked condition exactly as prescribed by the instruction table. The other symbols are preserved. The extension of the margins ensures that the marked point and all nonblank squares are contained in the next image. Thus the image obtained represents the next configuration of $U$, irrespective of the amount of blank margin. By Proposition 1 its iterates represent the computation of $U$. The programme to be interpreted by $U$ and its input may be placed in the initial image. Since $U$ is universal, the same image transformation suffices for every computable function, with a suitable initial image and decoding of the result. Conversely, an ordinary Turing machine can construct each successive finite image by scanning its points and applying the finite rule. The construction therefore has precisely the computational power of a Turing machine. #h(1fr) □

In this construction both the range of values of a point and the rule for its alteration remain fixed. It is the extent of the image which is permitted to vary. No indefinitely precise number, or operation upon an infinite image, is required. At every finite stage the entire image is finite.

The relation of this construction to #ffvm; may be seen by considering the latter's simulation of a Turing machine. A sequence of data words represents the tape; registers represent the scanned position and the condition; and an ordinary stored programme effects the reading, writing and motion prescribed by the instruction table. The operation corresponding to a single move of the simulated machine is divided into several image transformations. The supplied two-state machine is an instance of this arrangement. The fixed-size stack machine has finite address and word widths; the extensible construction above establishes the universality of the method of representation and transformation, independently of those choices of capacity.

The evolution of a spatial array according to a repeated rule is familiar from cellular automata \[5, 6\]. General-purpose operations on graphics machinery are also well established \[7\]. The interest of the present arrangement is in the use of the image as the common representation of the programme and its running state in an ordinary video-processing system. In the formal construction the instruction table of a universal machine is embodied in the transformation; in #ffvm; it is the stack instruction set that is embodied in the transformation, whilst the programme is obtained from the image. In both, changing the initial image rather than the transformation changes the computation.

= The record of a computation

Turing, in developing the universal machine, considers a machine which writes successive complete configurations of another machine \[1, § 6\]. There is a useful relation between this procedure and the arrangement considered here. The objects produced in the course of the computation are already representations of its complete configurations. To retain them is to obtain a record of the computation without devising another representation of the machine for the purpose.

Suppose a computation terminates after $n$ applications of $G$. Its record is the sequence
$ cal(H)=(F_0,F_1,dots.h,F_n),quad F_(i+1)=G(F_i). $
In #ffvm; such a record is written as lossless video (FFV1). A second, rendered video may be produced to make the registers and memory more readily distinguishable to an observer. The former retains the numbers with which the machine operates; the latter exhibits selected properties of those numbers. It is with the former that the following observations are concerned.

#subhead[Continuation]

Consider the image $F_k$ taken from the record. Given the transformation and the condition for stopping, it suffices to obtain the remaining configurations of the closed computation. For $0<= j<= n-k$,
$ G^j(F_k)=F_(k+j). $
The record up to $F_k$ need not be supplied. The index $k$ may be of interest to the observer, but is not required in the instruction transition of the machine. External input in #ffvm; is placed in memory at the commencement of execution, and the prescribed output is recovered from the terminal configuration. The above observation therefore applies to the intervening computation without a further input from its surroundings.

This property was examined with a programme which halts after 23 instructions. One execution was recorded in its entirety; a second was stopped after the seventh instruction, its configuration saved, and the computation resumed. On joining the records and omitting the duplicate configuration at their junction, the 24 decoded frames of the two records were identical in all their $3 thin 145 thin 728$ bytes. The presentation rates and numbers of filter threads in the two parts of the resumed execution differed. The checkpoint contains an instruction count for the use of the driver, but the operation producing the successor does not depend upon it.

We may now distinguish the order of the images from the rate at which they are displayed. The former is a property of the computation; the latter is a property of its presentation. Changing the time allotted to the display of a configuration does not change the configuration. The step number, rather than the elapsed time indicated by a video player, is the natural measure of succession in this arrangement.

#subhead[Examination]

The record also affords a means of examining the computation. Given two neighbouring images, one may determine the next configuration from the first and compare it with the configuration contained in the second. The examination can be made without knowledge of the configurations preceding the pair. If each pair is consistent with the transition, the record as a whole is a possible succession of configurations of the machine.

A native implementation of the instruction transition is supplied with #ffvm; for this purpose. It is distinct from the filter which performs the recorded computation. The comparison is made on the words assigned to the machine. The results of examining two supplied recordings are given in Table 1. In further one-step experiments, 276 configurations, comprising twelve cases for each of the 23 instructions, were passed to the filter and compared with a numerical reference. Agreement was obtained throughout these cases. The results were unchanged on varying the rate, the filter threads and the order in which the test configurations were supplied. The regression and transition experiments used FFmpeg 7.1.5.

#figure(
  table(columns: (auto, auto, auto, auto), align: (left, right, right, right),
    inset: (x: 0.65em, y: 0.4em), stroke: none,
    table.hline(stroke: 0.8pt),
    [Recording], [Frames], [Transitions], [Differences],
    table.hline(stroke: 0.5pt),
    [Two-state Turing machine], [426], [425], [0],
    [Hello], [85], [84], [0],
    table.hline(stroke: 0.8pt),
  ),
  caption: [Examination of the supplied lossless records against the native instruction transition.],
) <tab-experiments>

There are two quite different questions which may be asked of a computation: whether the machine has proceeded in accordance with its rules, and whether the rules, applied to the given problem, produce the intended result. The latter requires a specification of the problem. Turing's early discussion of checking a routine is concerned with this more general question of the correctness of a programme \[8\]. Examination of successive images supplies a means of answering the former question. To establish a completed computation of a specified programme, the initial configuration and the condition of the final one must be examined as well.

It is worth observing that the possibility of recovering an earlier configuration from a record does not require the operation of the machine to be reversible. If two different configurations give rise to the same successor, the successor alone cannot decide which of them preceded it. The record may nevertheless preserve that distinction. In retaining the images we preserve particulars which the further operation of the machine may discard.

#subhead[A programme and its description]

An assembler written in the language of #ffvm; provides a further illustration of the representation. Its own assembled form is placed in the programme region of an image, and its own source text is placed in the data region. The machine is set in motion by the same transformation as before. On termination the output consists of 551 words, or 1,102 bytes, identical to the assembler produced from that source by the assembler in C.

Write $s$ for the source of the assembler, $A(s)$ for its assembly by the external assembler, and $op("out")$ for the extraction of the prescribed result from a terminal image. If $L(p,s)$ denotes the initial image with programme $p$ and input $s$, the experiment gives
#eq(3)[$ op("out")(G^(69671)(L(A(s),s)))=A(s). $]
In an execution on the author's computer on 7 December 2026 the machine halted with the normal halt flag set after 69,671 instructions. The comparison of the two 1,102-byte objects succeeded; the elapsed time was 675 seconds. The comparison is made by the supplied `selfhost.sh`, which assembles the source with the C assembler, executes the assembler inside FFmpeg and compares the resulting bytes. The experiment has been repeated successfully. The terminal transcript of the execution is included in the accompanying research evidence archive.

The significance of this example is that the same programme occurs in two roles. In its assembled form it determines the succession of instructions performed by the machine. In its source form it is the material upon which those instructions operate. The resulting object is again suitable for placement in the programme region of an image. The distinction between a programme and its description is preserved, whilst both are admitted to a common representation. The transformation itself need not be altered to accommodate either role.

= Remarks

The arrangement may be regarded as a particular consequence of choosing a representation and adhering to it at the boundaries between operations. In Plan 9 the representation of resources by file systems and their composition in a name space bring objects of quite different kinds within the reach of common operations \[9, 10\]. In the present case it is the condition of a computation that is given a representation ordinarily used for quite another purpose. A number of facilities then follow from the operations already available upon that representation. An image may be copied, retained, transmitted or supplied to the transformation again. When that image is a complete configuration of a machine, these are also operations upon the machine's condition.

We have considered three relations. A representation may contain the particulars necessary to determine the further operation of a machine. A transformation of the representation may effect that operation. And the successive representations, when retained, may constitute a record of the operation. The universality construction shows that no restriction on computability need arise from the choice of finite numerical images as the successive representations, provided that their extent is allowed to increase as required.

The distinction with which we began may now be stated rather more precisely. An image does not acquire a different computational character by being made to resemble the interior of a computer. It acquires that character in an arrangement in which it contains a configuration and is the object upon which the transition operates. Two identical images may thus have quite different uses: one may be displayed to an observer, and the other may be returned to the apparatus which produces its successor.

In the machine described here, there is no need to change the representation in passing from the latter use to the former. The image which is retained for examination is of the same kind as the image upon which the next instruction operates. The moving image may accordingly be both the means by which a computation proceeds and the record by which its progress is known.



#heading(level: 1, numbering: none)[References]
#block[
#set text(size: 10pt)
#refs(1)[A. M. Turing, ‘On Computable Numbers, with an Application to the Entscheidungsproblem’, #emph[Proc. London Math. Soc.], series 2, 42 (1936–37), 230–265. #link("https://doi.org/10.1112/plms/s2-42.1.230")[doi:10.1112/plms/s2-42.1.230].]
#refs(2)[I. Gaydardzhiev, #emph[Notes on the FFmpeg Virtual Machine (FFVM)], 2026. Accompanying source distribution, including `ffvm.c`, `assembler.ff`, `verify.sh`, `selfhost.sh` and the example recordings.]
#refs(3)[The FFmpeg developers, #emph[FFmpeg Filters Documentation], section ‘geq’. #link("https://ffmpeg.org/ffmpeg-filters.html#geq").]
#refs(4)[A. M. Turing, ‘Computing Machinery and Intelligence’, #emph[Mind], 59 (1950), 433–460. #link("https://doi.org/10.1093/mind/LIX.236.433")[doi:10.1093/mind/LIX.236.433].]
#refs(5)[T. Toffoli and N. Margolus, #emph[Cellular Automata Machines: A New Environment for Modeling], MIT Press, 1987.]
#refs(6)[M. Cook, ‘Universality in Elementary Cellular Automata’, #emph[Complex Systems], 15 (2004), 1–40.]
#refs(7)[I. Buck, T. Foley, D. Horn, J. Sugerman, K. Fatahalian, M. Houston and P. Hanrahan, ‘Brook for GPUs: Stream Computing on Graphics Hardware’, #emph[ACM Trans. Graphics], 23 (2004), 777–786.]
#refs(8)[A. M. Turing, ‘Checking a Large Routine’, #emph[Report of a Conference on High Speed Automatic Calculating Machines], Cambridge, 1949, 67–69. King's College, Cambridge, Turing Digital Archive, AMT/B/8.]
#refs(9)[R. Pike, D. Presotto, K. Thompson, H. Trickey and P. Winterbottom, ‘The Use of Name Spaces in Plan 9’, #emph[ACM SIGOPS Operating Systems Review], 27(2) (1993), 72–76; first presented in 1992.]
#refs(10)[R. Pike, D. Presotto, S. Dorward, B. Flandrena, K. Thompson, H. Trickey and P. Winterbottom, ‘Plan 9 from Bell Labs’, #emph[Computing Systems], 8(3) (1995), 221–254.]
]

#v(1em)
#align(center)[
  #text(size: 9pt)[
    © 2026 Ivan Gaydardzhiev. \
    Licensed under #link("https://creativecommons.org/licenses/by/4.0/")[
      Creative Commons Attribution 4.0 International (CC BY 4.0)
    ].
  ]
]
