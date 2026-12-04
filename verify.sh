#!/bin/sh
#Copyright (C) 2026 Ivan Gaydardzhiev
#Licensed under the GPL-3.0-only

G='\033[0;32m'
R='\033[0;31m'
Y='\033[0;33m'
N='\033[0m'
full="${1}"
fails=0

[ ! -f ffvm ] && make
[ ! -f assembler.ff ] && { printf "assembler.ff not found\n"; exit 1; }
[ -z "$(command -v ffmpeg)" ] && { printf "ffmpeg not found\n"; exit 1; }

terr=$(mktemp)
t1=$(mktemp)
t2=$(mktemp)
t3=$(mktemp)
tmk=$(mktemp)
trap 'rm -f "${terr}" "${t1}" "${t2}" "${t3}" "${tmk}"' EXIT

fprint() {
	printf "[%s] Test: %-25s Result: %b\n" "$(date '+%Y-%m-%d %H:%M:%S')" "${1}" "${2}"
}

chk() {
	[ "${3}" = "${2}" ] && {
		fprint "${1}" "${G}PASSED${N}"
		return 0
	} || {
		fprint "${1}" "${R}FAILED${N}"
		printf "expected:\n%s\ncaptured:\n%s\n\n" "${2}" "${3}"
		fails=$((fails + 1))
		return 1
	}
}

mach() {
	captured=$(./ffvm run -m -e "${3}" 2>"${terr}")
	chk "${1}" "${2}" "${captured}"
}

prog() {
	[ "${5}" = "model" ] && captured=$(./ffvm model ${4} -t - "programs/${1}.fm" 2>"${terr}")
	[ "${5}" = "graph" ] && captured=$(./ffvm run ${4} -t - "programs/${1}.fm" 2>"${terr}")
	chk "${5} ${1}" "${3}" "${captured}"
}

asmeq() {
	./ffvm asm "programs/${1}.fm" "${t1}" 2>"${terr}"
	./ffvm asm "programs/${1}.ff" "${t2}" 2>"${terr}"
	./ffvm model -i "programs/${1}.ff" -t "${t3}" assembler.ff 2>"${terr}"
	cmp -s "${t1}" "${t2}" && cmp -s "${t1}" "${t3}" && {
		fprint "Assembler ${1}" "${G}PASSED${N}"
		return 0
	} || {
		fprint "Assembler ${1}" "${R}FAILED${N}"
		fails=$((fails + 1))
		return 1
	}
}

trace() {
	rm -f "${tmk}"
	captured=$(./ffvm run -o "${tmk}.mkv" "programs/${1}.fm" 2>"${terr}")
	captured=$(./ffvm verify "${tmk}.mkv" 2>&1)
	rm -f "${tmk}.mkv"
	case "${captured}" in
	*", 0 mismatches, last frame halted")
		fprint "Video Trace ${1}" "${G}PASSED${N}"
		;;
	*)
		fprint "Video Trace ${1}" "${R}FAILED${N}"
		printf "%s\n" "${captured}"
		fails=$((fails + 1))
		;;
	esac
}

while IFS='|' read -r n e p; do
	mach "${n}" "${e}" "${p}"
done <<'EOF'
Machine Add|result: 7|push:3,push:4,add,emit,halt
Machine Sub|result: 7|push:10,push:3,sub,emit,halt
Machine Mul|result: 42|push:6,push:7,mul,emit,halt
Machine Div|result: 5|push:20,push:4,div,emit,halt
Machine Dup|result: 25|push:5,dup,mul,emit,halt
Machine Precedence|result: 14|push:2,push:3,push:4,mul,add,emit,halt
Machine Swap|result: 1|push:1,push:2,swap,sub,emit,halt
Machine Jmp|result: 1|push:1,jmp:skip,push:99,skip:,emit,halt
Machine Branch|result: 222|push:2,push:3,gt,jz:l1,push:111,jmp:l2,l1:,push:222,l2:,emit,halt
Machine Countdown|result: 0|push:5,loop:,push:1,sub,dup,jnz:loop,emit,halt
Machine Registers|result: 15|push:0,storer:0,push:5,loop:,dup,loadr:0,add,storer:0,push:1,sub,dup,jnz:loop,pop,loadr:0,emit,halt
Machine Store Load|result: 42|push:42,store:7,load:7,emit,halt
Machine Storex|result: 99|push:99,push:5,storex,load:5,emit,halt
Machine Loadx|result: 77|push:77,store:9,push:9,loadx,emit,halt
Machine Overwrite|result: 2|push:1,store:3,push:2,store:3,load:3,emit,halt
Machine Heap Sum|result: 6|push:0,storer:0,w:,loadr:0,push:1,add,loadr:0,storex,loadr:0,push:1,add,storer:0,loadr:0,push:3,lt,jnz:w,push:0,loadx,push:1,loadx,add,push:2,loadx,add,emit,halt
Machine Probe|result: 9|push:9,probe,halt
Machine Probe Resume|result: 7|push:3,probe,push:4,add,emit,halt
Machine Wide Values|result: 800|push:300,push:500,add,emit,halt
Machine 16 Bit|result: 40000|push:40000,store:15000,load:15000,emit,halt
Machine Far Data|result: 321|push:321,push:15800,storex,push:15800,loadx,emit,halt
EOF

