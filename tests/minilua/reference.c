// Copyright (C) 2026 René Rebe <rene@exactco.de>
// SPDX-License-Identifier: GPL-2.0-only

#define main minilua_main
#include "minilua.c"
#undef main

static void dump_code(const Proto *p) {
    printf("function %d %d %d %d %d %d %d\n", p->numparams, !!p->is_vararg, p->nups,
           p->maxstacksize, p->sizecode, p->sizek, p->sizep);
    for (int i = 0; i < p->sizecode; i++)
        printf("%08x\n", (unsigned)p->code[i]);
    for (int i = 0; i < p->sizek; i++) {
        const TValue *v = &p->k[i];
        if (ttisnumber(v)) {
            U64 bits;
            memcpy(&bits, &nvalue(v), sizeof(bits));
            printf("number %016llx\n", bits);
        } else if (ttisstring(v)) {
            size_t n = rawtsvalue(v)->tsv.len;
            printf("string %zu ", n);
            fwrite(svalue(v), 1, n, stdout);
            putchar('\n');
        } else if (ttisboolean(v))
            printf("boolean %d\n", bvalue(v));
        else
            puts("nil");
    }
    for (int i = 0; i < p->sizep; i++)
        dump_code(p->p[i]);
}

static long long clock_ns(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts))
        return -1;
    return ts.tv_sec * 1000000000LL + ts.tv_nsec;
}

static long long start;
static double rounds;

static int bench_elapsed(lua_State *L) {
    long long now = clock_ns();
    if (start < 0 || now < start)
        return luaL_error(L, "monotonic clock unavailable");
    rounds = luaL_checknumber(L, 1);
    lua_pushnumber(L, (now - start) / 1e6);
    return 1;
}

static void execute(lua_State *L, void *data) {
    if (luaD_precall(L, L->top - 1, 0) != 0)
        luaL_error(L, "expected a Lua chunk");
    // Both VMs start with an open main frame and a completed collection.
    global_State *g = G(L);
    while (g->gcstate != 0)
        singlestep(L);
    do {
        singlestep(L);
    } while (g->gcstate != 0);
    setthreshold(g);
    start = clock_ns();
    luaV_execute(L, 1);
    long long end = clock_ns();
    if (start < 0 || end < start)
        luaL_error(L, "monotonic clock unavailable");
    *(long long *)data = end - start;
}

int main(int argc, char **argv) {
    if (argc != 3 && argc != 4)
        return 2;
    lua_State *L = luaL_newstate();
    if (!L)
        return 1;
    luaL_openlibs(L);
    luaL_register(L, "bit", bitlib);
    lua_pushcfunction(L, bench_elapsed);
    lua_setglobal(L, "bench_elapsed");
    lua_createtable(L, argc - 3, 1);
    lua_pushstring(L, argv[2]);
    lua_rawseti(L, -2, 0);
    if (argc == 4) {
        lua_pushstring(L, argv[3]);
        lua_rawseti(L, -2, 1);
    }
    lua_setglobal(L, "arg");
    int status = luaL_loadfile(L, argv[2]);
    if (!status) {
        if (strcmp(argv[1], "--dump-bytecode") == 0)
            dump_code(clvalue(L->top - 1)->l.p);
        else {
            long long elapsed;
            status = luaD_pcall(L, execute, &elapsed, savestack(L, L->top - 1), 0);
            if (!status) {
                fprintf(stderr, "C VM: %lld ns\n", elapsed);
                if (rounds > 0 && elapsed > 0)
                    fprintf(stderr, "%.0f rounds, %.1f rounds/s\n", rounds, rounds * 1e9 / elapsed);
            }
        }
    }
    if (status)
        fprintf(stderr, "MiniLua: %s\n", lua_tostring(L, -1));
    lua_close(L);
    return status != 0;
}
