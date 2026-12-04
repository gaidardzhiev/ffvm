#!/bin/sh
#Copyright (C) 2026 Ivan Gaydardzhiev
#Licensed under the GPL-3.0-only

G='\033[0;32m'
R='\033[0;31m'
N='\033[0m'

[ ! -f ffvm ] && make
[ ! -f assembler.ff ] && { printf "assembler.ff not found\n"; exit 1; }

fprint() {
	printf "[%s] Test: %-25s Result: %b\n" "$(date '+%Y-%m-%d %H:%M:%S')" "${1}" "${2}"
}

tref=$(mktemp)
tout=$(mktemp)
./ffvm asm assembler.ff "${tref}"
printf "running assembler.ff on assembler.ff inside ffmpeg, interrupt at will, run again to resume\n"
start=$(date +%s)
./ffvm run "${@}" -c selfhost.state -i assembler.ff -t "${tout}" assembler.ff
rc="${?}"
[ "${rc}" -eq 2 ] && {
	printf "stopped, state saved in selfhost.state\n"
	rm -f "${tref}" "${tout}"
	exit 2
}
[ "${rc}" -ne 0 ] && {
	fprint "Selfhost Own Source" "${R}FAILED${N}"
	rm -f "${tref}" "${tout}"
	exit 1
}
end=$(date +%s)
cmp -s "${tref}" "${tout}"
rc="${?}"
rm -f "${tref}" "${tout}"
[ "${rc}" -eq 0 ] && {
	fprint "Selfhost Own Source" "${G}PASSED${N}"
	printf "done in %d seconds\n" "$((end - start))"
	exit 0
} || {
	fprint "Selfhost Own Source" "${R}FAILED${N}"
	exit 1
}
