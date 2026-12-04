/*
 * Copyright (C) 2026 Ivan Gaydardzhiev
 * Licensed under the GPL-3.0-only
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <sys/wait.h>

#define W 256
#define H 256
#define N (W*H)
#define FB (N*2)
#define CROW 128
#define DROW 2
#define STR 255
#define IPX 32
#define SPX 33
#define FLX 35
#define OUTX 40
#define INB 0
#define OUTB 7650
#define INLEN 15809
#define OUTLEN 15808
#define NCODE (64*STR)
#define NDATA (62*STR)
#define SRCCAP (1<<16)
#define NIT 16384
#define NLB 512
#define MAXK 32
#define LIMG 2000000
#define LIMN 200000000
#define GCAP (1<<18)

#define OP(n) "eq(ld(2)," #n ")"
#define T0 "*eq(X,ld(4))"
#define T1 "*eq(X,ld(4)-1)"
#define T2 "*eq(X,ld(4)-2)"

typedef struct {
	uint16_t v[N];
} fr;

typedef struct {
	const char *nm;
	char c;
	int op;
	int arg;
} ins;

typedef struct {
	int k;
	int lb;
	int num;
} itm;

typedef struct {
	const char *c;
	const char *v;
} arm;

typedef struct {
	int mn;
	int k;
	int j;
	long cap;
	int fps;
	const char *src;
	const char *in;
	const char *out;
	const char *tr;
	const char *ck;
	const char *arg;
} opt;

static const ins tab[] = {
	{"halt", 'h', 0, 0}, {"push", 'p', 1, 1}, {"pop", 'o', 2, 0},
	{"dup", 'u', 3, 0}, {"swap", 's', 4, 0},
	{"add", '+', 5, 0}, {"sub", '-', 6, 0}, {"mul", '*', 7, 0}, {"div", '/', 8, 0},
	{"jmp", 'j', 16, 2}, {"jz", 'z', 17, 2}, {"jnz", 'n', 18, 2}, {"emit", 'e', 19, 0},
	{"eq", '=', 20, 0}, {"lt", '<', 21, 0}, {"gt", '>', 22, 0},
	{"load", 'l', 32, 1}, {"store", 't', 33, 1}, {"loadx", 'x', 34, 0}, {"storex", 'y', 35, 0},
	{"loadr", 'r', 48, 1}, {"storer", 'w', 49, 1},
	{"probe", 0, 56, 0},
};

static const int wide[] = {1, 16, 17, 18, 32, 33, 48, 49};
static const int inc[] = {1, 3, 32, 48};
static const int dec[] = {2, 5, 6, 7, 8, 17, 18, 19, 20, 21, 22, 33, 49};

static itm im[NIT];
static int nim;
static char lbn[NLB][32];
static int nlb;
static char td[256];
static char tf[300];
static char xe[GCAP];
static char xs[GCAP];
static char pe[16][8192];

static int has(const int *a, int n, int v) {
	for (int i = 0; i < n; i++)
		if (a[i] == v) return 1;
	return 0;
}

static int ws(char c) {
	return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

static int isnum(const char *s) {
	if (!s[0]) return 0;
	for (int i = 0; s[i]; i++)
		if (s[i] < '0' || s[i] > '9') return 0;
	return 1;
}

static int fndc(char c) {
	for (int i = 0; i < (int)(sizeof(tab)/sizeof(tab[0])); i++)
		if (tab[i].c && tab[i].c == c) return i;
	return -1;
}

static int fndn(const char *s) {
	for (int i = 0; i < (int)(sizeof(tab)/sizeof(tab[0])); i++)
		if (strcmp(tab[i].nm, s) == 0) return i;
	return -1;
}

static int fndo(int op) {
	for (int i = 0; i < (int)(sizeof(tab)/sizeof(tab[0])); i++)
		if (tab[i].op == op) return i;
	return -1;
}

static int add(int k, int lb, int num) {
	if (nim >= NIT) {
		fprintf(stderr, "program too long\n");
		return -1;
	}
	im[nim].k = k;
	im[nim].lb = lb;
	im[nim].num = num;
	nim++;
	return 0;
}

static int lid(const char *s) {
	for (int i = 0; i < nlb; i++)
		if (strcmp(lbn[i], s) == 0) return i;
	if (nlb >= NLB) return -1;
	strncpy(lbn[nlb], s, 31);
	lbn[nlb][31] = 0;
	return nlb++;
}

static int pcom(const char *s) {
	nim = 0;
	nlb = 26;
	for (int i = 0; i < 26; i++) {
		lbn[i][0] = 'A'+i;
		lbn[i][1] = 0;
	}
	int i = 0;
	while (s[i]) {
		char c = s[i++];
		if (ws(c)) continue;
		if (c == ':') {
			if (s[i] >= 'A' && s[i] <= 'Z') {
				if (add(-1, s[i]-'A', 0) < 0) return -1;
				i++;
			}
			continue;
		}
		int k = fndc(c);
		if (k < 0) {
			fprintf(stderr, "bad char: %c\n", c);
			return -1;
		}
		int r;
		if (tab[k].arg == 1) {
			int v = 0;
			while (s[i] >= '0' && s[i] <= '9') v = v*10 + (s[i++]-'0');
			r = add(k, -1, v);
		} else if (tab[k].arg == 2) {
			if (s[i] >= 'A' && s[i] <= 'Z') r = add(k, s[i++]-'A', 0);
			else r = add(k, -1, 0);
		} else r = add(k, -1, 0);
		if (r < 0) return -1;
	}
	return 0;
}

static int pmn(char *s) {
	nim = 0;
	nlb = 0;
	for (char *p = s; *p; p++) {
		if (*p == ';')
			while (*p && *p != '\n') *p++ = ' ';
		if (!*p) break;
		if (*p == '\n' || *p == '\r') *p = ',';
	}
	for (char *t = strtok(s, ","); t; t = strtok(NULL, ",")) {
		while (*t == ' ' || *t == '\t') t++;
		size_t n = strlen(t);
		while (n && (t[n-1] == ' ' || t[n-1] == '\t')) t[--n] = 0;
		if (!n) continue;
		char *c = strchr(t, ':');
		const char *ov = "";
		if (c) {
			*c = 0;
			ov = c+1;
		}
		if (c && !*ov) {
			int id = lid(t);
			if (id < 0 || add(-1, id, 0) < 0) return -1;
			continue;
		}
		int k = fndn(t);
		if (k < 0) {
			fprintf(stderr, "unknown: %s\n", t);
			return -1;
		}
		int r;
		if (tab[k].arg == 1) {
			if (!*ov) {
				fprintf(stderr, "missing operand: %s\n", t);
				return -1;
			}
			r = add(k, -1, atoi(ov));
		} else if (tab[k].arg == 2) {
			if (!*ov) {
				fprintf(stderr, "missing operand: %s\n", t);
				return -1;
			}
			if (isnum(ov)) r = add(k, -1, atoi(ov));
			else {
				int id = lid(ov);
				if (id < 0) return -1;
				r = add(k, id, 0);
			}
		} else r = add(k, -1, 0);
		if (r < 0) return -1;
	}
	return 0;
}

static int lnk(uint16_t *code) {
	static int adr[NLB];
	for (int i = 0; i < NLB; i++) adr[i] = -1;
	int pc = 0;
	for (int i = 0; i < nim; i++) {
		if (im[i].k < 0) adr[im[i].lb] = pc;
		else pc += 1 + (tab[im[i].k].arg != 0);
	}
	if (pc > NCODE) {
		fprintf(stderr, "program too long: %d > %d\n", pc, NCODE);
		return -1;
	}
	pc = 0;
	for (int i = 0; i < nim; i++) {
		if (im[i].k < 0) continue;
		const ins *t = &tab[im[i].k];
		code[pc++] = (uint16_t)t->op;
		if (!t->arg) continue;
		int v = im[i].num;
		if (t->arg == 2 && im[i].lb >= 0) {
			v = adr[im[i].lb];
			if (v < 0) {
				fprintf(stderr, "undefined label: %s\n", lbn[im[i].lb]);
				return -1;
			}
		}
		code[pc++] = (uint16_t)v;
	}
	return pc;
}

static int asmb(const opt *o, char *src, uint16_t *code) {
	int r = o->mn ? pmn(src) : pcom(src);
	if (r < 0) return -1;
	return lnk(code);
}

static void lst(const uint16_t *code, int n) {
	for (int a = 0; a < n; a++) {
		int k = fndo(code[a]);
		if (k < 0) {
			printf("%5d  .word %d\n", a, code[a]);
			continue;
		}
		if (tab[k].arg && a+1 < n) {
			printf("%5d  %-6s %d\n", a, tab[k].nm, code[a+1]);
			a++;
		} else printf("%5d  %s\n", a, tab[k].nm);
	}
}

static int ccom(void) {
	int nl = 0;
	for (int i = 0; i < nim; i++) {
		if (im[i].k < 0) {
			if (im[i].lb > 25) {
				fprintf(stderr, "more than 26 labels\n");
				return -1;
			}
			if (nl) putchar('\n');
			printf(":%c", 'A'+im[i].lb);
			nl = 0;
			continue;
		}
		const ins *t = &tab[im[i].k];
		if (!t->c) {
			fprintf(stderr, "no compact spelling: %s\n", t->nm);
			return -1;
		}
		putchar(t->c);
		if (t->arg == 1) printf("%d", im[i].num);
		else if (t->arg == 2) {
			if (im[i].lb < 0 || im[i].lb > 25) {
				fprintf(stderr, "numeric jump target has no compact spelling\n");
				return -1;
			}
			putchar('A'+im[i].lb);
		}
		if (t->arg == 2 || t->op == 0) {
			putchar('\n');
			nl = 0;
		} else nl = 1;
	}
	if (nl) putchar('\n');
	return 0;
}

static int rdfile(const char *p, char *buf, int cap) {
	FILE *f = fopen(p, "rb");
	if (!f) {
		perror(p);
		return -1;
	}
	int n = (int)fread(buf, 1, cap, f);
	fclose(f);
	buf[n] = 0;
	return n;
}

static void tob(const fr *f, uint8_t *b) {
	for (int i = 0; i < N; i++) {
		b[2*i] = (uint8_t)(f->v[i] >> 8);
		b[2*i+1] = (uint8_t)(f->v[i] & 0xff);
	}
}

static void fromb(fr *f, const uint8_t *b) {
	for (int i = 0; i < N; i++) f->v[i] = (uint16_t)((b[2*i] << 8) | b[2*i+1]);
}

static int wpgm(const char *p, const fr *f, long st) {
	static uint8_t b[FB];
	FILE *fp = fopen(p, "wb");
	if (!fp) {
		perror(p);
		return -1;
	}
	fprintf(fp, "P5\n# ffvm steps %ld\n%d %d\n65535\n", st, W, H);
	tob(f, b);
	int r = fwrite(b, 1, FB, fp) == FB ? 0 : -1;
	if (fclose(fp) != 0) r = -1;
	return r;
}

static int rpgm(const char *p, fr *f, long *st) {
	static uint8_t b[FB];
	FILE *fp = fopen(p, "rb");
	if (!fp) return -1;
	char ln[128];
	int w, h, mv;
	long s = 0;
	if (!fgets(ln, sizeof(ln), fp) || strncmp(ln, "P5", 2) != 0) {
		fclose(fp);
		return -1;
	}
	do {
		if (!fgets(ln, sizeof(ln), fp)) {
			fclose(fp);
			return -1;
		}
		if (ln[0] == '#') sscanf(ln, "# ffvm steps %ld", &s);
	} while (ln[0] == '#');
	if (sscanf(ln, "%d %d", &w, &h) != 2 || w != W || h != H) {
		fclose(fp);
		return -1;
	}
	if (!fgets(ln, sizeof(ln), fp) || sscanf(ln, "%d", &mv) != 1 || fread(b, 1, FB, fp) != FB) {
		fclose(fp);
		return -1;
	}
	fclose(fp);
	fromb(f, b);
	if (st) *st = s;
	return 0;
}

static uint16_t *cp(fr *f, int a) {
	return &f->v[(CROW + a/STR)*W + a%STR];
}

static uint16_t *dp(fr *f, int a) {
	return &f->v[(DROW + a/STR)*W + a%STR];
}

static int lm(const fr *f, int x, int y) {
	if (x < 0) x = 0;
	if (x > 254) x = 254;
	if (y < 0) y = 0;
	if (y > 254) y = 254;
	return f->v[y*W + x];
}

static int halted(const fr *f) {
	return f->v[FLX] & 1;
}

static void mstep(fr *f) {
	int ip = f->v[IPX];
	int sp = f->v[SPX];
	int fl = f->v[FLX];
	int op = lm(f, ip%STR, CROW + ip/STR);
	int ar = lm(f, (ip+1)%STR, CROW + (ip+1)/STR);
	int tp = lm(f, sp-1, 1);
	int sc = lm(f, sp-2, 1);
	int nip = (ip + (has(wide, 8, op) ? 2 : 1)) & 0xffff;
	int nsp = sp;
	int nfl = fl;
	int nout = f->v[OUTX];
	int x1 = -1, v1 = 0, x2 = -1, v2 = 0;
	int da = -1, dv = 0;
	if (op == 16) nip = ar;
	else if (op == 17) nip = tp == 0 ? ar : (ip+2) & 0xffff;
	else if (op == 18) nip = tp == 0 ? (ip+2) & 0xffff : ar;
	else if (op == 0) nip = ip;
	if (has(inc, 4, op)) nsp = sp+1;
	else if (op == 35) nsp = sp-2;
	else if (has(dec, 13, op)) nsp = sp-1;
	if (op == 0) nfl = fl | 1;
	else if (op == 8 && tp == 0) nfl = fl | 2;
	if (op == 19 || op == 56) nout = tp;
	if (op == 32) {
		x1 = sp;
		v1 = lm(f, ar%STR, 2 + ar/STR);
	} else if (op == 48) {
		x1 = sp;
		v1 = lm(f, ar, 0);
	} else if (op == 1) {
		x1 = sp;
		v1 = ar;
	} else if (op == 3) {
		x1 = sp;
		v1 = tp;
	} else if (op == 34) {
		x1 = sp-1;
		v1 = lm(f, tp%STR, 2 + tp/STR);
	} else if (op == 4) {
		x1 = sp-1;
		v1 = sc;
		x2 = sp-2;
		v2 = tp;
	} else if (op >= 5 && op <= 8) {
		x1 = sp-2;
		if (op == 5) v1 = (sc+tp) & 0xffff;
		else if (op == 6) v1 = (sc-tp+65536) & 0xffff;
		else if (op == 7) v1 = (int)(((long)sc*tp) & 0xffff);
		else v1 = tp == 0 ? 0 : sc/tp;
	} else if (op >= 20 && op <= 22) {
		x1 = sp-2;
		v1 = op == 20 ? sc == tp : op == 21 ? sc < tp : sc > tp;
	}
	if (op == 33) {
		da = ar;
		dv = tp;
	} else if (op == 35) {
		da = tp;
		dv = sc;
	}
	if (x1 >= 0 && x1 < W) f->v[W + x1] = (uint16_t)v1;
	if (x2 >= 0 && x2 < W) f->v[W + x2] = (uint16_t)v2;
	if (da >= 0 && da < NDATA) *dp(f, da) = (uint16_t)dv;
	f->v[IPX] = (uint16_t)nip;
	f->v[SPX] = (uint16_t)nsp;
	f->v[FLX] = (uint16_t)nfl;
	f->v[OUTX] = (uint16_t)nout;
	if (op == 49 && ar < W) f->v[ar] = (uint16_t)tp;
}

static int same(const fr *a, const fr *b) {
	for (int y = 0; y < 192; y++)
		for (int x = 0; x < STR; x++)
			if (a->v[y*W + x] != b->v[y*W + x]) return 0;
	return 1;
}

static void cat(char *d, size_t cap, const char *s) {
	strncat(d, s, cap - strlen(d) - 1);
}

static void any(char *d, size_t cap, const int *a, int n) {
	char t[32];
	d[0] = 0;
	for (int i = 0; i < n; i++) {
		if (i < n-1) cat(d, cap, "max(");
		snprintf(t, sizeof(t), "eq(ld(2),%d)", a[i]);
		cat(d, cap, t);
		if (i < n-1) cat(d, cap, ",");
	}
	for (int i = 0; i < n-1; i++) cat(d, cap, ")");
}

static void chn(char *d, size_t cap, const arm *a, int n, const char *z) {
	d[0] = 0;
	for (int i = 0; i < n; i++) {
		cat(d, cap, "if(");
		cat(d, cap, a[i].c);
		cat(d, cap, ",");
		cat(d, cap, a[i].v);
		cat(d, cap, ",");
	}
	cat(d, cap, z);
	for (int i = 0; i < n; i++) cat(d, cap, ")");
}

static void gen(void) {
	static char ci[1024], cd[1024], cw[1024];
	any(ci, sizeof(ci), inc, 4);
	any(cd, sizeof(cd), dec, 13);
	any(cw, sizeof(cw), wide, 8);
	char wd[1200];
	snprintf(wd, sizeof(wd), "st(8,if(%s,2,1))", cw);
	static const char *pro[7] = {
		"st(1,lum(32,0))",
		"st(2,lum(mod(ld(1),255),128+trunc(ld(1)/255)))",
		"st(3,lum(mod(ld(1)+1,255),128+trunc((ld(1)+1)/255)))",
		"st(4,lum(33,0))",
		"st(5,lum(35,0))",
		"st(6,lum(ld(4)-1,1))",
		"st(7,lum(ld(4)-2,1))",
	};
	pe[0][0] = 0;
	for (int i = 0; i < 7; i++) {
		cat(pe[0], sizeof(pe[0]), pro[i]);
		cat(pe[0], sizeof(pe[0]), "+");
	}
	cat(pe[0], sizeof(pe[0]), wd);
	snprintf(pe[1], sizeof(pe[1]), "%s+%s", pro[0], pro[1]);
	snprintf(pe[2], sizeof(pe[2]), "%s+%s+%s+%s", pro[2], pro[3], pro[5], pro[6]);
	arm ip[] = {
		{OP(16), "ld(3)"},
		{OP(17), "if(eq(ld(6),0),ld(3),ld(1)+2)"},
		{OP(18), "if(eq(ld(6),0),ld(1)+2,ld(3))"},
		{OP(0), "ld(1)"},
	};
	chn(pe[3], sizeof(pe[3]), ip, 4, "mod(ld(1)+ld(8),65536)");
	char sz[1400];
	snprintf(sz, sizeof(sz), "if(%s,ld(4)-1,ld(4))", cd);
	arm sp[] = {
		{ci, "ld(4)+1"},
		{OP(35), "ld(4)-2"},
	};
	chn(pe[4], sizeof(pe[4]), sp, 2, sz);
	arm fl[] = {
		{OP(0), "bitor(ld(5),1)"},
		{OP(8) "*eq(ld(6),0)", "bitor(ld(5),2)"},
	};
	chn(pe[5], sizeof(pe[5]), fl, 2, "ld(5)");
	snprintf(pe[6], sizeof(pe[6]), "if(max(%s,%s),ld(6),lum(40,0))", OP(19), OP(56));
	arm r0[] = {
		{OP(49) "*eq(X,ld(3))", "ld(6)"},
		{"eq(X,32)", pe[3]},
		{"eq(X,33)", pe[4]},
		{"eq(X,35)", pe[5]},
		{"eq(X,40)", pe[6]},
	};
	chn(pe[7], sizeof(pe[7]), r0, 5, "lum(X,Y)");
	arm r1[] = {
		{OP(32) T0, "lum(mod(ld(3),255),2+trunc(ld(3)/255))"},
		{OP(48) T0, "lum(ld(3),0)"},
		{OP(1) T0, "ld(3)"},
		{OP(3) T0, "ld(6)"},
		{OP(34) T1, "lum(mod(ld(6),255),2+trunc(ld(6)/255))"},
		{OP(4) T1, "ld(7)"},
		{OP(4) T2, "ld(6)"},
		{OP(5) T2, "mod(ld(7)+ld(6),65536)"},
		{OP(6) T2, "mod(ld(7)-ld(6)+65536,65536)"},
		{OP(7) T2, "mod(ld(7)*ld(6),65536)"},
		{OP(8) T2, "if(eq(ld(6),0),0,trunc(ld(7)/ld(6)))"},
		{OP(20) T2, "eq(ld(7),ld(6))"},
		{OP(21) T2, "lt(ld(7),ld(6))"},
		{OP(22) T2, "gt(ld(7),ld(6))"},
	};
	chn(pe[8], sizeof(pe[8]), r1, 14, "lum(X,1)");
	arm st[] = {
		{OP(33) "*lt(X,255)*eq(((Y-2)*255+X),ld(3))", "ld(6)"},
		{OP(35) "*lt(X,255)*eq(((Y-2)*255+X),ld(6))", "ld(7)"},
	};
	chn(pe[9], sizeof(pe[9]), st, 2, "lum(X,Y)");
	snprintf(pe[10], sizeof(pe[10]), "0*(%s)+if(max(%s,%s),0*(%s)+%s,lum(X,Y))", pe[1], OP(33), OP(35), pe[2], pe[9]);
	snprintf(pe[11], sizeof(pe[11]), "0*(%s)+if(eq(Y,0),%s,%s)", pe[0], pe[7], pe[8]);
	snprintf(xe, sizeof(xe), "if(gt(Y,63),lum(X,Y),if(gt(Y,1),%s,%s))", pe[10], pe[11]);
	size_t j = 0;
	for (size_t i = 0; xe[i] && j+2 < sizeof(xs); i++) {
		if (xe[i] == ',') xs[j++] = '\\';
		xs[j++] = xe[i];
	}
	xs[j] = 0;
}

static void gra(void) {
	static const char *nm[12] = {
		"prologue rows 0-1: ip op arg sp fl top second width",
		"prologue data rows: ip op",
		"prologue data rows, only when op is a store: arg sp top second",
		"new ip",
		"new sp",
		"new flags",
		"new out cell",
		"row 0 registers",
		"row 1 stack",
		"rows 2-63 data store",
		"rows 2-63 whole",
		"rows 0-1 whole",
	};
	gen();
	for (int i = 0; i < 12; i++) printf("# %s\n%s\n\n", nm[i], pe[i]);
	printf("# whole expression, %zu bytes\n%s\n", strlen(xe), xe);
}

static void bfc(char *d, size_t cap, int k) {
	char t[64];
	d[0] = 0;
	for (int i = 1; i <= k; i++) {
		if (i == 1) cat(d, cap, "[0:v]");
		else {
			snprintf(t, sizeof(t), "[c%d]", i-1);
			cat(d, cap, t);
		}
		cat(d, cap, "geq=lum='");
		cat(d, cap, xs);
		cat(d, cap, "'");
		if (k == 1) cat(d, cap, "[o]");
		else {
			snprintf(t, sizeof(t), "[a%d]", i);
			cat(d, cap, t);
		}
		cat(d, cap, ";");
		if (k > 1 && i < k) {
			snprintf(t, sizeof(t), "[a%d]split[b%d][c%d];", i, i, i);
			cat(d, cap, t);
		}
	}
	if (k == 1) {
		d[strlen(d)-1] = 0;
		return;
	}
	for (int i = 1; i < k; i++) {
		snprintf(t, sizeof(t), "[b%d]", i);
		cat(d, cap, t);
	}
	snprintf(t, sizeof(t), "[a%d]concat=n=%d:v=1:a=0[o]", k, k);
	cat(d, cap, t);
}

static pid_t spawn(char *const *av, int *w, int *r) {
	int pi[2], po[2];
	if (w && pipe(pi) < 0) return -1;
	if (r && pipe(po) < 0) return -1;
	pid_t p = fork();
	if (p < 0) return -1;
	if (p == 0) {
		if (w) {
			dup2(pi[0], 0);
			close(pi[0]);
			close(pi[1]);
		}
		if (r) {
			dup2(po[1], 1);
			close(po[0]);
			close(po[1]);
		}
		execvp(av[0], av);
		_exit(127);
	}
	if (w) {
		close(pi[0]);
		fcntl(pi[1], F_SETFD, FD_CLOEXEC);
		*w = pi[1];
	}
	if (r) {
		close(po[1]);
		fcntl(po[0], F_SETFD, FD_CLOEXEC);
		*r = po[0];
	}
	return p;
}

static int rall(int fd, void *b, size_t n) {
	size_t g = 0;
	while (g < n) {
		ssize_t r = read(fd, (char *)b + g, n - g);
		if (r <= 0) return -1;
		g += (size_t)r;
	}
	return 0;
}

static int wall(int fd, const void *b, size_t n) {
	size_t g = 0;
	while (g < n) {
		ssize_t r = write(fd, (const char *)b + g, n - g);
		if (r <= 0) return -1;
		g += (size_t)r;
	}
	return 0;
}

static int reap(pid_t p) {
	int st = 0;
	waitpid(p, &st, 0);
	return WIFEXITED(st) && WEXITSTATUS(st) == 0 ? 0 : -1;
}

static void cln(void) {
	if (tf[0]) unlink(tf);
	if (td[0]) rmdir(td);
}

static void onint(int s) {
	(void)s;
	cln();
	_exit(130);
}

static int mktmp(void) {
	const char *t = getenv("TMPDIR");
	snprintf(td, sizeof(td), "%s/ffvmXXXXXX", t && *t ? t : "/tmp");
	if (!mkdtemp(td)) {
		perror(td);
		td[0] = 0;
		return -1;
	}
	snprintf(tf, sizeof(tf), "%s/in.raw", td);
	atexit(cln);
	signal(SIGINT, onint);
	signal(SIGTERM, onint);
	signal(SIGPIPE, SIG_IGN);
	return 0;
}

static int bat(const opt *o, const fr *cur, fr *out, int k) {
	static uint8_t b[FB];
	static char fc[GCAP*4];
	tob(cur, b);
	FILE *fp = fopen(tf, "wb");
	if (!fp) {
		perror(tf);
		return -1;
	}
	if (fwrite(b, 1, FB, fp) != FB || fclose(fp) != 0) {
		perror(tf);
		return -1;
	}
	bfc(fc, sizeof(fc), k);
	if (strlen(fc) > 120000) {
		fprintf(stderr, "filter too long, lower -k\n");
		return -1;
	}
	char js[16];
	snprintf(js, sizeof(js), "%d", o->j);
	char *av[32];
	int n = 0;
	av[n++] = "ffmpeg";
	av[n++] = "-y";
	av[n++] = "-hide_banner";
	av[n++] = "-loglevel";
	av[n++] = "error";
	if (o->j > 0) {
		av[n++] = "-filter_threads";
		av[n++] = js;
	}
	av[n++] = "-f";
	av[n++] = "rawvideo";
	av[n++] = "-pixel_format";
	av[n++] = "gray16be";
	av[n++] = "-video_size";
	av[n++] = "256x256";
	av[n++] = "-i";
	av[n++] = tf;
	av[n++] = "-filter_complex";
	av[n++] = fc;
	av[n++] = "-map";
	av[n++] = "[o]";
	av[n++] = "-fps_mode";
	av[n++] = "passthrough";
	av[n++] = "-f";
	av[n++] = "rawvideo";
	av[n++] = "-pix_fmt";
	av[n++] = "gray16be";
	av[n++] = "pipe:1";
	av[n] = NULL;
	int rd;
	pid_t p = spawn(av, NULL, &rd);
	if (p < 0) {
		perror("spawn");
		return -1;
	}
	int bad = 0;
	for (int i = 0; i < k; i++) {
		if (rall(rd, b, FB) < 0) {
			bad = 1;
			break;
		}
		fromb(&out[i], b);
	}
	close(rd);
	if (reap(p) < 0 || bad) {
		fprintf(stderr, "ffmpeg failed\n");
		return -1;
	}
	return 0;
}

static pid_t sp;
static int sw = -1;
static int sr = -1;

static int sopen(const opt *o) {
	static char ge[GCAP+64];
	char js[16];
	snprintf(js, sizeof(js), "%d", o->j);
	snprintf(ge, sizeof(ge), "geq=lum='%s'", xs);
	char *av[32];
	int n = 0;
	av[n++] = "ffmpeg";
	av[n++] = "-y";
	av[n++] = "-hide_banner";
	av[n++] = "-loglevel";
	av[n++] = "error";
	if (o->j > 0) {
		av[n++] = "-filter_threads";
		av[n++] = js;
	}
	av[n++] = "-f";
	av[n++] = "rawvideo";
	av[n++] = "-pixel_format";
	av[n++] = "gray16be";
	av[n++] = "-video_size";
	av[n++] = "256x256";
	av[n++] = "-i";
	av[n++] = "pipe:0";
	av[n++] = "-vf";
	av[n++] = ge;
	av[n++] = "-fps_mode";
	av[n++] = "passthrough";
	av[n++] = "-threads";
	av[n++] = "1";
	av[n++] = "-f";
	av[n++] = "rawvideo";
	av[n++] = "-pix_fmt";
	av[n++] = "gray16be";
	av[n++] = "pipe:1";
	av[n] = NULL;
	sp = spawn(av, &sw, &sr);
	return sp < 0 ? -1 : 0;
}

static int sstep(const fr *cur, fr *out) {
	static uint8_t b[FB];
	tob(cur, b);
	if (wall(sw, b, FB) < 0) return -1;
	struct pollfd pf = {sr, POLLIN, 0};
	if (poll(&pf, 1, 60000) <= 0) {
		fprintf(stderr, "ffmpeg did not answer, it may be buffering frames, try -k 16\n");
		kill(sp, SIGKILL);
		return -1;
	}
	if (rall(sr, b, FB) < 0) return -1;
	fromb(out, b);
	return 0;
}

static void sclose(void) {
	if (sw < 0) return;
	close(sw);
	close(sr);
	sw = sr = -1;
	reap(sp);
}

static int rec(const char *path, int fps, int *w, pid_t *pid) {
	char fs[16];
	snprintf(fs, sizeof(fs), "%d", fps);
	char *av[] = {"ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-f", "rawvideo",
		"-pixel_format", "gray16be", "-video_size", "256x256", "-framerate", fs, "-i", "pipe:0",
		"-c:v", "ffv1", "-level", "3", "-pix_fmt", "gray16le", (char *)path, NULL};
	*pid = spawn(av, w, NULL);
	return *pid < 0 ? -1 : 0;
}

static int wfr(int fd, const fr *f) {
	static uint8_t b[FB];
	tob(f, b);
	return wall(fd, b, FB);
}

static int ckw(const char *p, const fr *f, long st) {
	char t[300];
	snprintf(t, sizeof(t), "%s.tmp", p);
	if (wpgm(t, f, st) < 0) return -1;
	return rename(t, p);
}

static int ldfr(const opt *o, fr *f, const uint16_t *code, int n) {
	static char tape[SRCCAP];
	memset(f, 0, sizeof(*f));
	for (int a = 0; a < n; a++) *cp(f, a) = code[a];
	if (o->in) {
		int tl = rdfile(o->in, tape, SRCCAP-1);
		if (tl < 0) return -1;
		if (tl >= OUTB) {
			fprintf(stderr, "input too long: %d >= %d\n", tl, OUTB);
			return -1;
		}
		for (int k = 0; k < tl; k++) *dp(f, INB + k) = (uint16_t)(unsigned char)tape[k];
		*dp(f, INLEN) = (uint16_t)tl;
	}
	return 0;
}

static int adv(const opt *o, fr *cur, fr *bf, int k, int nat) {
	int n = 0;
	if (nat) {
		for (int i = 0; i < k; i++) {
			mstep(cur);
			if (o->tr) bf[i] = *cur;
			n++;
			if (halted(cur)) break;
		}
		return n;
	}
	if (o->k == 0) {
		if (sstep(cur, &bf[0]) < 0) return -1;
		*cur = bf[0];
		return 1;
	}
	if (bat(o, cur, bf, k) < 0) return -1;
	for (n = 1; n < k && !halted(&bf[n-1]); n++);
	*cur = bf[n-1];
	return n;
}

static int go(const opt *o, int nat) {
	static fr cur;
	static fr bf[MAXK];
	static char src[SRCCAP];
	static uint16_t code[NCODE];
	long steps = 0;
	long lim = o->cap ? o->cap : (nat ? LIMN : LIMG);
	if (o->ck && rpgm(o->ck, &cur, &steps) == 0) fprintf(stderr, "resumed at step %ld\n", steps);
	else {
		steps = 0;
		if (o->src ? snprintf(src, SRCCAP, "%s", o->src) < 0 : rdfile(o->arg, src, SRCCAP-1) < 0) return 1;
		int n = asmb(o, src, code);
		if (n < 0) return 1;
		if (ldfr(o, &cur, code, n) < 0) return 1;
	}
	if (!nat && o->k > 0 && mktmp() < 0) return 1;
	if (!nat && o->k == 0 && sopen(o) < 0) {
		fprintf(stderr, "cannot start ffmpeg\n");
		return 1;
	}
	int rw = -1;
	pid_t rp = -1;
	if (o->tr) {
		if (rec(o->tr, o->fps, &rw, &rp) < 0 || wfr(rw, &cur) < 0) {
			fprintf(stderr, "cannot record\n");
			return 1;
		}
	}
	long t0 = steps;
	while (!halted(&cur) && steps - t0 < lim) {
		long m = lim - (steps - t0);
		int n;
		if (nat && !o->tr) {
			if (m > 4096) m = 4096;
			n = 0;
			while (n < m) {
				mstep(&cur);
				n++;
				if (halted(&cur)) break;
			}
		} else {
			int kk = nat || o->k == 0 ? 1 : o->k;
			if (kk > MAXK) kk = MAXK;
			if (kk > m) kk = (int)m;
			n = adv(o, &cur, bf, kk, nat);
			if (n < 0) return 1;
		}
		if (rw >= 0)
			for (int i = 0; i < n; i++)
				if (wfr(rw, &bf[i]) < 0) {
					fprintf(stderr, "cannot record\n");
					return 1;
				}
		long pv = steps;
		steps += n;
		if (steps/1000 != pv/1000 && !nat) fprintf(stderr, "step %ld\n", (steps/1000)*1000);
		if (o->ck && !halted(&cur) && steps/1000 != pv/1000 && ckw(o->ck, &cur, steps) < 0) fprintf(stderr, "checkpoint failed\n");
	}
	sclose();
	if (rw >= 0) {
		close(rw);
		if (reap(rp) < 0) fprintf(stderr, "recorder failed\n");
	}
	if (!halted(&cur)) {
		if (o->ck) {
			ckw(o->ck, &cur, steps);
			fprintf(stderr, "stopped at step %ld, state saved in %s\n", steps, o->ck);
			return 2;
		}
		fprintf(stderr, "step limit reached at %ld\n", steps);
		return 1;
	}
	if (o->ck) remove(o->ck);
	int ol = *dp(&cur, OUTLEN);
	if (ol > INLEN - OUTB) ol = INLEN - OUTB;
	if (o->out) {
		FILE *of = strcmp(o->out, "-") == 0 ? stdout : fopen(o->out, "wb");
		if (!of) {
			perror(o->out);
			return 1;
		}
		for (int i = 0; i < ol; i++) fputc(*dp(&cur, OUTB + i) & 0xff, of);
		if (of != stdout) fclose(of);
		else fflush(stdout);
	} else printf("result: %d\n", cur.v[OUTX]);
	fprintf(stderr, "halted after %ld steps, tape %d bytes, flags %d\n", steps, ol, cur.v[FLX]);
	return 0;
}

static int view(const char *in, const char *out, int fps) {
	static const char *pre = "0*(st(0,r(X,Y))+st(1,r(32,0))+st(2,mod(ld(1),255))+st(3,128+trunc(ld(1)/255))+st(4,r(33,0)-1))";
	static const char *bas = "if(gt(ld(0),0),29491+36044*log(1+ld(0))/log(65536),0)";
	static const char *hl[3] = {"49151*eq(X,ld(2))*eq(Y,ld(3))", "49151*eq(X,ld(4))*eq(Y,1)", "0"};
	static const char *wt[3] = {"1,0.25,0.35,0.8,0.1", "0.7,1,0.6,0.8,0.1", "0.05,0.3,1,0.8,0.1"};
	char ch[3][1024];
	for (int i = 0; i < 3; i++) {
		float w[5];
		sscanf(wt[i], "%f,%f,%f,%f,%f", &w[0], &w[1], &w[2], &w[3], &w[4]);
		snprintf(ch[i], sizeof(ch[i]), "min(65535,%s+%s*if(lt(Y,1),%g,if(lt(Y,2),%g,if(lt(Y,128),%g,if(lt(Y,192),%g,%g))))+%s)",
			pre, bas, w[0], w[1], w[2], w[3], w[4], hl[i]);
	}
	char vf[4096];
	snprintf(vf, sizeof(vf), "[0:v]setpts=N/(%d*TB),format=gbrp16le,geq=r='%s':g='%s':b='%s',split=3[x][y][z];"
		"[x]crop=256:2:0:0[a];[y]crop=256:4:0:128[b];[z]crop=256:62:0:2[c];"
		"[a][b][c]vstack=inputs=3,scale=1280:340:flags=neighbor,format=yuv420p[v]", fps, ch[0], ch[1], ch[2]);
	char fs[16];
	snprintf(fs, sizeof(fs), "%d", fps);
	char *av[] = {"ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", (char *)in,
		"-filter_complex", vf, "-map", "[v]", "-r", fs, "-c:v", "libx264", "-crf", "14", "-preset", "veryfast", "-pix_fmt", "yuv420p", (char *)out, NULL};
	pid_t p = spawn(av, NULL, NULL);
	if (p < 0) return 1;
	return reap(p) < 0 ? 1 : 0;
}

static int ver(const char *in) {
	static fr a, b;
	static uint8_t bb[FB];
	char *av[] = {"ffmpeg", "-hide_banner", "-loglevel", "error", "-i", (char *)in,
		"-f", "rawvideo", "-pix_fmt", "gray16be", "pipe:1", NULL};
	int rd;
	pid_t p = spawn(av, NULL, &rd);
	if (p < 0) return 1;
	long n = 0, bad = 0;
	int first = 1;
	while (rall(rd, bb, FB) == 0) {
		fromb(&b, bb);
		if (!first) {
			fr t = a;
			mstep(&t);
			if (!same(&t, &b)) {
				if (bad < 5) fprintf(stderr, "frame %ld does not follow from frame %ld\n", n, n-1);
				bad++;
			}
		}
		first = 0;
		a = b;
		n++;
	}
	close(rd);
	reap(p);
	printf("%ld frames, %ld transitions checked, %ld mismatches, last frame %s\n", n, n > 0 ? n-1 : 0, bad, halted(&a) ? "halted" : "not halted");
	return n > 0 && bad == 0 ? 0 : 1;
}

static void usage(void) {
	fprintf(stderr,
		"usage: ffvm run   [-m] [-e src] [-i tape] [-t tape] [-o trace.mkv] [-r fps] [-k n] [-j n] [-s n] [-c state] [prog]\n"
		"       ffvm model [-m] [-e src] [-i tape] [-t tape] [-o trace.mkv] [-r fps] [-s n] [prog]\n"
		"       ffvm asm   [-m] [-e src] [-l | -c] [prog [out]]\n"
		"       ffvm view  trace.mkv out.mp4 [fps]\n"
		"       ffvm verify trace.mkv\n"
		"       ffvm graph\n"
		"prog ending in .fm is mnemonic, anything else is compact; -e takes the source inline\n");
}

static int asmcmd(const opt *o, int lc, int ll, const char *out) {
	static char src[SRCCAP];
	static uint16_t code[NCODE];
	if (o->src ? snprintf(src, SRCCAP, "%s", o->src) < 0 : rdfile(o->arg, src, SRCCAP-1) < 0) return 1;
	int n = asmb(o, src, code);
	if (n < 0) return 1;
	if (ll) {
		lst(code, n);
		return 0;
	}
	if (lc) return ccom() < 0 ? 1 : 0;
	FILE *f = out ? fopen(out, "wb") : stdout;
	if (!f) {
		perror(out);
		return 1;
	}
	for (int i = 0; i < n; i++) {
		fputc((code[i] >> 8) & 0xff, f);
		fputc(code[i] & 0xff, f);
	}
	if (out) fclose(f);
	fprintf(stderr, "%d words, %d bytes\n", n, n*2);
	return 0;
}

int main(int argc, char **argv) {
	if (argc < 2) {
		usage();
		return 1;
	}
	const char *cmd = argv[1];
	if (strcmp(cmd, "graph") == 0) {
		gra();
		return 0;
	}
	if (strcmp(cmd, "view") == 0) {
		if (argc < 4) {
			usage();
			return 1;
		}
		return view(argv[2], argv[3], argc > 4 ? atoi(argv[4]) : 30);
	}
	if (strcmp(cmd, "verify") == 0) {
		if (argc < 3) {
			usage();
			return 1;
		}
		return ver(argv[2]);
	}
	int isrun = strcmp(cmd, "run") == 0;
	int ismod = strcmp(cmd, "model") == 0;
	int isasm = strcmp(cmd, "asm") == 0;
	if (!isrun && !ismod && !isasm) {
		usage();
		return 1;
	}
	opt o;
	memset(&o, 0, sizeof(o));
	o.k = 0;
	o.fps = 30;
	int lc = 0, ll = 0;
	const char *pos[2] = {NULL, NULL};
	int np = 0;
	for (int i = 2; i < argc; i++) {
		const char *a = argv[i];
		int hv = i+1 < argc;
		if (strcmp(a, "-m") == 0) o.mn = 1;
		else if (strcmp(a, "-l") == 0) ll = 1;
		else if (strcmp(a, "-c") == 0 && isasm) lc = 1;
		else if (strcmp(a, "-e") == 0 && hv) o.src = argv[++i];
		else if (strcmp(a, "-i") == 0 && hv) o.in = argv[++i];
		else if (strcmp(a, "-t") == 0 && hv) o.out = argv[++i];
		else if (strcmp(a, "-o") == 0 && hv) o.tr = argv[++i];
		else if (strcmp(a, "-c") == 0 && hv) o.ck = argv[++i];
		else if (strcmp(a, "-r") == 0 && hv) o.fps = atoi(argv[++i]);
		else if (strcmp(a, "-k") == 0 && hv) o.k = atoi(argv[++i]);
		else if (strcmp(a, "-j") == 0 && hv) o.j = atoi(argv[++i]);
		else if (strcmp(a, "-s") == 0 && hv) o.cap = atol(argv[++i]);
		else if (a[0] == '-' && a[1] && strcmp(a, "-") != 0) {
			usage();
			return 1;
		} else if (np < 2) pos[np++] = a;
		else {
			usage();
			return 1;
		}
	}
	if (!o.src && np < 1) {
		usage();
		return 1;
	}
	if (!o.src) {
		o.arg = pos[0];
		size_t n = strlen(o.arg);
		if (n > 3 && strcmp(o.arg + n - 3, ".fm") == 0) o.mn = 1;
	}
	if (o.k < 0) o.k = 0;
	if (o.fps < 1) o.fps = 30;
	if (isasm) return asmcmd(&o, lc, ll, o.src ? pos[0] : pos[1]);
	gen();
	return go(&o, ismod);
}