printf "hello" > "${t1}"
echo_out=$(./ffvm run -i "${t1}" -t - programs/echo.fm 2>"${terr}")
chk "Tape Echo" "hello" "${echo_out}"

for p in count sum hello fib primes collatz gcd bb2 rule110 rev echo bf; do
	asmeq "${p}"
done

for p in count bb2 gcd; do
	trace "${p}"
done

h='Hello from inside a video!'
f='0 1 1 2 3 5 8 13 21 34 55 89 '
q='2 3 5 7 11 13 17 19 23 29 31 37 41 43 47 53 59 61 67 71 73 79 83 89 97 '
r='.......................#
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
............##.#...#####'
hello_bf='Hello World!'

for e in model graph; do
	[ "${e}" = "graph" ] && [ "${full}" != "full" ] && continue
	prog count "" "" "" "${e}"
	prog sum "" "" "" "${e}"
	prog hello "" "${h}" "" "${e}"
	prog fib "" "${f}" "" "${e}"
	prog primes "" "${q}" "" "${e}"
	prog collatz "" "111 " "" "${e}"
	prog gcd "" "21 " "" "${e}"
	prog rule110 "" "${r}" "" "${e}"
done

for e in model graph; do
	[ "${e}" = "graph" ] && [ "${full}" != "full" ] && continue
	eng=model
	[ "${e}" = "graph" ] && eng=run
	captured=$(./ffvm ${eng} -i programs/rev.txt -t - programs/rev.fm 2>"${terr}")
	chk "${e} rev" "
etelpmoc gniruT" "${captured}"
	captured=$(./ffvm ${eng} -i programs/hi.b -t - programs/bf.fm 2>"${terr}")
	chk "${e} bf hi" "Hi" "${captured}"
	captured=$(./ffvm ${eng} -i programs/hello.b -t - programs/bf.fm 2>"${terr}")
	chk "${e} bf hello" "${hello_bf}" "${captured}"
done

captured=$(./ffvm model programs/bb2.fm 2>"${terr}")
chk "model bb2" "result: 4" "${captured}"
captured=$(./ffvm run programs/bb2.fm 2>"${terr}")
chk "graph bb2" "result: 4" "${captured}"
captured=$(./ffvm run programs/count.fm 2>"${terr}")
chk "graph count" "result: 0" "${captured}"
captured=$(./ffvm run programs/sum.fm 2>"${terr}")
chk "graph sum" "result: 55" "${captured}"
captured=$(./ffvm run -t - programs/hello.fm 2>"${terr}")
chk "graph hello" "${h}" "${captured}"
captured=$(./ffvm run -t - programs/gcd.fm 2>"${terr}")
chk "graph gcd" "21 " "${captured}"
captured=$(./ffvm run -t - programs/fib.fm 2>"${terr}")
chk "graph fib" "${f}" "${captured}"

printf 'p300jA:Aeh' > "${t1}"
./ffvm asm "${t1}" "${t2}" 2>"${terr}"
./ffvm run -i "${t1}" -t "${t3}" assembler.ff 2>"${terr}"
cmp -s "${t2}" "${t3}" && fprint "Selfhost Wide Operand" "${G}PASSED${N}" || {
	fprint "Selfhost Wide Operand" "${R}FAILED${N}"
	fails=$((fails + 1))
}

./ffvm asm assembler.ff "${t2}" 2>"${terr}"
./ffvm model -i assembler.ff -t "${t3}" assembler.ff 2>"${terr}"
cmp -s "${t2}" "${t3}" && fprint "Selfhost Own Source (model)" "${G}PASSED${N}" || {
	fprint "Selfhost Own Source (model)" "${R}FAILED${N}"
	fails=$((fails + 1))
}

[ "${full}" = "full" ] && {
	./ffvm run -i assembler.ff -t "${t3}" assembler.ff 2>"${terr}"
	cmp -s "${t2}" "${t3}" && fprint "Selfhost Own Source" "${G}PASSED${N}" || {
		fprint "Selfhost Own Source" "${R}FAILED${N}"
		fails=$((fails + 1))
	}
} || fprint "Selfhost Own Source" "${Y}SKIPPED${N} (make selfhost)"

[ "${fails}" -eq 0 ] && exit 0
printf "%d failed\n" "${fails}"
exit 1
